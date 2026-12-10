import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

/// 1:1 Finalized Ultra-Minimalist Queue Screen (`③ 队列`).
/// - Minimal 3-word underline tabs (`全部 / 进行中 / 已完成`).
/// - Concise progress rows (4-10 char subtitles), tap running item to toggle `暂停 | 中止`,
///   tap completed Bilibili manuscript `稿件 ›` to jump straight to Bilibili video.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key, required this.controller});

  final BaoLiveController controller;

  static const _filters = ['all', 'run', 'done'];
  static const _labels = ['全部', '进行中', '已完成'];

  Future<void> _openCompletedManuscript(
    BuildContext context,
    QueueTaskItem item,
  ) async {
    final out = item.output?.trim() ?? '';
    if (item.isBiliUpload && out.isNotEmpty) {
      final isBv = out.toUpperCase().startsWith('BV');
      final appUri = Uri.parse('bilibili://video/$out');
      try {
        final opened = await launchUrl(
          appUri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return;
      } catch (_) {}
      final webUri = Uri.parse(
        isBv
            ? 'https://www.bilibili.com/video/$out'
            : 'https://www.bilibili.com/video/av$out',
      );
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
      return;
    }
    if (context.mounted) {
      showFlushToast(context, '任务已完成');
    }
  }

  Future<void> _confirmClearCompleted(BuildContext context) async {
    final completedCount = controller.tasks.where((t) => t.isCompleted).length;
    if (completedCount == 0) {
      showFlushToast(context, '没有可清空的完成记录');
      return;
    }
    final t = BaoTokens.of(context);
    final confirmed = await showFlushBottomSheet<bool>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              '确定清空 $completedCount 条已完成记录？',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: t.ink1,
              ),
            ),
          ),
          FlushTwoActionRow(
            leftLabel: '取消',
            onLeftTap: () => Navigator.of(ctx).pop(false),
            rightLabel: '清空',
            rightColor: t.red,
            onRightTap: () => Navigator.of(ctx).pop(true),
            topBorder: true,
            bottomBorder: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final cleared = await controller.clearFinishedQueueRecords();
      if (context.mounted) {
        showFlushToast(
          context,
          cleared > 0 ? '已清空 $cleared 条记录' : '没有可清空的完成记录',
        );
      }
    } catch (e) {
      if (context.mounted) showFlushToast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final filterIdx = _filters.indexOf(controller.queueFilter).clamp(0, 2);

    final visible = controller.tasks.where((item) {
      if (controller.queueFilter == 'run') return item.isActive;
      if (controller.queueFilter == 'done') return item.isCompleted;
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
                    '队列',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: t.ink1,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _confirmClearCompleted(context),
                    child: Text(
                      '清空完成',
                      style: TextStyle(fontSize: 12.5, color: t.ink3),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: FlushUnderlineTabs(
                labels: _labels,
                selectedIndex: filterIdx,
                onSelected: (idx) => controller.setQueueFilter(_filters[idx]),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                color: t.navActive,
                backgroundColor: t.canvas,
                onRefresh: () => controller.refreshTasksOnly(),
                child: visible.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 56),
                            child: Center(
                              child: Text(
                                '暂无记录',
                                style: TextStyle(fontSize: 12.5, color: t.ink3),
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final item = visible[index];
                          final hasBorder = index < visible.length - 1;
                          if (item.isCompleted) {
                            return _CompletedTaskRow(
                              item: item,
                              hasBorder: hasBorder,
                              onTap: () =>
                                  _openCompletedManuscript(context, item),
                            );
                          }
                          return _ActiveTaskRow(
                            item: item,
                            controller: controller,
                            expanded: controller.expandedTaskId == item.taskId,
                            hasBorder: hasBorder,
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

class _ActiveTaskRow extends StatelessWidget {
  const _ActiveTaskRow({
    required this.item,
    required this.controller,
    required this.expanded,
    required this.hasBorder,
  });

  final QueueTaskItem item;
  final BaoLiveController controller;
  final bool expanded;
  final bool hasBorder;

  Color _accentColor(BaoTokens t) {
    if (item.isError) return t.red;
    if (item.isPaused) return t.amber;
    if (item.isBiliUpload) return t.violet;
    if (item.isEncoding) return t.blue;
    return t.emerald;
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final accent = _accentColor(t);
    final pct = item.effectiveProgress;

    return InkWell(
      onTap: item.isError
          ? null
          : () => controller.toggleExpandedTask(item.taskId),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (item.isError) ...[
                        StatusDot(color: t.red),
                        const SizedBox(width: 7),
                      ],
                      Expanded(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: t.ink1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (item.isError && item.canRestart)
                  GestureDetector(
                    onTap: () async {
                      try {
                        await controller.api.restartTask(item.taskId);
                        await controller.refreshTasksOnly();
                        if (context.mounted) {
                          showFlushToast(context, '已恢复续传');
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showFlushToast(context, e.toString());
                        }
                      }
                    },
                    child: Text(
                      '继续 ›',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: t.red,
                      ),
                    ),
                  )
                else
                  Text(
                    item.isPaused
                        ? '暂停'
                        : (item.isPending ? '排队' : '${pct.round()}%'),
                    style: numStyle(
                      TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            ThinProgressBar(progress: pct / 100.0, color: accent),
            const SizedBox(height: 8),
            Text(
              item.conciseSubtitle,
              style: numStyle(
                TextStyle(fontSize: 11.5, color: item.isError ? t.red : t.ink3),
              ),
            ),

            // Default collapsed: only shows minimal 2-word `暂停 | 中止` when tapped!
            if (expanded && !item.isError) ...[
              const SizedBox(height: 10),
              FlushTwoActionRow(
                leftLabel: item.canResume ? '继续' : '暂停',
                onLeftTap: () async {
                  try {
                    if (item.isPaused) {
                      await controller.api.resumeTask(item.taskId);
                    } else if (item.isPending) {
                      await controller.api.startTask(item.taskId);
                    } else if (item.canPause) {
                      await controller.api.pauseTask(item.taskId);
                    }
                    await controller.refreshTasksOnly();
                  } catch (e) {
                    if (context.mounted) showFlushToast(context, e.toString());
                  }
                },
                rightLabel: '中止',
                rightColor: t.red,
                rightBold: false,
                onRightTap: () async {
                  try {
                    await controller.api.cancelTask(item);
                    controller.toggleExpandedTask(item.taskId);
                    await controller.refreshTasksOnly();
                    if (context.mounted) showFlushToast(context, '已中止任务');
                  } catch (e) {
                    if (context.mounted) showFlushToast(context, e.toString());
                  }
                },
                topBorder: true,
                bottomBorder: false,
                verticalPadding: 11,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompletedTaskRow extends StatelessWidget {
  const _CompletedTaskRow({
    required this.item,
    required this.hasBorder,
    required this.onTap,
  });

  final QueueTaskItem item;
  final bool hasBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final hasLink =
        item.isBiliUpload && (item.output?.trim().isNotEmpty ?? false);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: t.ink1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.conciseSubtitle,
                    style: numStyle(TextStyle(fontSize: 11.5, color: t.ink3)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              hasLink ? '稿件 ›' : '已完成',
              style: TextStyle(
                fontSize: 12.5,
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
