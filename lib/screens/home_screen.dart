import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/coach_tour.dart';
import '../widgets/flush_primitives.dart';
import '../widgets/room_media.dart';
import 'quick_add_sheet.dart';

/// 1:1 Pure-White Flush Home Screen (`① 首页`).
/// Cool Sky Mist top header curving 24px into unbroken `#FFFFFF` mother canvas,
/// 4 bare duotone line quick actions, flush sentinel row, and flush streamer list.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenRoom,
  });

  final BaoLiveController controller;
  final ValueChanged<RecorderItem> onOpenRoom;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final now = DateTime.now();
    final rooms = controller.recorders;
    final recCount = controller.recordingCount;
    final disk = controller.diskSpace;
    final freeText = disk != null ? '${disk.freeGb.toStringAsFixed(1)}G' : '--';

    // Strict priority: recording -> living/skipped -> monitoring -> paused.
    final sorted = List<RecorderItem>.from(rooms)
      ..sort((a, b) => a.visualSortRank.compareTo(b.visualSortRank));

    const maxHomeRooms = 6;
    final visibleRooms = sorted.take(maxHomeRooms).toList();
    final sentinel = controller.sentinel;

    // Pick up to 2 recent tasks for the bottom overview (active/error first,
    // then newest completed).
    final activeTasks = controller.tasks.where((t) => t.isActive).toList();
    final doneTasks = controller.tasks.where((t) => !t.isActive).toList()
      ..sort((a, b) => (b.startTimeMs ?? 0).compareTo(a.startTimeMs ?? 0));
    final recentTasks = [...activeTasks, ...doneTasks].take(2).toList();

    return ColoredBox(
      color: t.headBg,
      child: Column(
        children: [
          // Top Cool Mist Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        key: TourTargets.serverPill,
                        onTap: () {
                          controller.refreshAll();
                          showFlushToast(
                            context,
                            '服务端 v${controller.serverVersion.isEmpty ? '4.2' : controller.serverVersion} 在线',
                          );
                        },
                        child: Container(
                          height: 27,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: t.headPill,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatusDot(color: t.emerald),
                              const SizedBox(width: 6),
                              Text(
                                '在线 · ',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: t.headFg,
                                ),
                              ),
                              Text(
                                '${controller.latencyMs > 0 ? controller.latencyMs : 18}ms',
                                style: numStyle(
                                  TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: t.headFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          controller.cyclePalette();
                          showFlushToast(
                            context,
                            '已切换至${controller.palette.label}',
                          );
                        },
                        child: Container(
                          height: 27,
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          decoration: BoxDecoration(
                            color: t.headPill,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          alignment: Alignment.center,
                          child: const BareDuotoneIcon(
                            BareIconKind.palette,
                            size: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '正在录制',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: t.headMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$recCount',
                                style: numStyle(
                                  TextStyle(
                                    fontSize: 30,
                                    height: 1,
                                    fontWeight: FontWeight.w700,
                                    color: recCount > 0 ? t.red : t.ink1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '/ ${rooms.length} 路',
                                style: numStyle(
                                  TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: t.headMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _HeroMetricPair(
                            value: '${controller.activeQueueCount}',
                            label: '队列',
                            valueColor: t.blue,
                            labelColor: t.headMuted,
                          ),
                          const SizedBox(width: 18),
                          _HeroMetricPair(
                            value: freeText,
                            label: '可用',
                            valueColor: t.emerald,
                            labelColor: t.headMuted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Unbroken Pure #FFFFFF Mother Canvas curving 24px over Header
          Expanded(
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: t.canvas,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: RefreshIndicator(
                color: t.navActive,
                backgroundColor: t.canvas,
                onRefresh: () => controller.refreshAll(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  children: [
                    // 4 Bare Duotone Line Icons directly on #FFFFFF
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(
                        children: [
                          _QuickBareAction(
                            key: TourTargets.addAction,
                            icon: BareIconKind.add,
                            label: '添加',
                            onTap: () async {
                              await controller.checkClipboardForLiveUrl(
                                forceOpenSheet: true,
                              );
                              if (!context.mounted) return;
                              final clipUrl = controller
                                  .consumePendingQuickAddUrl();
                              await openQuickAddSheet(
                                context: context,
                                controller: controller,
                                initialUrl: clipUrl,
                              );
                            },
                          ),
                          _QuickBareAction(
                            icon: BareIconKind.retry,
                            label: '重试',
                            onTap: () async {
                              final msg = await controller.retryAllFailed();
                              if (context.mounted) showFlushToast(context, msg);
                            },
                          ),
                          _QuickBareAction(
                            icon: BareIconKind.check,
                            label: '自检',
                            onTap: () async {
                              final msg = await controller.runSelfCheck();
                              if (context.mounted) showFlushToast(context, msg);
                            },
                          ),
                          _QuickBareAction(
                            icon: BareIconKind.clean,
                            label: '清理',
                            onTap: () async {
                              final msg = await controller
                                  .cleanCompletedOutputs();
                              if (context.mounted) showFlushToast(context, msg);
                            },
                          ),
                        ],
                      ),
                    ),

                    // Sentinel: hidden while everything is healthy, only
                    // surfaces (orange) when a task fails, a cookie is about
                    // to expire, or disk space runs low.
                    if (sentinel.isNormal)
                      const FlushHairline()
                    else
                      InkWell(
                        onTap: () async {
                          if (sentinel.failedTask != null &&
                              sentinel.failedTask!.canRestart) {
                            await controller.api.restartTask(
                              sentinel.failedTask!.taskId,
                            );
                            await controller.refreshTasksOnly();
                            if (context.mounted) {
                              showFlushToast(context, '已触发断点续传');
                            }
                          } else if (sentinel.targetTab != null) {
                            controller.setTab(sentinel.targetTab!);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: t.line, width: 1),
                              bottom: BorderSide(color: t.line, width: 1),
                            ),
                          ),
                          child: Row(
                            children: [
                              StatusDot(
                                color: sentinel.isNormal ? t.emerald : t.orange,
                              ),
                              const SizedBox(width: 9),
                              Text(
                                '哨兵',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.ink1,
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 11,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                color: t.lineStrong,
                              ),
                              Expanded(
                                child: Text(
                                  sentinel.message,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: t.ink2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                sentinel.actionLabel,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: sentinel.isNormal
                                      ? t.emerald
                                      : t.orange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Flush Section Header
                    Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '直播间',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: t.ink1,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => controller.setTab(1),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 2,
                              ),
                              child: Text(
                                sorted.isNotEmpty
                                    ? '全部 ${sorted.length} 路 ›'
                                    : '全部 ›',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.blue,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (visibleRooms.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 38),
                        child: Center(
                          child: Text(
                            controller.isRefreshing ? '加载中…' : '还没有直播间',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: t.ink3),
                          ),
                        ),
                      )
                    else ...[
                      // 2-Column Frameless Monitor Wall (max 6 items = 2×3 grid)
                      for (var row = 0; row < visibleRooms.length; row += 2)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: row + 2 < visibleRooms.length ? 16 : 0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: RoomMonitorTile(
                                  key: row == 0 ? TourTargets.firstRoom : null,
                                  room: visibleRooms[row],
                                  now: now,
                                  onTap: () => onOpenRoom(visibleRooms[row]),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: row + 1 < visibleRooms.length
                                    ? RoomMonitorTile(
                                        room: visibleRooms[row + 1],
                                        now: now,
                                        onTap: () =>
                                            onOpenRoom(visibleRooms[row + 1]),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                    ],

                    // Flush Recent Tasks Section (fills bottom whitespace & completes Home overview)
                    const SizedBox(height: 22),
                    const FlushHairline(),
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '最近任务',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: t.ink1,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => controller.setTab(2),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 2,
                              ),
                              child: Text(
                                '全部 ›',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.blue,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (recentTasks.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          '暂无任务',
                          style: TextStyle(fontSize: 12.5, color: t.ink3),
                        ),
                      )
                    else
                      for (var i = 0; i < recentTasks.length; i++)
                        _HomeTaskRow(
                          item: recentTasks[i],
                          hasBorder: i < recentTasks.length - 1,
                          onTap: () => controller.setTab(2),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeTaskRow extends StatelessWidget {
  const _HomeTaskRow({
    required this.item,
    required this.hasBorder,
    required this.onTap,
  });

  final QueueTaskItem item;
  final bool hasBorder;
  final VoidCallback onTap;

  Color _accent(BaoTokens t) {
    if (item.isError) return t.red;
    if (item.isPaused) return t.amber;
    if (item.isBiliUpload) return t.violet;
    if (item.isEncoding) return t.blue;
    return t.emerald;
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final accent = _accent(t);
    final pct = item.effectiveProgress;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: item.isActive
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (item.isError) ...[
                        StatusDot(color: t.red, size: 6),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: t.ink1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        item.isError
                            ? '异常'
                            : (item.isPaused
                                  ? '暂停'
                                  : (item.isPending
                                        ? '排队'
                                        : '${pct.round()}%')),
                        style: numStyle(
                          TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  ThinProgressBar(progress: pct / 100.0, color: accent),
                  const SizedBox(height: 6),
                  Text(
                    item.conciseSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: numStyle(TextStyle(fontSize: 11.5, color: t.ink3)),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: t.ink1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.conciseSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: numStyle(
                            TextStyle(fontSize: 11.5, color: t.ink3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    item.isBiliUpload ? '已投稿' : '已完成',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: t.emerald,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _HeroMetricPair extends StatelessWidget {
  const _HeroMetricPair({
    required this.value,
    required this.label,
    required this.valueColor,
    required this.labelColor,
  });

  final String value;
  final String label;
  final Color valueColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: numStyle(
            TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 11, color: labelColor)),
      ],
    );
  }
}

class _QuickBareAction extends StatelessWidget {
  const _QuickBareAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final BareIconKind icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BareDuotoneIcon(icon, size: 23),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: t.ink1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
