import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';
import '../widgets/room_media.dart';
import 'quick_add_sheet.dart';

/// 1:1 Pure-White Flush Rooms Screen (`录制`).
/// Default: full-bleed Left-Solid -> Right-Fade horizontal strips for all rooms,
/// with a one-tap top-right toggle to switch into the 2-column Monitor Wall.
class RoomsScreen extends StatefulWidget {
  const RoomsScreen({
    super.key,
    required this.controller,
    required this.onOpenRoom,
  });

  final BaoLiveController controller;
  final ValueChanged<RecorderItem> onOpenRoom;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  static const _filters = ['all', 'rec', 'idle'];

  bool _gridMode = false;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final now = DateTime.now();
    final ctrl = widget.controller;
    final filterIdx = _filters.indexOf(ctrl.roomFilter).clamp(0, 2);

    final allSorted = List<RecorderItem>.from(ctrl.recorders)
      ..sort((a, b) => a.visualSortRank.compareTo(b.visualSortRank));

    final recCount = allSorted.where((r) => r.isRecording).length;
    final idleCount = allSorted.length - recCount;
    final labels = [
      '全部 ${allSorted.length}',
      '录制中 $recCount',
      '未录制 $idleCount',
    ];

    final filtered = allSorted.where((r) {
      if (ctrl.roomFilter == 'rec') return r.isRecording;
      if (ctrl.roomFilter == 'idle') return !r.isRecording;
      return true;
    }).toList();

    return ColoredBox(
      color: t.canvas,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '录制',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: t.ink1,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _gridMode = !_gridMode),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ViewModeGlyph(
                                showGrid: !_gridMode,
                                color: t.ink2,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _gridMode ? '列表' : '宫格',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: t.ink2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      GestureDetector(
                        onTap: () async {
                          await ctrl.checkClipboardForLiveUrl(
                            forceOpenSheet: true,
                          );
                          if (!context.mounted) return;
                          final url = ctrl.consumePendingQuickAddUrl();
                          await openQuickAddSheet(
                            context: context,
                            controller: ctrl,
                            initialUrl: url,
                          );
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '+ 添加',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: t.blue,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: FlushUnderlineTabs(
                labels: labels,
                selectedIndex: filterIdx,
                onSelected: (idx) => ctrl.setRoomFilter(_filters[idx]),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                color: t.navActive,
                backgroundColor: t.canvas,
                onRefresh: () => ctrl.refreshAll(),
                child: filtered.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 56),
                            child: Center(
                              child: Text(
                                '该分类下暂无直播间',
                                style: TextStyle(fontSize: 12.5, color: t.ink3),
                              ),
                            ),
                          ),
                        ],
                      )
                    : _gridMode
                        ? ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                            itemCount: (filtered.length + 1) ~/ 2,
                            itemBuilder: (context, rowIdx) {
                              final leftIdx = rowIdx * 2;
                              final rightIdx = leftIdx + 1;
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: rightIdx < filtered.length - 1
                                      ? 16
                                      : 0,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: RoomMonitorTile(
                                        room: filtered[leftIdx],
                                        now: now,
                                        onTap: () => widget
                                            .onOpenRoom(filtered[leftIdx]),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: rightIdx < filtered.length
                                          ? RoomMonitorTile(
                                              room: filtered[rightIdx],
                                              now: now,
                                              onTap: () => widget.onOpenRoom(
                                                filtered[rightIdx],
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              );
                            },
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(top: 4, bottom: 20),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final r = filtered[index];
                              return RoomFadeStripRow(
                                room: r,
                                now: now,
                                hasBottomBorder: index < filtered.length - 1,
                                onTap: () => widget.onOpenRoom(r),
                              );
                            },
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bare thin-line glyph for switching between 2-column grid and fade-strip list.
class _ViewModeGlyph extends StatelessWidget {
  const _ViewModeGlyph({required this.showGrid, required this.color});

  final bool showGrid;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(15, 15),
      painter: _ViewModePainter(showGrid: showGrid, color: color),
    );
  }
}

class _ViewModePainter extends CustomPainter {
  const _ViewModePainter({required this.showGrid, required this.color});

  final bool showGrid;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (showGrid) {
      const r = Radius.circular(1.4);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(1.5, 1.5, 5, 5), r), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8.5, 1.5, 5, 5), r), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(1.5, 8.5, 5, 5), r), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8.5, 8.5, 5, 5), r), p);
    } else {
      canvas.drawLine(const Offset(1.5, 3.5), const Offset(13.5, 3.5), p);
      canvas.drawLine(const Offset(1.5, 7.5), const Offset(13.5, 7.5), p);
      canvas.drawLine(const Offset(1.5, 11.5), const Offset(13.5, 11.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _ViewModePainter old) =>
      old.showGrid != showGrid || old.color != color;
}
