import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../theme/flush_theme.dart';
import 'flush_primitives.dart';

/// Shared network image headers (`no-referrer` behavior + standard mobile UA)
/// so Bilibili / Douyin / Huya CDN avatars & live covers load reliably.
const Map<String, String> kMediaHeaders = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
};

/// ColorFilter matrix that gently desaturates paused rooms.
const ColorFilter _kPausedGrayscale = ColorFilter.matrix(<double>[
  0.24,
  0.70,
  0.06,
  0,
  12,
  0.24,
  0.70,
  0.06,
  0,
  12,
  0.24,
  0.70,
  0.06,
  0,
  12,
  0,
  0,
  0,
  1,
  0,
]);

/// Deterministic soft pastel palette for fallback initials when a platform
/// returns neither cover nor avatar.
class _PastelPair {
  const _PastelPair(this.bg, this.fg);
  final Color bg;
  final Color fg;
}

const _kPastels = <_PastelPair>[
  _PastelPair(Color(0xFFE6F0FD), Color(0xFF2563EB)),
  _PastelPair(Color(0xFFFDECEC), Color(0xFFE5484D)),
  _PastelPair(Color(0xFFE5F6EE), Color(0xFF0E9F6E)),
  _PastelPair(Color(0xFFFEF3E0), Color(0xFFD97706)),
  _PastelPair(Color(0xFFEEEAFE), Color(0xFF6D28D9)),
  _PastelPair(Color(0xFFE4F4FB), Color(0xFF0284C7)),
];

_PastelPair _pastelForRoom(RecorderItem room) {
  final seed = room.ownerName.isNotEmpty
      ? room.ownerName.codeUnits.fold<int>(0, (a, b) => a + b)
      : room.id.hashCode;
  return _kPastels[seed.abs() % _kPastels.length];
}

String _initialChar(RecorderItem room) {
  final name = room.ownerName.trim();
  if (name.isEmpty) return '直';
  return String.fromCharCode(name.runes.first);
}

/// Hollow slate ring for quiet `监听中` state (never competes with red live dots).
class HollowStatusDot extends StatelessWidget {
  const HollowStatusDot({super.key, this.size = 7, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color ?? const Color(0xFF94A3B8), width: 1.5),
      ),
    );
  }
}

/// Rewrites platform thumbnail URLs to their high-resolution variants.
/// Douyin/Bilibili/Douyu/Huya APIs return ~100px avatars by default, which look
/// blurry once scaled into wide strips or tiles.
String hiResImageUrl(String url) {
  var u = url.trim();
  if (u.isEmpty) return u;

  // Bilibili hdslb: strip `@100w_100h_1c.webp`-style resize suffixes.
  if (u.contains('hdslb.com')) {
    final at = u.indexOf('@');
    if (at > 0) u = u.substring(0, at);
    return u;
  }

  // Douyin / Toutiao CDN: `/100x100/`, `~c5_100x100`, `~tplv-xxx:100:100`.
  if (u.contains('douyinpic.com') ||
      u.contains('byteimg.com') ||
      u.contains('douyincdn.com') ||
      u.contains('pstatp.com')) {
    u = u.replaceAllMapped(
      RegExp(r'([/_~])(\d{2,3})x(\d{2,3})(?=[/._~?:]|$)'),
      (m) {
        final w = int.tryParse(m[2]!) ?? 0;
        return w > 0 && w < 400 ? '${m[1]}720x720' : m[0]!;
      },
    );
    u = u.replaceAllMapped(RegExp(r':(\d{2,3}):(\d{2,3})(?=[.~?:]|$)'), (m) {
      final w = int.tryParse(m[1]!) ?? 0;
      return w > 0 && w < 400 ? ':720:720' : m[0]!;
    });
    return u;
  }

  // Douyu: `_small.jpg` / `_middle.jpg` -> `_big.jpg`.
  if (u.contains('douyucdn')) {
    return u.replaceAllMapped(
      RegExp(r'_(small|middle)\.(jpg|png|webp)'),
      (m) => '_big.${m[2]}',
    );
  }

  // Huya: drop `?imageview/.../w/100/h/100` thumbnail transforms.
  if (u.contains('huya') && u.contains('imageview')) {
    final q = u.indexOf('?');
    if (q > 0) u = u.substring(0, q);
  }
  return u;
}

