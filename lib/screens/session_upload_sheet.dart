import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/api_client.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

enum SessionUploadSheetMode { session, start, files }

class SessionUploadSheetResult {
  const SessionUploadSheetResult({
    this.cleared = false,
    this.override,
    this.title,
  });

  final bool cleared;
  final SessionUploadOverride? override;
  final String? title;
}

/// Pure-white flush bottom sheet aligned 1:1 with the v2 preview and Web
/// `SessionUploadModal.vue`. Handles:
/// - `session`: modify or clear the active recording's one-shot upload target
/// - `start`: pick a one-shot target and start recording
/// - `files`: pick a target and submit selected video segments to burn + upload
Future<SessionUploadSheetResult?> openSessionUploadSheet({
  required BuildContext context,
  required BaoLiveApiClient api,
  required SessionUploadSheetMode mode,
  SessionUploadOverride? initialOverride,
  int fileCount = 0,
}) {
  return showFlushBottomSheet<SessionUploadSheetResult>(
    context: context,
    builder: (ctx) => _SessionUploadSheet(
      api: api,
      mode: mode,
      initialOverride: initialOverride,
      fileCount: fileCount,
    ),
  );
}

class _SessionUploadSheet extends StatefulWidget {
  const _SessionUploadSheet({
    required this.api,
    required this.mode,
    this.initialOverride,
    required this.fileCount,
  });

  final BaoLiveApiClient api;
  final SessionUploadSheetMode mode;
  final SessionUploadOverride? initialOverride;
  final int fileCount;

  @override
  State<_SessionUploadSheet> createState() => _SessionUploadSheetState();
}

class _SessionUploadSheetState extends State<_SessionUploadSheet> {
  final _nameCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();

  bool _loading = true;
  bool _loadingSeasons = false;
  bool _pickingSeason = false;
  bool _userEditedName = false;

  List<BiliPresetOption> _presets = const [];
  List<BiliSeasonOption> _seasons = const [];
  int? _defaultUid;
  int? _loadedSeasonUid;

  String? _selectedPresetId;
  int? _selectedSeasonId;
  int? _selectedSectionId;

