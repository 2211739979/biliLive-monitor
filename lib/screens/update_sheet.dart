import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../services/native_bridge.dart';
import '../services/update_service.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

/// Parsed structured changelog entry rendered in the Plan B update sheet.
class ReleaseNoteEntry {
  const ReleaseNoteEntry({required this.tag, required this.text});

  /// Semantic label: `新增` | `优化` | `修复` | `更新`.
  final String tag;
  final String text;
}

/// Parses Markdown release notes (from `CHANGELOG.md` or GitHub Releases) into
/// clean, readable entries while stripping raw Markdown syntax and compare URLs.
List<ReleaseNoteEntry> parseReleaseNoteEntries(String raw) {
  final lines = raw.split(RegExp(r'\r?\n'));
  final entries = <ReleaseNoteEntry>[];
  var currentTag = '更新';

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;

    // Skip GitHub auto-generated compare footer & top version headers.
    if (trimmed.startsWith('**Full Changelog**') ||
        trimmed.startsWith('Full Changelog:') ||
        RegExp(r'^##\s+v?\d+\.\d+').hasMatch(trimmed)) {
      continue;
    }

    // Detect section headings (`### 功能`, `### 优化`, `### Bug 修复`).
    if (trimmed.startsWith('#')) {
      final heading = trimmed.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      if (heading.contains('功能') ||
          heading.contains('新增') ||
          heading.toLowerCase().contains('feat')) {
        currentTag = '新增';
      } else if (heading.contains('修复') ||
          heading.toLowerCase().contains('fix') ||
          heading.toLowerCase().contains('bug')) {
        currentTag = '修复';
      } else if (heading.contains('优化') ||
          heading.contains('改进') ||
          heading.toLowerCase().contains('perf')) {
        currentTag = '优化';
      } else {
        currentTag = '更新';
      }
      continue;
    }

    var text = trimmed
        .replaceFirst(RegExp(r'^[-*•·]\s+'), '')
        .replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'$1')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]+\)'), r'$1')
        .trim();
    if (text.isEmpty) continue;
    if (RegExp(r'^https?://\S+$').hasMatch(text)) continue;

    var tag = currentTag;
    if (tag == '更新') {
      if (text.startsWith('修复')) {
        tag = '修复';
      } else if (text.startsWith('新增') || text.startsWith('支持')) {
        tag = '新增';
      } else if (text.startsWith('优化')) {
        tag = '优化';
      }
    }
    entries.add(ReleaseNoteEntry(tag: tag, text: text));
  }

  if (entries.isEmpty) {
    return const [ReleaseNoteEntry(tag: '优化', text: '稳定性与使用体验优化')];
  }
  return entries;
}

/// Pure-white zero-card, zero-capsule editorial update sheet (Plan B).
/// When [isAutoPrompt] is true, cancelling or dismissing remembers the version
/// so the user isn't nagged again until a newer release ships.
Future<void> openUpdateSheet({
  required BuildContext context,
  required BaoLiveController controller,
  AppReleaseInfo? preloaded,
  bool isAutoPrompt = false,
}) async {
  final started = await showFlushBottomSheet<bool>(
    context: context,
    builder: (ctx) =>
        _UpdateSheetBody(controller: controller, preloaded: preloaded),
  );
  if (isAutoPrompt && started != true) {
    final ver = preloaded?.version ?? controller.availableUpdate?.version;
    if (ver != null && ver.isNotEmpty) {
      await controller.dismissUpdatePrompt(ver);
    }
  }
}

class _UpdateSheetBody extends StatefulWidget {
  const _UpdateSheetBody({required this.controller, this.preloaded});

  final BaoLiveController controller;
  final AppReleaseInfo? preloaded;

  @override
  State<_UpdateSheetBody> createState() => _UpdateSheetBodyState();
}

