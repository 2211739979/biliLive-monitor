import 'dart:async';
import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/flush_primitives.dart';

/// Opens the pure-white per-room settings bottom sheet (auto-record, audio-only,
/// live-start notification synced with `GET /recorder/:id`, and room deletion).
/// Returns `true` if the room was deleted.
Future<bool?> openRoomSettingsSheet({
  required BuildContext context,
  required BaoLiveController controller,
  required RecorderItem room,
}) {
  return showFlushBottomSheet<bool>(
    context: context,
    builder: (ctx) => RoomSettingsSheet(controller: controller, room: room),
  );
}

class RoomSettingsSheet extends StatefulWidget {
  const RoomSettingsSheet({
    super.key,
    required this.controller,
    required this.room,
  });

  final BaoLiveController controller;
  final RecorderItem room;

  @override
  State<RoomSettingsSheet> createState() => _RoomSettingsSheetState();
}

class _RoomSettingsSheetState extends State<RoomSettingsSheet> {
  late bool _autoRec;
  late bool _onlyAudio;
  late bool _notify;
  bool _loadingConfig = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _autoRec = !widget.room.disableAutoCheck;
    _onlyAudio = widget.room.onlyAudio;
    _notify = widget.room.liveStartNotification;
    unawaited(_loadRealConfig());
  }

  /// `/recorder/list` omits `liveStartNotification`, so fetch the full room
  /// config from `GET /recorder/:id` to show the true saved switch states.
  Future<void> _loadRealConfig() async {
    try {
      final cfg = await widget.controller.api.getRecorderConfig(widget.room.id);
      if (!mounted) return;
      if (cfg.isNotEmpty) {
        final liveNotify = cfg['liveStartNotification'] == true;
        widget.controller.setRoomLiveNotifyCached(widget.room.id, liveNotify);
        setState(() {
          if (cfg.containsKey('disableAutoCheck')) {
            _autoRec = cfg['disableAutoCheck'] != true;
          }
          if (cfg.containsKey('onlyAudio')) {
            _onlyAudio = cfg['onlyAudio'] == true;
          }
          _notify = liveNotify;
        });
      }
    } catch (_) {
      // Keep list-derived values if offline.
    } finally {
      if (mounted) setState(() => _loadingConfig = false);
    }
  }

  Future<void> _applyPatch({
    bool? autoRec,
    bool? onlyAudio,
    bool? notify,
  }) async {
    if (_loadingConfig || _saving) return;
    final prevAuto = _autoRec;
    final prevAudio = _onlyAudio;
    final prevNotify = _notify;
    setState(() {
      if (autoRec != null) _autoRec = autoRec;
      if (onlyAudio != null) _onlyAudio = onlyAudio;
      if (notify != null) _notify = notify;
      _saving = true;
    });
    try {
      await widget.controller.api.updateRecorderSettings(
        id: widget.room.id,
        autoRecord: _autoRec,
        onlyAudio: _onlyAudio,
        notifyEnabled: _notify,
      );
      widget.controller.setRoomLiveNotifyCached(widget.room.id, _notify);
      await widget.controller.refreshAll(silent: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _autoRec = prevAuto;
          _onlyAudio = prevAudio;
          _notify = prevNotify;
        });
        showFlushToast(context, e.toString());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDeleteRoom() async {
    if (_saving) return;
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
              '确定删除「${widget.room.ownerName}」？',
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
            rightLabel: '删除',
            rightColor: t.red,
            onRightTap: () => Navigator.of(ctx).pop(true),
            topBorder: true,
            bottomBorder: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await widget.controller.api.deleteRecorder(widget.room.id);
      await widget.controller.refreshAll(silent: true);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showFlushToast(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '${widget.room.ownerName} · 房间设置',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),
            ),
            GestureDetector(
              onTap: _saving ? null : () => Navigator.of(context).pop(false),
              child: Text(
                _saving ? '保存中…' : (_loadingConfig ? '读取中…' : '完成'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: t.navActive,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _SettingSwitchRow(
          title: '开播自动录制',
          value: _autoRec,
          hasBorder: true,
          onTap: () => _applyPatch(autoRec: !_autoRec),
        ),
        _SettingSwitchRow(
          title: '仅录音频',
          value: _onlyAudio,
          hasBorder: true,
          onTap: () => _applyPatch(onlyAudio: !_onlyAudio),
        ),
        _SettingSwitchRow(
          title: '开播提醒',
          value: _notify,
          hasBorder: true,
          onTap: () => _applyPatch(notify: !_notify),
        ),
        InkWell(
          onTap: _saving ? null : _confirmDeleteRoom,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(top: 15, bottom: 4),
              child: Text(
                '删除直播间',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: t.red,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingSwitchRow extends StatelessWidget {
  const _SettingSwitchRow({
    required this.title,
    required this.value,
    required this.hasBorder,
    required this.onTap,
  });

  final String title;
  final bool value;
  final bool hasBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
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
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.ink1,
              ),
            ),
            FlushSwitch(value: value),
          ],
        ),
      ),
    );
  }
}
