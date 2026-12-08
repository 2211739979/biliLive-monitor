import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

/// 1-Second Pure-White Quick-Add Sheet triggered by OS Share Intent, Clipboard Sensing, or `+ 添加`.
/// Zero gray boxes, zero capsule buttons, pure-text `取消 | 确认添加` hairline action row.
Future<void> openQuickAddSheet({
  required BuildContext context,
  required BaoLiveController controller,
  String? initialUrl,
}) {
  return showFlushBottomSheet<void>(
    context: context,
    builder: (ctx) => _QuickAddSheetBody(
      controller: controller,
      initialUrl: initialUrl ?? '',
    ),
  );
}

class _QuickAddSheetBody extends StatefulWidget {
  const _QuickAddSheetBody({
    required this.controller,
    required this.initialUrl,
  });

  final BaoLiveController controller;
  final String initialUrl;

  @override
  State<_QuickAddSheetBody> createState() => _QuickAddSheetBodyState();
}

class _QuickAddSheetBodyState extends State<_QuickAddSheetBody> {
  late final TextEditingController _urlCtrl;
  ResolvedChannel? _resolved;
  bool _resolving = false;
  bool _submitting = false;
  String? _resolveErr;
  bool _autoRecord = true;
  bool _useServerTemplate = true;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.initialUrl);
    if (widget.initialUrl.trim().isNotEmpty) {
      _resolveUrl(widget.initialUrl.trim());
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolveUrl(String raw) async {
    final clean = raw.trim();
    if (clean.isEmpty) return;
    setState(() {
      _resolving = true;
      _resolveErr = null;
    });
    try {
      final res = await widget.controller.api.resolveChannel(clean);
      if (!mounted) return;
      if (res != null) {
        setState(() => _resolved = res);
      } else {
        setState(() => _resolveErr = '未能识别该链接，请输入标准直播间地址');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _resolveErr = e.toString());
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _submit() async {
    var target = _resolved;
    if (target == null) {
      final url = _urlCtrl.text.trim();
      if (url.isEmpty) {
        setState(() => _resolveErr = '请粘贴或输入直播间链接');
        return;
      }
      await _resolveUrl(url);
      target = _resolved;
      if (target == null) return;
    }

    setState(() => _submitting = true);
    try {
      await widget.controller.api.addRecorder(
        channel: target,
        autoRecord: _autoRecord,
        useServerUploadTemplate: _useServerTemplate,
      );
      await widget.controller.refreshAll(silent: true);
      if (!mounted) return;
      Navigator.of(context).pop();
      showFlushToast(context, '已添加「${target.owner}」监控');
    } catch (e) {
      if (!mounted) return;
      setState(() => _resolveErr = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final hasInitial = widget.initialUrl.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '添加直播间监控',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: t.ink1,
              ),
            ),
            if (_resolving)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: t.navActive,
                ),
              )
            else if (_resolved != null && hasInitial)
              Text(
                '链接已识别',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: t.emerald,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (_resolved != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.line, width: 1)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusDot(color: t.pink),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              _resolved!.owner,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: t.ink1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _resolved!.platformLabel,
                            style: TextStyle(fontSize: 11.5, color: t.ink3),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _resolved!.sourceUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: numStyle(
                          TextStyle(fontSize: 11.5, color: t.ink3),
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _resolved = null),
                  child: Text(
                    '修改',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: t.ink3,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          FlushUnderlineField(
            label: '直播间链接（B站 / 斗鱼 / 虎牙 / 抖音）',
            controller: _urlCtrl,
            hintText: '粘贴分享链接或 https://live.bilibili.com/房间号',
            keyboardType: TextInputType.url,
            onSubmitted: _resolveUrl,
            trailing: GestureDetector(
              onTap: () => _resolveUrl(_urlCtrl.text),
              child: Text(
                '解析',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: t.navActive,
                ),
              ),
            ),
          ),

        if (_resolveErr != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _resolveErr!,
              style: TextStyle(fontSize: 11.5, color: t.red),
            ),
          ),

        // Switch 1: 开播自动录制
        InkWell(
          onTap: () => setState(() => _autoRecord = !_autoRecord),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.line, width: 1)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '开播自动录制',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: t.ink1,
                  ),
                ),
                FlushSwitch(value: _autoRecord),
              ],
            ),
          ),
        ),

        // Switch 2: 套用服务器默认投稿模板
        InkWell(
          onTap: () => setState(() => _useServerTemplate = !_useServerTemplate),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '套用服务器默认投稿模板',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: t.ink1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '沿用网页端预设分区、标题与压制参数',
                        style: TextStyle(fontSize: 11.5, color: t.ink3),
                      ),
                    ],
                  ),
                ),
                FlushSwitch(value: _useServerTemplate),
              ],
            ),
          ),
        ),

        // Pure-text hairline 2-action row (ZERO capsule buttons, ZERO symbols!)
        FlushTwoActionRow(
          leftLabel: '取消',
          leftColor: t.ink2,
          onLeftTap: () => Navigator.of(context).pop(),
          rightLabel: '确认添加',
          onRightTap: _submit,
          topBorder: true,
          bottomBorder: false,
          verticalPadding: 14,
          busySide: _submitting ? 1 : null,
        ),
      ],
    );
  }
}