class _UpdateSheetBodyState extends State<_UpdateSheetBody> {
  AppReleaseInfo? _release;
  bool _checking = false;
  bool _downloading = false;
  double _progress = 0.0;
  String _statusText = '';
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _release = widget.preloaded ?? widget.controller.availableUpdate;
    if (_release == null) {
      _runCheck();
    }
  }

  Future<void> _runCheck() async {
    setState(() {
      _checking = true;
      _errorText = null;
    });
    try {
      final found = await widget.controller.checkAppUpdate(silent: false);
      if (!mounted) return;
      setState(() => _release = found);
    } catch (_) {
      if (mounted) setState(() => _errorText = '检查更新失败');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _startUpdate() async {
    final rel = _release;
    if (rel == null) return;

    // On iOS or when no APK asset exists, open GitHub Release page directly.
    if (!Platform.isAndroid || !rel.hasApkAsset) {
      final uri = Uri.tryParse(rel.htmlUrl);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      if (mounted) Navigator.of(context).pop(true);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _errorText = null;
      _statusText = '准备下载新版本…';
    });

    try {
      final apkPath = await widget.controller.updater.downloadApk(
        release: rel,
        onProgress: (p, txt) {
          if (mounted) {
            setState(() {
              _progress = p;
              _statusText = txt;
            });
          }
        },
      );
      final ok = await NativeBridge.instance.installApk(apkPath);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _downloading = false;
          _errorText = '请允许安装未知应用';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _errorText = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Color _tagColor(BaoTokens t, String tag) {
    return switch (tag) {
      '新增' => t.navActive,
      '修复' => t.blue,
      '优化' => t.emerald,
      _ => t.ink2,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final rel = _release;

    if (_checking) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '应用更新',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: t.ink1,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Row(
              children: [
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: t.navActive,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '正在检查最新版本…',
                  style: TextStyle(fontSize: 13, color: t.ink2),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (rel == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '应用更新',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),
              Text(
                'v$kAppVersion',
                style: numStyle(TextStyle(fontSize: 12, color: t.ink3)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              _errorText ?? '已是最新版本',
              style: TextStyle(
                fontSize: 13.5,
                color: _errorText != null ? t.red : t.ink2,
              ),
            ),
          ),
          FlushTwoActionRow(
            leftLabel: '关闭',
            leftColor: t.ink2,
            onLeftTap: () => Navigator.of(context).pop(false),
            rightLabel: '重新检查',
            onRightTap: _runCheck,
            topBorder: true,
            bottomBorder: false,
            verticalPadding: 14,
          ),
        ],
      );
    }

    final entries = parseReleaseNoteEntries(rel.releaseNotes);
    final sizeText = (rel.apkSizeBytes != null && rel.apkSizeBytes! > 0)
        ? formatBytes(rel.apkSizeBytes!)
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Editorial Plan B Header: eyebrow + large version typography
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '新版本可用',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: t.ink3,
              ),
            ),
            if (sizeText != null)
              Text(
                sizeText,
                style: numStyle(TextStyle(fontSize: 12, color: t.ink3)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'v${rel.version}',
              style: numStyle(
                TextStyle(
                  fontSize: 28,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: t.ink1,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '当前 v$kAppVersion',
              style: numStyle(
                TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: t.ink3,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const FlushHairline(),

        // Structured scrollable changelog list (`新增` / `优化` / `修复` flat tags)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < entries.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i < entries.length - 1 ? 11 : 0,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 34,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Text(
                              entries[i].tag,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _tagColor(t, entries[i].tag),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            entries[i].text,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.52,
                              color: t.ink2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),

        if (_downloading) ...[
          ThinProgressBar(progress: _progress, color: t.navActive, height: 4),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _statusText,
                style: numStyle(TextStyle(fontSize: 11.5, color: t.ink3)),
              ),
              Text(
                '${(_progress * 100).round()}%',
                style: numStyle(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: t.navActive,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ] else if (_errorText != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _errorText!,
              style: TextStyle(fontSize: 12, color: t.red),
            ),
          ),
        ],

        // Pure-text hairline action row (ZERO capsule buttons!)
        FlushTwoActionRow(
          leftLabel: '取消',
          leftColor: t.ink2,
          onLeftTap: _downloading
              ? null
              : () => Navigator.of(context).pop(false),
          rightLabel: _downloading ? '下载中…' : '立即更新',
          onRightTap: _downloading ? null : _startUpdate,
          topBorder: true,
          bottomBorder: false,
          verticalPadding: 15,
          busySide: _downloading ? 1 : null,
        ),
      ],
    );
  }
}
