import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/baolive_models.dart';

/// Smooth 60fps right-to-left scrolling multi-lane barrage danmaku overlay
/// for live video viewports (inline 16:9 and immersive fullscreen).
///
/// Uses a single [Ticker] + [CustomPainter] with pre-laid-out [TextPainter]s
/// and stops ticking automatically when no bullets are active.
class DanmakuBarrageOverlay extends StatefulWidget {
  const DanmakuBarrageOverlay({
    super.key,
    required this.stream,
    required this.enabled,
    this.laneCount = 5,
    this.fontSize = 15,
    this.lineHeight = 26,
    this.topPadding = 12,
    this.baseSpeedPxPerSec = 115,
  });

  final Stream<DanmuMessage> stream;
  final bool enabled;
  final int laneCount;
  final double fontSize;
  final double lineHeight;
  final double topPadding;
  final double baseSpeedPxPerSec;

  @override
  State<DanmakuBarrageOverlay> createState() => _DanmakuBarrageOverlayState();
}

class _ActiveBullet {
  _ActiveBullet({
    required this.lane,
    required this.x,
    required this.width,
    required this.speed,
    required this.painter,
  });

  final int lane;
  double x;
  final double width;
  final double speed;
  final TextPainter painter;

  void dispose() {
    painter.dispose();
  }
}

class _DanmakuBarrageOverlayState extends State<DanmakuBarrageOverlay>
    with SingleTickerProviderStateMixin {
  final List<_ActiveBullet> _bullets = <_ActiveBullet>[];
  final ValueNotifier<int> _repaintTick = ValueNotifier<int>(0);
  StreamSubscription<DanmuMessage>? _sub;
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  double _viewportWidth = 0;

  static const int _maxActiveBullets = 40;
  static const double _minLaneGapPx = 30;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant DanmakuBarrageOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream != widget.stream) {
      _sub?.cancel();
      _subscribe();
    }
    if (!widget.enabled && _bullets.isNotEmpty) {
      _clearBullets();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clearBullets();
    _ticker?.dispose();
    _repaintTick.dispose();
    super.dispose();
  }

  void _subscribe() {
    _sub = widget.stream.listen((dm) {
      if (!mounted || !widget.enabled || dm.text.isEmpty || dm.isGift) return;
      _launchBullet(dm);
    });
  }

  void _clearBullets() {
    for (final b in _bullets) {
      b.dispose();
    }
    _bullets.clear();
    if (_ticker?.isActive == true) {
      _ticker!.stop();
    }
    _lastElapsed = Duration.zero;
    _repaintTick.value++;
  }

  void _launchBullet(DanmuMessage dm) {
    final w = _viewportWidth;
    if (w <= 0 || _bullets.length >= _maxActiveBullets) return;

    final text = dm.text.trim();
    if (text.isEmpty) return;

    final weight = dm.isHighlight ? FontWeight.w600 : FontWeight.w500;
    final fillColor = dm.isHighlight
        ? const Color(0xFFFFD166)
        : const Color(0xEBFFFFFF);

    // Use 4-way crisp dark shadow outline instead of PaintingStyle.stroke so
    // native color emojis (🤦😂👍) render cleanly in full color without dark blobs.
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: widget.fontSize,
          fontWeight: weight,
          height: 1.15,
          color: fillColor,
          shadows: const [
            Shadow(
              color: Color(0xCC000000),
              offset: Offset(1, 0),
              blurRadius: 1,
            ),
            Shadow(
              color: Color(0xCC000000),
              offset: Offset(-1, 0),
              blurRadius: 1,
            ),
            Shadow(
              color: Color(0xCC000000),
              offset: Offset(0, 1),
              blurRadius: 1,
            ),
            Shadow(
              color: Color(0xCC000000),
              offset: Offset(0, -1),
              blurRadius: 1,
            ),
            Shadow(
              color: Color(0x99000000),
              offset: Offset(0, 1.5),
              blurRadius: 3,
            ),
          ],
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();

    final bulletWidth = painter.width;
    // Gently scale speed with bullet length so short & long comments both stay readable.
    final speed =
        (widget.baseSpeedPxPerSec + (bulletWidth * 0.16).clamp(0.0, 58.0));

    final lane = _pickLane(
      viewportWidth: w,
      newWidth: bulletWidth,
      newSpeed: speed,
    );
    if (lane == null) {
      painter.dispose();
      return;
    }

    _bullets.add(
      _ActiveBullet(
        lane: lane,
        x: w + 8,
        width: bulletWidth,
        speed: speed,
        painter: painter,
      ),
    );

    if (_ticker != null && !_ticker!.isActive) {
      _lastElapsed = Duration.zero;
      _ticker!.start();
    }
    _repaintTick.value++;
  }

  /// Picks the first collision-free lane (no overlap at entry and no catch-up
  /// before exiting the left edge). Returns null only if every lane is busy.
  int? _pickLane({
    required double viewportWidth,
    required double newWidth,
    required double newSpeed,
  }) {
    final lanes = widget.laneCount.clamp(1, 10);
    for (var lane = 0; lane < lanes; lane++) {
      _ActiveBullet? rightmost;
      for (final b in _bullets) {
        if (b.lane != lane) continue;
        if (rightmost == null ||
            (b.x + b.width) > (rightmost.x + rightmost.width)) {
          rightmost = b;
        }
      }
      if (rightmost == null) return lane;

      final tailRight = rightmost.x + rightmost.width;
      // Not yet fully entered + gap clearance
      if (tailRight > viewportWidth - _minLaneGapPx) continue;

      // Ensure the new bullet won't overtake the previous bullet before it exits
      final prevRemaining = rightmost.x + rightmost.width;
      final prevTimeToExit = prevRemaining / rightmost.speed;
      final gapNow = viewportWidth - tailRight;
      final relativeSpeed = newSpeed - rightmost.speed;
      if (relativeSpeed > 0 &&
          (relativeSpeed * prevTimeToExit) > (gapNow - _minLaneGapPx)) {
        continue;
      }
      return lane;
    }
    return null;
  }

  void _onTick(Duration elapsed) {
    if (_bullets.isEmpty) {
      _ticker?.stop();
      _lastElapsed = Duration.zero;
      return;
    }
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastElapsed).inMicroseconds / 1000000.0).clamp(
            0.0,
            0.05,
          );
    _lastElapsed = elapsed;

    for (var i = _bullets.length - 1; i >= 0; i--) {
      final b = _bullets[i];
      b.x -= b.speed * dt;
      if (b.x + b.width < -16) {
        b.dispose();
        _bullets.removeAt(i);
      }
    }

    if (_bullets.isEmpty) {
      _ticker?.stop();
      _lastElapsed = Duration.zero;
    }
    _repaintTick.value++;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _viewportWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 0;
          return ClipRect(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _DanmakuBarragePainter(
                  bullets: _bullets,
                  lineHeight: widget.lineHeight,
                  topPadding: widget.topPadding,
                  repaint: _repaintTick,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DanmakuBarragePainter extends CustomPainter {
  _DanmakuBarragePainter({
    required this.bullets,
    required this.lineHeight,
    required this.topPadding,
    required super.repaint,
  });

  final List<_ActiveBullet> bullets;
  final double lineHeight;
  final double topPadding;

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bullets) {
      final y = topPadding + b.lane * lineHeight;
      if (y + lineHeight > size.height) continue;
      b.painter.paint(canvas, Offset(b.x, y));
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuBarragePainter oldDelegate) => false;
}
