import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

/// First-launch tutorial: 4 swipeable pages, each a looping flat animation and
/// a single short title. Pure white canvas, zero cards, zero capsule buttons.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pager = PageController();
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  )..repeat();
  int _page = 0;

  static const _titles = ['连接你的服务器', '粘贴链接添加直播间', '开播自动录制', '随时看直播'];

  @override
  void dispose() {
    _loop.dispose();
    _pager.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= _titles.length - 1) {
      widget.onDone();
      return;
    }
    _pager.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final last = _page == _titles.length - 1;

    return Scaffold(
      backgroundColor: t.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: _titles.length,
                onPageChanged: (i) {
                  setState(() => _page = i);
                  _loop.forward(from: 0);
                  _loop.repeat();
                },
                itemBuilder: (context, i) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      children: [
                        const Spacer(flex: 3),
                        SizedBox(
                          height: 260,
                          child: AnimatedBuilder(
                            animation: _loop,
                            builder: (context, _) {
                              final v = _loop.value;
                              return switch (i) {
                                0 => _ConnectScene(t: v),
                                1 => _AddScene(t: v),
                                2 => _RecordScene(t: v),
                                _ => _WatchScene(t: v),
                              };
                            },
                          ),
                        ),
                        const SizedBox(height: 44),
                        Text(
                          _titles[i],
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: t.ink1,
                          ),
                        ),
                        const Spacer(flex: 4),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _titles.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 16 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: i == _page ? t.ink1 : t.lineStrong,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FlushTwoActionRow(
                leftLabel: '跳过',
                leftColor: t.ink3,
                onLeftTap: widget.onDone,
                rightLabel: last ? '开始使用' : '下一步',
                rightColor: t.blue,
                onRightTap: _next,
                topBorder: true,
                bottomBorder: false,
                verticalPadding: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Eased progress of [t] inside the window [a, b], clamped to 0..1.
double _seg(double t, double a, double b) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return Curves.easeOutCubic.transform((t - a) / (b - a));
}

const _pastels = <(Color, Color)>[
  (Color(0xFFE6F0FD), Color(0xFF2563EB)),
  (Color(0xFFFDECEC), Color(0xFFE5484D)),
  (Color(0xFFE5F6EE), Color(0xFF0E9F6E)),
  (Color(0xFFEEEAFE), Color(0xFF6D28D9)),
];

/// Flat mini monitor tile: pastel block + centered avatar circle.
class _MiniTile extends StatelessWidget {
  const _MiniTile({required this.index, this.live = 0});

  final int index;
  final double live; // 0 = offline avatar, 1 = live frame

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final (bg, fg) = _pastels[index % _pastels.length];
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Color.lerp(bg, fg, live * 0.85)!),
          Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(
                  fg.withValues(alpha: 0.35),
                  Colors.white,
                  live,
                ),
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
          if (live > 0.5)
            Positioned(
              left: 6,
              top: 6,
              child: Opacity(
                opacity: (live - 0.5) * 2,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: t.red,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Page 1: server address typed into an underline field, then "已连接".
class _ConnectScene extends StatelessWidget {
  const _ConnectScene({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final tk = BaoTokens.of(context);
    const addr = 'http://192.168.1.10:18010';
    final typed = (addr.length * _seg(t, 0.05, 0.55)).round();
    final cursorOn = (t * 8).floor().isEven;
    final ok = _seg(t, 0.62, 0.78);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('服务器地址', style: TextStyle(fontSize: 12.5, color: tk.ink3)),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              addr.substring(0, typed),
              style: numStyle(
                TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: tk.ink1,
                ),
              ),
            ),
            Container(
              width: 2,
              height: 20,
              color: cursorOn && ok == 0 ? tk.blue : Colors.transparent,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 1.5,
          color: Color.lerp(tk.line, tk.blue, typed / addr.length),
        ),
        const SizedBox(height: 26),
        Opacity(
          opacity: ok,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - ok)),
            child: Row(
              children: [
                StatusDot(color: tk.emerald, size: 8),
                const SizedBox(width: 8),
                Text(
                  '已连接 · 38ms',
                  style: numStyle(
                    TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tk.emerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Page 2: a pasted link drops into the empty slot and becomes a tile.
class _AddScene extends StatelessWidget {
  const _AddScene({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final tk = BaoTokens.of(context);
    final drop = _seg(t, 0.12, 0.5);
    final become = _seg(t, 0.5, 0.7);

    return LayoutBuilder(
      builder: (context, c) {
        const gap = 12.0;
        final w = (c.maxWidth - gap) / 2;
        final h = w * 9.5 / 16;
        final gridTop = c.maxHeight - (h * 2 + gap);
        final slot = Offset(w + gap, gridTop + h + gap);
        final start = Offset((c.maxWidth - 190) / 2, 0);
        final linkPos = Offset.lerp(
          start,
          slot + Offset((w - 190) / 2, (h - 34) / 2),
          drop,
        )!;

        return Stack(
          children: [
            for (var i = 0; i < 3; i++)
              Positioned(
                left: (i % 2) * (w + gap),
                top: gridTop + (i ~/ 2) * (h + gap),
                width: w,
                height: h,
                child: _MiniTile(index: i),
              ),
            // Empty dashed-feel slot (hairline outline)
            Positioned(
              left: slot.dx,
              top: slot.dy,
              width: w,
              height: h,
              child: Opacity(
                opacity: 1 - become,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: tk.lineStrong, width: 1.2),
                  ),
                ),
              ),
            ),
            Positioned(
              left: slot.dx,
              top: slot.dy,
              width: w,
              height: h,
              child: Opacity(
                opacity: become,
                child: Transform.scale(
                  scale: 0.9 + 0.1 * become,
                  child: const _MiniTile(index: 3),
                ),
              ),
            ),
            if (become < 1)
              Positioned(
                left: linkPos.dx,
                top: linkPos.dy,
                child: Opacity(
                  opacity: 1 - become,
                  child: Container(
                    width: 190,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: tk.blue, width: 1.5),
                      ),
                      color: tk.canvas,
                    ),
                    child: Text(
                      'live.douyin.com/80017',
                      style: numStyle(
                        TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tk.blue,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Page 3: an offline tile flips to live, red dot + running timer.
class _RecordScene extends StatelessWidget {
  const _RecordScene({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final tk = BaoTokens.of(context);
    final live = _seg(t, 0.3, 0.45);
    final secs = (_seg(t, 0.45, 1.0) * 59).floor();

    return Center(
      child: SizedBox(
        width: 240,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9.5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _MiniTile(index: 1, live: live),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: live > 0.5
                            ? const Color(0xC7181D27)
                            : Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          live > 0.5
                              ? StatusDot(color: tk.red, size: 6)
                              : Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tk.ink3,
                                      width: 1.4,
                                    ),
                                  ),
                                ),
                          const SizedBox(width: 5),
                          Text(
                            live > 0.5
                                ? '00:00:${secs.toString().padLeft(2, '0')}'
                                : '监听中',
                            style: numStyle(
                              TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: live > 0.5 ? Colors.white : tk.ink2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '银色6',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: tk.ink1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Page 4: a tile expands into a player, with audio bars pulsing.
class _WatchScene extends StatelessWidget {
  const _WatchScene({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final tk = BaoTokens.of(context);
    final grow = _seg(t, 0.1, 0.4);

    return LayoutBuilder(
      builder: (context, c) {
        final w = 150 + (c.maxWidth - 150) * grow;
        final h = w * 9 / 16;
        return Center(
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: Color.lerp(_pastels[2].$1, tk.playerBg, grow),
              borderRadius: BorderRadius.circular(10 - 2 * grow),
            ),
            child: Stack(
              children: [
                if (grow > 0.6)
                  Center(
                    child: Opacity(
                      opacity: (grow - 0.6) / 0.4,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 5; i++)
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: 5,
                              height:
                                  12 +
                                  22 *
                                      (0.5 +
                                          0.5 *
                                              math.sin(
                                                t * math.pi * 8 + i * 1.1,
                                              )),
                              decoration: BoxDecoration(
                                color: i.isEven ? tk.blue : Colors.white,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (grow > 0.6)
                  Positioned(
                    left: 12,
                    top: 10,
                    child: Opacity(
                      opacity: (grow - 0.6) / 0.4,
                      child: Row(
                        children: [
                          StatusDot(color: tk.red, size: 6),
                          const SizedBox(width: 6),
                          const Text(
                            '直播中',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (grow < 0.6)
                  Center(
                    child: Opacity(
                      opacity: 1 - grow / 0.6,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _pastels[2].$2.withValues(alpha: 0.35),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