/// Remembers rewritten high-res URLs that failed (e.g. CDN-signed Douyin URLs
/// that reject size rewrites) so rebuilds never retry them and flash fallback.
final Set<String> _failedHiResUrls = <String>{};

/// Reusable network image with graceful zero-broken-icon fallback and zero
/// flicker on rebuilds / URL refreshes.
class _SafeRoomImage extends StatefulWidget {
  const _SafeRoomImage({
    required this.url,
    required this.fallback,
    this.alignment = Alignment.center,
  });

  final String? url;
  final Widget fallback;
  final Alignment alignment;

  @override
  State<_SafeRoomImage> createState() => _SafeRoomImageState();
}

class _SafeRoomImageState extends State<_SafeRoomImage> {
  bool _hasRenderedFrame = false;

  String _effectiveUrl(String raw) {
    final hi = hiResImageUrl(raw);
    if (hi != raw && !_failedHiResUrls.contains(hi)) {
      return hi;
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.url?.trim();
    if (raw == null || !raw.startsWith('http')) return widget.fallback;
    final src = _effectiveUrl(raw);
    final isHiRes = src != raw;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_hasRenderedFrame) widget.fallback,
        Image.network(
          src,
          fit: BoxFit.cover,
          alignment: widget.alignment,
          headers: kMediaHeaders,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, wasSync) {
            if ((wasSync || frame != null) && !_hasRenderedFrame) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_hasRenderedFrame) {
                  setState(() => _hasRenderedFrame = true);
                }
              });
            }
            // Always return child so gaplessPlayback keeps the previous frame
            // visible while any refreshed URL decodes (no flash to fallback).
            return child;
          },
          errorBuilder: (_, __, ___) {
            if (isHiRes) {
              _failedHiResUrls.add(src);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() {});
              });
              return Image.network(
                raw,
                fit: BoxFit.cover,
                alignment: widget.alignment,
                headers: kMediaHeaders,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => widget.fallback,
              );
            }
            return widget.fallback;
          },
        ),
      ],
    );
  }
}

class _InitialAvatarFallback extends StatelessWidget {
  const _InitialAvatarFallback({
    required this.room,
    this.fontSize = 20,
    this.circle = true,
  });

  final RecorderItem room;
  final double fontSize;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final p = _pastelForRoom(room);
    return Container(
      alignment: circle ? Alignment.center : const Alignment(-0.36, 0),
      decoration: BoxDecoration(
        color: t.isDark ? const Color(0xFF26262A) : p.bg,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
      child: Text(
        _initialChar(room),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: t.isDark ? t.ink1 : p.fg,
          height: 1,
        ),
      ),
    );
  }
}

class _LiveCoverFallback extends StatelessWidget {
  const _LiveCoverFallback({required this.room});
  final RecorderItem room;

  @override
  Widget build(BuildContext context) {
    final p = _pastelForRoom(room);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.fg.withValues(alpha: 0.85), p.fg.withValues(alpha: 0.55)],
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.88),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          _initialChar(room),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: p.fg,
          ),
        ),
      ),
    );
  }
}

/// 2-Column Frameless Monitor Wall Tile (used in Home 2×3 wall & Rooms Grid mode).
/// Live/recording: full-color 16:9.5 `coverUrl` + dark translucent live timer badge.
/// Offline: frosted `avatarUrl` backdrop + crisp centered circular avatar.
/// Paused: gently desaturated & softened.
class RoomMonitorTile extends StatelessWidget {
  const RoomMonitorTile({
    super.key,
    required this.room,
    required this.now,
    required this.onTap,
    this.aspectRatio = 16 / 9.5,
    this.borderRadius = 10,
  });

  final RecorderItem room;
  final DateTime now;
  final VoidCallback onTap;
  final double aspectRatio;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final isRec = room.isRecording;
    final isLive = isRec || room.living;
    final isSkip = room.runStatus == RoomRunStatus.skipped;
    final isPaused = !isLive && room.disableAutoCheck;