  @override
  void initState() {
    super.initState();
    final init = widget.initialOverride;
    _selectedPresetId = init?.uploadPresetId;
    _selectedSeasonId = init?.seasonId;
    _selectedSectionId = init?.sectionId;
    _nameCtrl.text = init?.usernameOverride ?? '';
    _loadInitial();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  BiliPresetOption? get _selectedPreset {
    if (_selectedPresetId == null) return null;
    for (final p in _presets) {
      if (p.id == _selectedPresetId) return p;
    }
    return null;
  }

  BiliSeasonOption? get _selectedSeason {
    if (_selectedSeasonId == null) return null;
    for (final s in _seasons) {
      if (s.id == _selectedSeasonId) return s;
    }
    return null;
  }

  int? get _effectiveUid {
    return _selectedPreset?.uid ?? widget.initialOverride?.uid ?? _defaultUid;
  }

  bool get _canSubmit =>
      (_selectedPresetId != null && _selectedPresetId!.isNotEmpty) ||
      _selectedSeasonId != null;

  String get _sheetTitle {
    switch (widget.mode) {
      case SessionUploadSheetMode.session:
        return '本场投稿目标';
      case SessionUploadSheetMode.start:
        return '指定合集开录';
      case SessionUploadSheetMode.files:
        return '压制并投稿 · ${widget.fileCount} 段';
    }
  }

  String get _confirmLabel {
    switch (widget.mode) {
      case SessionUploadSheetMode.session:
        return '保存';
      case SessionUploadSheetMode.start:
        return '开始录制';
      case SessionUploadSheetMode.files:
        return '提交投稿';
    }
  }

  Future<void> _loadInitial() async {
    try {
      final results = await Future.wait([
        widget.api.getVideoPresets(),
        widget.api.getDefaultWebhookUid(),
      ]);
      if (!mounted) return;
      _presets = results[0] as List<BiliPresetOption>;
      _defaultUid = results[1] as int?;
      await _loadSeasons(force: false);
    } catch (e) {
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSeasons({required bool force}) async {
    final uid = _effectiveUid;
    if (uid == null) return;
    if (!force && _loadedSeasonUid == uid && _seasons.isNotEmpty) return;
    setState(() => _loadingSeasons = true);
    try {
      final list = await widget.api.getBiliSeasons(uid);
      if (!mounted) return;
      setState(() {
        _seasons = list;
        _loadedSeasonUid = uid;
      });
    } catch (e) {
      if (mounted && force) showFlushToast(context, '获取合集失败');
    } finally {
      if (mounted) setState(() => _loadingSeasons = false);
    }
  }

  void _togglePreset(BiliPresetOption preset) {
    setState(() {
      if (_selectedPresetId == preset.id) {
        _selectedPresetId = null;
      } else {
        _selectedPresetId = preset.id;
        if (!_userEditedName || _nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = preset.name;
          _userEditedName = false;
        }
      }
    });
    if (preset.uid != null && preset.uid != _loadedSeasonUid) {
      _loadSeasons(force: false);
    }
  }

  void _pickSeason(BiliSeasonOption? season) {
    setState(() {
      if (season == null) {
        _selectedSeasonId = null;
        _selectedSectionId = null;
      } else {
        _selectedSeasonId = season.id;
        _selectedSectionId = season.defaultSectionId;
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = season.title;
        }
      }
      _pickingSeason = false;
    });
  }

  String _buildLabel() {
    final preset = _selectedPreset;
    final season = _selectedSeason;
    final name = _nameCtrl.text.trim();
    if (season != null && preset != null && season.id != preset.seasonId) {
      return '${name.isNotEmpty ? name : preset.name} → ${season.title}';
    }
    if (name.isNotEmpty) return name;
    if (preset != null) return preset.name;
    if (season != null) return season.title;
    if (_selectedSeasonId != null) return '合集 $_selectedSeasonId';
    return '';
  }

  void _confirm() {
    if (!_canSubmit) return;
    final preset = _selectedPreset;
    final rawName = _nameCtrl.text.trim();
    final username = rawName.isNotEmpty ? rawName : preset?.name;
    final label = _buildLabel();
    final override = SessionUploadOverride(
      oneShot: true,
      uploadPresetId: _selectedPresetId,
      seasonId: _selectedSeasonId,
      sectionId: _selectedSeasonId != null ? _selectedSectionId : null,
      uid: _effectiveUid,
      usernameOverride: username,
      label: label.isNotEmpty ? label : null,
    );
    final title = widget.mode == SessionUploadSheetMode.files
        ? _titleCtrl.text.trim()
        : '';
    Navigator.of(context).pop(
      SessionUploadSheetResult(
        override: override,
        title: title.isNotEmpty ? title : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: _pickingSeason ? _buildSeasonView(t) : _buildMainView(t),
    );
  }

  Widget _buildMainView(BaoTokens t) {
    final hasExisting =
        widget.mode == SessionUploadSheetMode.session &&
        widget.initialOverride != null;
    final seasonText = _selectedSeason != null
        ? _selectedSeason!.title
        : (_selectedSeasonId != null
              ? '合集 $_selectedSeasonId'
              : '跟随所选预设');

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _sheetTitle,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '关闭',
                    style: TextStyle(fontSize: 13, color: t.ink2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: t.blue,
                  ),
                ),
              ),
            )
          else ...[
            Text(
              '上传预设',
              style: TextStyle(fontSize: 11.5, color: t.ink3),
            ),
            const SizedBox(height: 4),
            if (_presets.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.line, width: 1)),
                ),
                child: Text(
                  '暂无可用上传预设',
                  style: TextStyle(fontSize: 13, color: t.ink3),
                ),
              )
            else
              Container(
                constraints: const BoxConstraints(maxHeight: 168),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.line, width: 1)),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _presets.length,
                  itemBuilder: (context, index) {
                    final preset = _presets[index];
                    final selected = _selectedPresetId == preset.id;
                    return InkWell(
                      onTap: () => _togglePreset(preset),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: index == _presets.length - 1
                                ? BorderSide.none
                                : BorderSide(color: t.line, width: 1),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                preset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: selected ? t.blue : t.ink1,
                                ),
                              ),
                            ),
                            Text(
                              preset.seasonId != null
                                  ? '合集 ${preset.seasonId}${selected ? ' ✓' : ''}'
                                  : (selected ? '✓' : ''),
                              style: numStyle(
                                TextStyle(fontSize: 11.5, color: t.ink3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 11),
            Text(
              '主播名',
              style: TextStyle(fontSize: 11.5, color: t.ink3),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.line, width: 1)),
              ),
              child: TextField(
                controller: _nameCtrl,
                style: TextStyle(fontSize: 14, color: t.ink1),
                decoration: InputDecoration(
                  hintText: '如：银色虞姬',
                  hintStyle: TextStyle(fontSize: 13.5, color: t.ink3),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
                onChanged: (_) => _userEditedName = true,
              ),
            ),
            InkWell(
              onTap: () {
                setState(() => _pickingSeason = true);
                _loadSeasons(force: false);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.line, width: 1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'B站合集',
                      style: TextStyle(fontSize: 11.5, color: t.ink3),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            seasonText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: _selectedSeasonId != null
                                  ? t.ink1
                                  : t.ink2,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 17,
                          color: t.ink3,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (widget.mode == SessionUploadSheetMode.files) ...[
              const SizedBox(height: 11),
              Text(
                '自定义标题',
                style: TextStyle(fontSize: 11.5, color: t.ink3),
              ),
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.line, width: 1)),
                ),
                child: TextField(
                  controller: _titleCtrl,
                  style: TextStyle(fontSize: 14, color: t.ink1),
                  decoration: InputDecoration(
                    hintText: '留空沿用文件名标题',
                    hintStyle: TextStyle(fontSize: 13.5, color: t.ink3),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            FlushTwoActionRow(
              leftLabel: hasExisting ? '清除目标' : '取消',
              leftColor: hasExisting ? t.amber : t.ink2,
              onLeftTap: () {
                if (hasExisting) {
                  Navigator.of(context).pop(
                    const SessionUploadSheetResult(cleared: true),
                  );
                } else {
                  Navigator.of(context).pop();
                }
              },
              rightLabel: _confirmLabel,
              rightColor: _canSubmit ? t.blue : t.ink3,
              onRightTap: _canSubmit ? _confirm : () {},
              topBorder: true,
              bottomBorder: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSeasonView(BaoTokens t) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GestureDetector(
              onTap: () => setState(() => _pickingSeason = false),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '‹ 返回',
                  style: TextStyle(fontSize: 13, color: t.ink2),
                ),
              ),
            ),
            Text(
              '选择 B 站合集',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: t.ink1,
              ),
            ),
            GestureDetector(
              onTap: _loadingSeasons ? null : () => _loadSeasons(force: true),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _loadingSeasons ? '刷新中' : '刷新',
                  style: TextStyle(
                    fontSize: 13,
                    color: _loadingSeasons ? t.ink3 : t.blue,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView(
            shrinkWrap: true,
            children: [
              InkWell(
                onTap: () => _pickSeason(null),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.line, width: 1)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '跟随所选预设',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: _selectedSeasonId == null
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _selectedSeasonId == null ? t.blue : t.ink1,
                        ),
                      ),
                      if (_selectedSeasonId == null)
                        Text(
                          '✓',
                          style: TextStyle(fontSize: 12, color: t.blue),
                        ),
                    ],
                  ),
                ),
              ),
              if (_loadingSeasons && _seasons.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: t.blue,
                      ),
                    ),
                  ),
                )
              else
                ..._seasons.map((season) {
                  final selected = _selectedSeasonId == season.id;
                  return InkWell(
                    onTap: () => _pickSeason(season),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: t.line, width: 1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              season.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected ? t.blue : t.ink1,
                              ),
                            ),
                          ),
                          Text(
                            '${season.id}${selected ? ' ✓' : ''}',
                            style: numStyle(
                              TextStyle(fontSize: 11.5, color: t.ink3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}
