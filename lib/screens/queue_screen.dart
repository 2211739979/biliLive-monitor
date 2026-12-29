import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';

/// 1:1 Finalized Ultra-Minimalist Queue Screen (`③ 队列`).
/// - Minimal 3-word underline tabs (`全部 / 进行中 / 已完成`).
/// - Concise progress rows with bare line pause/play & cancel icons (Plan D),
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
                  Semantics(
                    button: true,
                    label: '清空已完成记录',
                    child: Material(
                      color: t.isDark
                          ? t.red.withValues(alpha: 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      child: InkWell(
                        onTap: () => _confirmClearCompleted(context),
                        borderRadius: BorderRadius.circular(7),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: t.isDark
                                  ? t.red.withValues(alpha: 0.42)
                                  : t.lineStrong,
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '清空完成',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: t.isDark ? t.red : t.ink2,
                            ),
                          ),
                        ),
                      ),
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

class _ActiveTaskRow extends StatefulWidget {
  const _ActiveTaskRow({
    required this.item,
    required this.controller,
    required this.hasBorder,
  });

  final QueueTaskItem item;
  final BaoLiveController controller;
  final bool hasBorder;

  @override
  State<_ActiveTaskRow> createState() => _ActiveTaskRowState();
}

class _ActiveTaskRowState extends State<_ActiveTaskRow> {
  bool _busy = false;

  QueueTaskItem get item => widget.item;
  BaoLiveController get controller => widget.controller;

  Color _accentColor(BaoTokens t) {
    if (item.isError) return t.red;
    if (item.isPaused) return t.amber;
    if (item.isBiliUpload) return t.violet;
    if (item.isEncoding) return t.blue;
    return t.emerald;
  }

  Future<void> _showErrorDetails() async {
    final fullError = item.error?.trim();
    if (fullError == null || fullError.isEmpty) return;
    final t = BaoTokens.of(context);
    await showFlushBottomSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '任务错误详情',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: t.ink1,
                  ),
                ),
              ),
              Text(
                '执行失败 · ${item.effectiveProgress.round()}%',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: t.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.52,
            ),
            child: SingleChildScrollView(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.isDark
                      ? const Color(0xFF111113)
                      : const Color(0xFFF6F7F9),
                  border: Border.all(color: t.lineStrong),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  fullError,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    fontFamily: 'monospace',
                    color: t.ink1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: fullError));
                  if (ctx.mounted) showFlushToast(ctx, '错误详情已复制');
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('复制错误'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('关闭'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _togglePauseOrResume() async {
    if (_busy) return;
    setState(() => _busy = true);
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
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmCancel() async {
    if (_busy) return;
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
              '确定中止该任务？',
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
            rightLabel: '中止',
            rightColor: t.red,
            onRightTap: () => Navigator.of(ctx).pop(true),
            topBorder: true,
            bottomBorder: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await controller.api.cancelTask(item);
      await controller.refreshTasksOnly();
      if (mounted) showFlushToast(context, '已中止任务');
    } catch (e) {
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final accent = _accentColor(t);
    final pct = item.effectiveProgress;
    final showPauseToggle = !item.isError && (item.canResume || item.canPause);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: widget.hasBorder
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
          Row(
            children: [
              Expanded(
                child: item.isError && (item.error?.trim().isNotEmpty ?? false)
                    ? InkWell(
                        onTap: _showErrorDetails,
                        borderRadius: BorderRadius.circular(5),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              StatusDot(color: t.red),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item.conciseSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: numStyle(
                                    TextStyle(fontSize: 11.5, color: t.red),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '查看详情',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Text(
                        item.conciseSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: numStyle(
                          TextStyle(
                            fontSize: 11.5,
                            color: item.isError ? t.red : t.ink3,
                          ),
                        ),
                      ),
              ),
              if (!item.isError) ...[
                const SizedBox(width: 8),
                AnimatedOpacity(
                  opacity: _busy ? 0.35 : 1.0,
                  duration: const Duration(milliseconds: 140),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showPauseToggle)
                        _QueueBareIconBtn(
                          tooltip: item.canResume ? '继续' : '暂停',
                          kind: item.canResume
                              ? BareIconKind.taskPlay
                              : BareIconKind.taskPause,
                          color: item.canResume ? t.navActive : t.ink2,
                          onTap: _togglePauseOrResume,
                        ),
                      if (showPauseToggle) const SizedBox(width: 6),
                      _QueueBareIconBtn(
                        tooltip: '中止',
                        kind: BareIconKind.taskCancel,
                        color: t.ink3,
                        onTap: _confirmCancel,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _QueueBareIconBtn extends StatelessWidget {
  const _QueueBareIconBtn({
    required this.tooltip,
    required this.kind,
    required this.color,
    required this.onTap,
  });

  final String tooltip;
  final BareIconKind kind;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 28,
          height: 24,
          child: Center(
            child: BareDuotoneIcon(kind, size: 16, primaryOverride: color),
          ),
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
