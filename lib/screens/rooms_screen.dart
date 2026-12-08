import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';
import 'quick_add_sheet.dart';

/// 1:1 Pure-White Flush Rooms List Screen (`录制`).
/// Flush underline filter tabs (`全部 / 录制中 / 未录制`) + clean hairline rows.
class RoomsScreen extends StatelessWidget {
  const RoomsScreen({
    super.key,
    required this.controller,
    required this.onOpenRoom,
  });

  final BaoLiveController controller;
  final ValueChanged<RecorderItem> onOpenRoom;

  static const _filters = ['all', 'rec', 'idle'];
  static const _labels = ['全部', '录制中', '未录制'];

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final now = DateTime.now();
    final filterIdx = _filters.indexOf(controller.roomFilter).clamp(0, 2);

    final filtered = controller.recorders.where((r) {
      if (controller.roomFilter == 'rec') return r.isRecording;
      if (controller.roomFilter == 'idle') return !r.isRecording;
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
                  GestureDetector(
                    onTap: () async {
                      await controller.checkClipboardForLiveUrl(
                        forceOpenSheet: true,
                      );
                      if (!context.mounted) return;
                      final url = controller.consumePendingQuickAddUrl();
                      await openQuickAddSheet(
                        context: context,
                        controller: controller,
                        initialUrl: url,
                      );
                    },
                    child: Text(
                      '+ 添加',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: t.blue,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: FlushUnderlineTabs(
                labels: _labels,
                selectedIndex: filterIdx,
                onSelected: (idx) => controller.setRoomFilter(_filters[idx]),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                color: t.navActive,
                backgroundColor: t.canvas,
                onRefresh: () => controller.refreshAll(),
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
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final r = filtered[index];
                          final isRec = r.isRecording;
                          final isSkip = r.runStatus == RoomRunStatus.skipped;
                          final dotColor =
                              isRec ? t.red : (isSkip ? t.amber : t.emerald);
                          final subActionColor =
                              isRec ? t.red : (isSkip ? t.amber : t.emerald);

                          return InkWell(
                            onTap: () => onOpenRoom(r),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: index < filtered.length - 1
                                      ? BorderSide(color: t.line, width: 1)
                                      : BorderSide.none,
                                ),
                              ),
                              child: Row(
                                children: [
                                  StatusDot(color: dotColor),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.ownerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            color: t.ink1,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${r.platformLabel} · ${r.metaSummary}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: t.ink3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        r.elapsedText(now),
                                        style: numStyle(
                                          TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: isRec ? t.red : t.ink1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        isRec
                                            ? '看直播 ›'
                                            : (isSkip ? '已跳过 ›' : '监听中 ›'),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: subActionColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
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