    final primaryLiveUrl = (room.coverUrl != null && room.coverUrl!.isNotEmpty)
        ? room.coverUrl
        : room.avatarUrl;

    Widget visual;
    if (isLive) {
      visual = _SafeRoomImage(
        url: primaryLiveUrl,
        fallback: _LiveCoverFallback(room: room),
      );
    } else {
      final p = _pastelForRoom(room);
      final hasAvatar = room.avatarUrl != null && room.avatarUrl!.isNotEmpty;

      visual = LayoutBuilder(
        builder: (context, constraints) {
          final avatarSize = constraints.maxHeight.isFinite
              ? (constraints.maxHeight * 0.50).clamp(52.0, 66.0)
              : 52.0;
          final circleAvatar = Container(
            width: avatarSize,
            height: avatarSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF181D27).withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
              border: Border.all(
                color: t.isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.92),
                width: 2.2,
              ),
            ),
            child: ClipOval(
              child: _SafeRoomImage(
                url: room.avatarUrl,
                fallback: _InitialAvatarFallback(
                  room: room,
                  fontSize: avatarSize * 0.36,
                ),
              ),
            ),
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              if (hasAvatar)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Opacity(
                    opacity: t.isDark ? 0.35 : 0.45,
                    child: _SafeRoomImage(
                      url: room.avatarUrl,
                      fallback: ColoredBox(
                        color: t.isDark ? const Color(0xFF222226) : p.bg,
                      ),
                    ),
                  ),
                )
              else
                ColoredBox(
                  color: t.isDark
                      ? const Color(0xFF222226)
                      : p.bg.withValues(alpha: 0.72),
                ),
              ColoredBox(
                color: t.isDark
                    ? const Color(0x88141416)
                    : Colors.white.withValues(alpha: hasAvatar ? 0.34 : 0.15),
              ),
              Center(child: circleAvatar),
            ],
          );
        },
      );

      if (isPaused) {
        visual = ColorFiltered(
          colorFilter: _kPausedGrayscale,
          child: Opacity(opacity: 0.68, child: visual),
        );
      }
    }

    // Top-left status badge
    Widget badge;
    if (isRec) {
      badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFF181D27).withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusDot(color: t.red, size: 6),
            const SizedBox(width: 5),
            Text(
              room.elapsedText(now),
              style: numStyle(
                const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    } else if (isSkip) {
      badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFF181D27).withValues(alpha: 0.74),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusDot(color: t.amber, size: 6),
            const SizedBox(width: 5),
            Text(
              room.living ? '直播中' : '已停录',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      );
    } else if (isPaused) {
      badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: t.isDark
              ? const Color(0xB8141416)
              : Colors.white.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          '已暂停',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: t.ink3,
          ),
        ),
      );
    } else {
      badge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: t.isDark
              ? const Color(0xB8141416)
              : Colors.white.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const HollowStatusDot(size: 6),
            const SizedBox(width: 4),
            Text(
              '监听中',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: t.ink2,
              ),
            ),
          ],
        ),
      );
    }

    // Only live rooms carry a subtitle (stream title); offline/paused tiles keep
    // just the name, since the badge already says 监听中 / 已暂停.
    final String? subLine = isLive
        ? (room.roomTitle.isNotEmpty ? room.roomTitle : room.metaSummary)
        : null;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(child: visual),
                  Positioned(left: 7, top: 7, child: badge),
                  Positioned(
                    right: 7,
                    bottom: 6,
                    child: Text(
                      room.platformLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isLive
                            ? Colors.white.withValues(alpha: 0.92)
                            : (t.isDark
                                  ? Colors.white.withValues(alpha: 0.56)
                                  : const Color(
                                      0xFF181D27,
                                    ).withValues(alpha: 0.50)),
                        shadows: isLive
                            ? const [
                                Shadow(
                                  color: Color(0x73000000),
                                  blurRadius: 3,
                                  offset: Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Flexible(
                child: Text(
                  room.ownerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isPaused ? FontWeight.w500 : FontWeight.w600,
                    color: isPaused ? t.ink3 : t.ink1,
                  ),
                ),
              ),
              if (room.sessionUploadOverride != null) ...[
                const SizedBox(width: 6),
                Text(
                  room.sessionUploadOverride!.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: t.emerald,
                  ),
                ),
              ],
            ],
          ),
          if (subLine != null) ...[
            const SizedBox(height: 2),
            Text(
              subLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: t.ink3),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full-bleed Left-Solid -> Right-Fade seamless horizontal strip row
/// for `录制` (RoomsScreen) list mode.
/// Left media dissolves smoothly rightward via hardware `ShaderMask` into `#FFFFFF`.
class RoomFadeStripRow extends StatelessWidget {
  const RoomFadeStripRow({
    super.key,
    required this.room,
    required this.now,
    required this.hasBottomBorder,
    required this.onTap,
  });

  final RecorderItem room;
  final DateTime now;
  final bool hasBottomBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final isRec = room.isRecording;
    final isLive = isRec || room.living;
    final isSkip = room.runStatus == RoomRunStatus.skipped;
    final isPaused = !isLive && room.disableAutoCheck;

    final imageUrl = isLive
        ? ((room.coverUrl != null && room.coverUrl!.isNotEmpty)
              ? room.coverUrl
              : room.avatarUrl)
        : room.avatarUrl;

    Widget media = _SafeRoomImage(
      url: imageUrl,
      alignment: Alignment.centerLeft,
      fallback: isLive
          ? _LiveCoverFallback(room: room)
          : _InitialAvatarFallback(room: room, fontSize: 22, circle: false),
    );

    if (isPaused) {
      media = ColorFiltered(
        colorFilter: _kPausedGrayscale,
        child: Opacity(opacity: 0.56, child: media),
      );
    } else if (!isLive) {
      media = Opacity(opacity: 0.88, child: media);
    }

    // Hardware ShaderMask: solid on the left, smooth dissolve into pure white on the right
    final fadedMedia = RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xF2FFFFFF),
            Color(0x80FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, 0.45, 0.74, 1.0],
        ).createShader(bounds),
        child: media,
      ),
    );

    Widget rightWidget;
    if (isRec) {
      rightWidget = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusDot(color: t.red, size: 6.5),
              const SizedBox(width: 5),
              Text(
                room.elapsedText(now),
                style: numStyle(
                  TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: t.red,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '看直播 ›',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: t.red.withValues(alpha: 0.88),
            ),
          ),
        ],
      );
    } else if (isSkip) {
      rightWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusDot(color: t.amber, size: 6.5),
          const SizedBox(width: 5),
          Text(
            room.living ? '直播中' : '已停录',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: t.amber,
            ),
          ),
        ],
      );
    } else if (isPaused) {
      rightWidget = Text(
        '已暂停监听',
        style: TextStyle(fontSize: 12, color: t.ink3),
      );
    } else {
      rightWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HollowStatusDot(size: 6.5),
          const SizedBox(width: 5),
          Text('监听中', style: TextStyle(fontSize: 12, color: t.ink2)),
        ],
      );
    }

    final subText = isRec
        ? '${room.platformLabel} · ${room.metaSummary}'
        : (isPaused
              ? room.platformLabel
              : (room.roomTitle.isNotEmpty
                    ? '${room.platformLabel} · ${room.roomTitle}'
                    : room.platformLabel));

    return Material(
      color: t.canvas,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 74,
          decoration: BoxDecoration(
            border: Border(
              bottom: hasBottomBorder
                  ? BorderSide(color: t.line, width: 1)
                  : BorderSide.none,
            ),
          ),
          child: Stack(
            children: [
              // Full-bleed left media dissolving seamlessly rightward
              // Narrower strip (~1.7x row height) so square avatars are
              // upscaled far less and stay sharp.
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 128,
                child: fadedMedia,
              ),
              if (isRec)
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: t.red,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              // Foreground text starting cleanly in the dissolved pure-white zone
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(108, 0, 20, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    room.ownerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: isPaused
                                          ? FontWeight.w500
                                          : FontWeight.w600,
                                      color: isPaused ? t.ink3 : t.ink1,
                                    ),
                                  ),
                                ),
                                if (room.sessionUploadOverride != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    room.sessionUploadOverride!.displayLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: t.emerald,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isRec ? t.ink2 : t.ink3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      rightWidget,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
