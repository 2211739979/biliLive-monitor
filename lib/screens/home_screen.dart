import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';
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
    final freeText =
        disk != null ? '${disk.freeGb.toStringAsFixed(1)}G' : '--';

    // Sort active recordings first so the lead item showcases live timer + `看直播 ›`.
    final sorted = List<RecorderItem>.from(rooms)
      ..sort((a, b) {
        final sa = a.isRecording ? 0 : (a.living ? 1 : 2);
        final sb = b.isRecording ? 0 : (b.living ? 1 : 2);
        return sa.compareTo(sb);
      });

    final lead = sorted.isNotEmpty ? sorted.first : null;
    final subRooms =
        sorted.length > 1 ? sorted.sublist(1) : const <RecorderItem>[];
    final sentinel = controller.sentinel;

    return ColoredBox(
      color: t.headBg,
      child: Column(
        children: [
          // Top Cool Mist Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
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
                                    color: t.red,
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
            child: Transform.translate(
              offset: const Offset(0, -18),
              child: Container(
                width: double.infinity,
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
                              icon: BareIconKind.add,
                              label: '添加',
                              onTap: () async {
                                await controller.checkClipboardForLiveUrl(
                                  forceOpenSheet: true,
                                );
                                if (!context.mounted) return;
                                final clipUrl =
                                    controller.consumePendingQuickAddUrl();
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
                                final msg =
                                    await controller.cleanCompletedOutputs();
                                if (context.mounted) showFlushToast(context, msg);
                              },
                            ),
                          ],
                        ),
                      ),

                      // Flush Inline Sentinel Row directly on #FFFFFF
                      InkWell(
                        onTap: () async {
                          if (sentinel.failedTask != null &&
                              sentinel.failedTask!.canRestart) {
                            await controller.api
                                .restartTask(sentinel.failedTask!.taskId);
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
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 9),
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
                                  color:
                                      sentinel.isNormal ? t.emerald : t.orange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Flush Section Header
                      Padding(
                        padding: const EdgeInsets.only(top: 20, bottom: 4),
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
                              child: Text(
                                '全部 ›',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.ink3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (lead == null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 38),
                          child: Center(
                            child: Text(
                              controller.isRefreshing
                                  ? '正在同步直播间列表…'
                                  : '暂无监控直播间，点击上方「添加」或从直播 App 分享链接即可',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: t.ink3),
                            ),
                          ),
                        )
                      else ...[
                        _LeadRoomRow(
                          room: lead,
                          now: now,
                          hasBottomBorder: subRooms.isNotEmpty,
                          onTap: () => onOpenRoom(lead),
                        ),
                        for (var i = 0; i < subRooms.length; i++)
                          _CompactRoomRow(
                            room: subRooms[i],
                            now: now,
                            hasBottomBorder: i < subRooms.length - 1,
                            onTap: () => onOpenRoom(subRooms[i]),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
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
        Text(
          label,
          style: TextStyle(fontSize: 11, color: labelColor),
        ),
      ],
    );
  }
}

class _QuickBareAction extends StatelessWidget {
  const _QuickBareAction({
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

class _LeadRoomRow extends StatelessWidget {
  const _LeadRoomRow({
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
    final isSkip = room.runStatus == RoomRunStatus.skipped;
    final dotColor = isRec ? t.red : (isSkip ? t.amber : t.emerald);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBottomBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusDot(color: dotColor),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          room.ownerName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: t.ink1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        room.platformLabel,
                        style: TextStyle(fontSize: 11.5, color: t.ink3),
                      ),
                    ],
                  ),
                  if (isRec) ...[
                    const SizedBox(height: 9),
                    Text(
                      room.elapsedText(now),
                      style: numStyle(
                        TextStyle(
                          fontSize: 24,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          color: t.red,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    room.metaSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: t.ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Pure inline flush text action (ZERO capsule outline!)
            Text(
              isRec ? '看直播 ›' : (isSkip ? '已跳过 ›' : '详情 ›'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isRec ? t.red : (isSkip ? t.amber : t.ink2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactRoomRow extends StatelessWidget {
  const _CompactRoomRow({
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
    final isSkip = room.runStatus == RoomRunStatus.skipped;
    final dotColor = isRec ? t.red : (isSkip ? t.amber : t.emerald);
    final rightColor = isRec ? t.red : (isSkip ? t.amber : t.ink2);
    final rightTxt = isRec
        ? room.elapsedText(now)
        : (isSkip ? '已跳过 · 直播中' : room.elapsedText(now));

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBottomBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            StatusDot(color: dotColor),
            const SizedBox(width: 8),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      room.ownerName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: t.ink1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    room.platformLabel,
                    style: TextStyle(fontSize: 11.5, color: t.ink3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              rightTxt,
              style: numStyle(
                TextStyle(
                  fontSize: 13,
                  fontWeight: isRec ? FontWeight.w700 : FontWeight.w500,
                  color: rightColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
