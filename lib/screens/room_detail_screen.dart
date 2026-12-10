import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../services/native_bridge.dart';
import '../services/sse_client.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';
import '../widgets/room_feeds.dart';
import '../widgets/room_fullscreen_player.dart';
import '../widgets/room_player_views.dart';
import 'room_settings_sheet.dart';

/// 1:1 Pure-White Flush Room 2nd-Level Detail Screen (`② 直播间详情`).
/// Coordinates live/VOD video lifecycle, SSE danmaku stream, PiP/fullscreen
/// modes, and recording actions, delegating player/feed/settings UI to focused
/// widgets (`room_player_views.dart`, `room_feeds.dart`, `room_settings_sheet.dart`).
class RoomDetailScreen extends StatefulWidget {
  const RoomDetailScreen({
    super.key,
    required this.controller,
    required this.initialRoom,
  });

  final BaoLiveController controller;
  final RecorderItem initialRoom;

  @override
  State<RoomDetailScreen> createState() => _RoomDetailScreenState();
}

class _RoomDetailScreenState extends State<RoomDetailScreen>
    with SingleTickerProviderStateMixin {
  static const _speeds = [1.0, 1.5, 2.0];

  VideoPlayerController? _videoCtrl;
  BaoSseSubscription? _danmaSse;
  late final AnimationController _eqAnim;

  final List<DanmuMessage> _danmus = <DanmuMessage>[];
  final StreamController<DanmuMessage> _danmuStreamCtrl =
      StreamController<DanmuMessage>.broadcast();
  List<RecordHistoryEntry> _history = const [];
  String? _uploadFailReason;

  bool _loadingStream = false;
  String? _streamError;
  bool _audioOnly = false;
  bool _danmuOverlay = true;
  bool _scOnly = false;
  bool _isFullscreen = false;
  bool _showHud = true;
  Timer? _hudTimer;
  Size? _lastPipSize;
  int _subTab = 0; // 0: 实时弹幕, 1: 往期录播
  RecordHistoryEntry? _activeVod;
  int _speedIdx = 0;
  int? _actionBusySide;
  bool _wasIdle = false;

  RecorderItem get _room {
    return widget.controller.recorders.firstWhere(
      (r) => r.id == widget.initialRoom.id,
      orElse: () => widget.initialRoom,
    );
  }

  @override
  void initState() {
    super.initState();
    _eqAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    final room = _room;
    _wasIdle = room.runStatus == RoomRunStatus.idle;
    if (_wasIdle) {
      _subTab = 1;
    } else {
      _connectLiveStream();
    }
    widget.controller.addListener(_onControllerUpdated);
    NativeBridge.instance.pipMode.addListener(_onPipChanged);
    _subscribeDanmaku();
    _loadHistoryAndDiagnosis();
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
    widget.controller.removeListener(_onControllerUpdated);
    NativeBridge.instance.pipMode.removeListener(_onPipChanged);
    NativeBridge.instance.setAutoPiP(false);
    NativeBridge.instance.setKeepScreenOn(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    _danmaSse?.dispose();
    _danmuStreamCtrl.close();
    _videoCtrl?.dispose();
    _eqAnim.dispose();
    super.dispose();
  }

  void _syncKeepScreenOn() {
    final vc = _videoCtrl;
    final watchingVideo =
        !_audioOnly &&
        vc != null &&
        vc.value.isInitialized &&
        vc.value.isPlaying &&
        _streamError == null;
    unawaited(NativeBridge.instance.setKeepScreenOn(watchingVideo));
  }

  void _onControllerUpdated() {
    if (!mounted) return;
    final isIdleNow = _room.runStatus == RoomRunStatus.idle;
    // If the streamer goes live while the user is waiting inside the room,
    // automatically pull the live stream instead of staying stuck on idle.
    if (_wasIdle &&
        !isIdleNow &&
        _activeVod == null &&
        _videoCtrl == null &&
        !_loadingStream) {
      _wasIdle = false;
      setState(() => _subTab = 0);
      unawaited(_connectLiveStream());
      return;
    }
    _wasIdle = isIdleNow;
  }

  void _onPipChanged() {
    if (!mounted) return;
    if (!NativeBridge.instance.pipMode.value && _isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    setState(() {});
  }

  void _armHudAutoHide() {
    _hudTimer?.cancel();
    final vc = _videoCtrl;
    final playing =
        vc != null &&
        vc.value.isInitialized &&
        vc.value.isPlaying &&
        _streamError == null &&
        !_loadingStream;
    if (!playing) return;
    _hudTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && _showHud) setState(() => _showHud = false);
    });
  }

  void _toggleHud() {
    setState(() => _showHud = !_showHud);
    if (_showHud) {
      _armHudAutoHide();
    } else {
      _hudTimer?.cancel();
    }
  }

  void _keepHudVisible() {
    if (!_showHud) setState(() => _showHud = true);
    _armHudAutoHide();
  }

  Future<void> _togglePlayPause() async {
    final vc = _videoCtrl;
    if (vc == null || !vc.value.isInitialized) return;
    if (vc.value.isPlaying) {
      await vc.pause();
      _hudTimer?.cancel();
      _syncKeepScreenOn();
      if (mounted) setState(() => _showHud = true);
    } else {
      await vc.play();
      _syncKeepScreenOn();
      if (mounted) _keepHudVisible();
    }
  }

  Future<void> _enterFullscreen() async {
    final vc = _videoCtrl;
    final isPortraitVideo =
        vc != null &&
        vc.value.isInitialized &&
        vc.value.aspectRatio > 0 &&
        vc.value.aspectRatio < 0.95;
    setState(() {
      _isFullscreen = true;
      _showHud = true;
    });
    _armHudAutoHide();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(
      isPortraitVideo
          ? const [DeviceOrientation.portraitUp]
          : const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
    );
  }

  Future<void> _exitFullscreen() async {
    if (!_isFullscreen) return;
    setState(() {
      _isFullscreen = false;
      _showHud = true;
    });
    _armHudAutoHide();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
  }

  Future<void> _enterPip() async {
    final sz = _videoCtrl?.value.size;
    final ok = await NativeBridge.instance.enterPiP(videoSize: sz);
    if (!ok && mounted) {
      showFlushToast(context, '仅安卓支持小窗');
    }
  }

  void _subscribeDanmaku() {
    _danmaSse?.dispose();
    _danmaSse = BaoSseSubscription(
      uriBuilder: () => widget.controller.api.buildDanmaSseUri(_room.id),
      onData: (payload) {
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map<String, dynamic>) {
            final dm = DanmuMessage.fromSseJson(decoded);
            if (dm.text.isNotEmpty && mounted) {
              if (!dm.isGift) {
                _danmuStreamCtrl.add(dm);
              }
              setState(() {
                _danmus.insert(0, dm);
                if (_danmus.length > 150) _danmus.removeLast();
              });
            }
          }
        } catch (_) {}
      },
    )..start();
  }

  Future<void> _loadHistoryAndDiagnosis() async {
    final room = _room;
    try {
      final results = await Future.wait<Object?>([
        widget.controller.api
            .getRecordHistory(
              channelId: room.channelId,
              providerId: room.providerId,
            )
            .then<Object?>((v) => v)
            .catchError((_) => const <RecordHistoryEntry>[]),
        widget.controller.api
            .whyUploadFailed(room.channelId)
            .then<Object?>((v) => v)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      setState(() {
        if (results[0] is List<RecordHistoryEntry>) {
          _history = results[0] as List<RecordHistoryEntry>;
        }
        _uploadFailReason = results[1] as String?;
      });
    } catch (_) {}
  }

  Future<void> _connectLiveStream() async {
    setState(() {
      _loadingStream = true;
      _streamError = null;
      _activeVod = null;
    });
    try {
      final url = await widget.controller.api.getLiveStreamUrl(_room.id);
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        setState(() => _streamError = '当前暂无可用代理流');
        return;
      }
      await _mountVideoUrl(url);
    } catch (e) {
      if (mounted) setState(() => _streamError = '拉流未就绪');
    } finally {
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  Future<void> _playVod(RecordHistoryEntry item) async {
    setState(() {
      _loadingStream = true;
      _streamError = null;
      _activeVod = item;
      _audioOnly = false;
      _speedIdx = 0;
    });
    try {
      final url = await widget.controller.api.resolveVodPlayUrl(item);
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        setState(() => _streamError = '原片已不存在');
        return;
      }
      await _mountVideoUrl(url);
      if (mounted) {
        showFlushToast(context, '正在回放：${item.formattedDateTitle}');
      }
    } catch (_) {
      if (mounted) setState(() => _streamError = '录像流加载失败');
    } finally {
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  Future<void> _mountVideoUrl(String url) async {
    final old = _videoCtrl;
    _videoCtrl = null;
    await old?.dispose();

    final uri = Uri.parse(url);
    final ctrl = VideoPlayerController.networkUrl(
      uri,
      httpHeaders: {'Authorization': widget.controller.savedPasskey},
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
    );
    _videoCtrl = ctrl;
    _lastPipSize = null;
    await ctrl.initialize();
    await ctrl.play();
    void syncPipSize() {
      final sz = ctrl.value.size;
      if (sz.width > 0 && sz.height > 0 && sz != _lastPipSize) {
        _lastPipSize = sz;
        if (!_audioOnly) {
          unawaited(NativeBridge.instance.setAutoPiP(true, videoSize: sz));
        }
      }
    }

    syncPipSize();
    if (!_audioOnly && _lastPipSize == null) {
      unawaited(NativeBridge.instance.setAutoPiP(true));
    }
    ctrl.addListener(() {
      syncPipSize();
      if (!mounted) return;
      if (ctrl.value.hasError && _streamError == null) {
        _hudTimer?.cancel();
        setState(() {
          _streamError = '播放中断';
          _showHud = true;
        });
        _syncKeepScreenOn();
        return;
      }
      _syncKeepScreenOn();
      setState(() {});
    });
    if (mounted) {
      _syncKeepScreenOn();
      setState(() => _showHud = true);
      _armHudAutoHide();
    }
  }

  void _stopVod() {
    if (_isFullscreen) unawaited(_exitFullscreen());
    setState(() => _activeVod = null);
    if (_room.runStatus != RoomRunStatus.idle) {
      _connectLiveStream();
    } else {
      final old = _videoCtrl;
      _videoCtrl = null;
      _lastPipSize = null;
      old?.dispose();
      NativeBridge.instance.setAutoPiP(false);
      NativeBridge.instance.setKeepScreenOn(false);
    }
  }

  void _toggleAudioOnly() {
    final next = !_audioOnly;
    if (next && _isFullscreen) unawaited(_exitFullscreen());
    if (next) {
      _eqAnim.repeat(reverse: true);
    } else {
      _eqAnim.stop();
    }
    setState(() => _audioOnly = next);
    _syncKeepScreenOn();
    NativeBridge.instance.setAutoPiP(
      !_audioOnly && _videoCtrl != null,
      videoSize: _videoCtrl?.value.size,
    );
    showFlushToast(context, _audioOnly ? '已切换为纯音频' : '已恢复直播视频画面');
  }

  void _toggleDanmuOverlay() {
    setState(() => _danmuOverlay = !_danmuOverlay);
    _keepHudVisible();
  }

  Future<void> _cycleVodSpeed() async {
    _speedIdx = (_speedIdx + 1) % _speeds.length;
    final spd = _speeds[_speedIdx];
    await _videoCtrl?.setPlaybackSpeed(spd);
    if (mounted) {
      setState(() {});
      showFlushToast(context, '倍速 ${spd.toStringAsFixed(1)}x');
    }
  }

  Future<void> _openOfficialRoom() async {
    final room = _room;
    if (room.providerId.toLowerCase().contains('bili')) {
      final appUri = Uri.parse('bilibili://live/${room.channelId}');
      try {
        final opened = await launchUrl(
          appUri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return;
      } catch (_) {}
    }
    final webUrl = room.channelUrl.isNotEmpty
        ? room.channelUrl
        : 'https://live.bilibili.com/${room.channelId}';
    final webUri = Uri.tryParse(webUrl);
    if (webUri != null) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmStopOrSkip({required bool isSkip}) async {
    final t = BaoTokens.of(context);
    final label = isSkip ? '跳过本场' : '停止录制';
    final confirmed = await showFlushBottomSheet<bool>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              '确定$label「${_room.ownerName}」？',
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
            rightLabel: label,
            rightColor: t.red,
            onRightTap: () => Navigator.of(ctx).pop(true),
            topBorder: true,
            bottomBorder: false,
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _stopOrSkipRecord(isSkip: isSkip);
    }
  }

  Future<void> _stopOrSkipRecord({required bool isSkip}) async {
    setState(() => _actionBusySide = isSkip ? 0 : 1);
    try {
      await widget.controller.api.stopRecord(_room.id);
      await widget.controller.refreshAll(silent: true);
      if (mounted) {
        showFlushToast(context, isSkip ? '已跳过本场录制' : '已停止录制');
      }
    } catch (e) {
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _actionBusySide = null);
    }
  }

  Future<void> _resumeRecord() async {
    setState(() => _actionBusySide = 0);
    try {
      await widget.controller.api.startRecord(_room.id);
      await widget.controller.refreshAll(silent: true);
      if (mounted) {
        showFlushToast(context, '已恢复录制');
        _connectLiveStream();
      }
    } catch (e) {
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _actionBusySide = null);
    }
  }

  Future<void> _openSettings() async {
    final deleted = await openRoomSettingsSheet(
      context: context,
      controller: widget.controller,
      room: _room,
    );
    if (deleted == true && mounted) {
      showFlushToast(context, '已删除「${_room.ownerName}」');
      Navigator.of(context).pop();
    }
  }

  void _retryCurrentStream() {
    if (_activeVod != null) {
      _playVod(_activeVod!);
    } else {
      _connectLiveStream();
    }
  }

  Widget _buildFlushActions(
    BaoTokens t, {
    required bool isRec,
    required bool isSkip,
  }) {
    if (isRec) {
      return FlushTwoActionRow(
        leftLeading: const BareDuotoneIcon(BareIconKind.skip, size: 16),
        leftLabel: '跳过本场',
        onLeftTap: () => _confirmStopOrSkip(isSkip: true),
        rightLeading: const BareDuotoneIcon(BareIconKind.stop, size: 16),
        rightLabel: '停止录制',
        rightColor: t.red,
        onRightTap: () => _confirmStopOrSkip(isSkip: false),
        busySide: _actionBusySide,
      );
    }
    if (isSkip) {
      return FlushTwoActionRow(
        leftLeading: StatusDot(color: t.red),
        leftLabel: '恢复录制',
        leftColor: t.red,
        leftBold: true,
        onLeftTap: _resumeRecord,
        rightLabel: '房间设置',
        rightColor: t.ink1,
        rightBold: false,
        onRightTap: _openSettings,
        busySide: _actionBusySide,
      );
    }
    return FlushTwoActionRow(
      leftLeading: StatusDot(
        color: _room.disableAutoCheck ? t.ink3 : t.emerald,
      ),
      leftLabel: _room.disableAutoCheck ? '自动监听已停' : '监听正常',
      onLeftTap: () =>
          showFlushToast(context, _room.disableAutoCheck ? '已暂停监听' : '监听中'),
      rightLabel: '房间设置',
      rightColor: t.ink1,
      rightBold: false,
      onRightTap: _openSettings,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        NativeBridge.instance.pipMode,
      ]),
      builder: (context, _) {
        final t = BaoTokens.of(context);
        final room = _room;
        final now = DateTime.now();
        final speedLabel = '${_speeds[_speedIdx].toStringAsFixed(1)}x';

        if (NativeBridge.instance.pipMode.value) {
          return RoomPipView(videoCtrl: _videoCtrl);
        }

        if (_isFullscreen) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _exitFullscreen();
            },
            child: RoomFullscreenView(
              room: room,
              now: now,
              videoCtrl: _videoCtrl,
              activeVod: _activeVod,
              loadingStream: _loadingStream,
              streamError: _streamError,
              danmuOverlay: _danmuOverlay,
              showHud: _showHud,
              danmuStream: _danmuStreamCtrl.stream,
              speedLabel: speedLabel,
              onToggleHud: _toggleHud,
              onKeepHudVisible: _keepHudVisible,
              onTogglePlayPause: _togglePlayPause,
              onRetryStream: _retryCurrentStream,
              onRefreshLive: () {
                _connectLiveStream();
                _keepHudVisible();
              },
              onToggleAudioOnly: _toggleAudioOnly,
              onStopVod: _stopVod,
              onToggleDanmuOverlay: _toggleDanmuOverlay,
              onCycleVodSpeed: _cycleVodSpeed,
              onEnterPip: _enterPip,
              onExitFullscreen: _exitFullscreen,
            ),
          );
        }

        final isRec = room.isRecording;
        final isSkip = room.runStatus == RoomRunStatus.skipped;
        final isIdle = room.runStatus == RoomRunStatus.idle;
        final visibleDanmus = _scOnly
            ? _danmus.where((d) => d.isHighlight).toList()
            : _danmus;

        return Scaffold(
          backgroundColor: t.canvas,
          body: SafeArea(
            child: Column(
              children: [
                // Top Flush Navigation Row
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.chevron_left_rounded,
                          size: 24,
                          color: t.ink1,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: Text(
                          room.ownerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: t.ink1,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _openOfficialRoom,
                        tooltip: '打开原直播间',
                        icon: Icon(
                          Icons.north_east_rounded,
                          size: 18,
                          color: t.ink1,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        onPressed: _openSettings,
                        tooltip: '房间设置',
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          size: 20,
                          color: t.ink1,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),

                // 16:9 Viewport
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: RoomPlayerViewport(
                    room: room,
                    now: now,
                    videoCtrl: _videoCtrl,
                    eqAnim: _eqAnim,
                    activeVod: _activeVod,
                    loadingStream: _loadingStream,
                    streamError: _streamError,
                    audioOnly: _audioOnly,
                    danmuOverlay: _danmuOverlay,
                    showHud: _showHud,
                    danmuStream: _danmuStreamCtrl.stream,
                    speedLabel: speedLabel,
                    onToggleHud: _toggleHud,
                    onKeepHudVisible: _keepHudVisible,
                    onTogglePlayPause: _togglePlayPause,
                    onRetryStream: _retryCurrentStream,
                    onToggleAudioOnly: _toggleAudioOnly,
                    onStopVod: _stopVod,
                    onToggleDanmuOverlay: _toggleDanmuOverlay,
                    onCycleVodSpeed: _cycleVodSpeed,
                    onEnterPip: _enterPip,
                    onEnterFullscreen: _enterFullscreen,
                  ),
                ),

                // Pure-White 2-Action Row Below Player
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildFlushActions(t, isRec: isRec, isSkip: isSkip),
                ),

                // Flush Underline Tabs (`实时弹幕 | 往期录播`)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: FlushUnderlineTabs(
                    labels: const ['实时弹幕', '往期录播'],
                    selectedIndex: _subTab,
                    gap: 20,
                    onSelected: (idx) => setState(() => _subTab = idx),
                    trailing: _subTab == 0
                        ? GestureDetector(
                            onTap: () => setState(() => _scOnly = !_scOnly),
                            child: Text(
                              _scOnly ? '● 醒目留言' : '只看醒目留言',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: _scOnly
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: _scOnly ? t.orange : t.ink3,
                              ),
                            ),
                          )
                        : Text(
                            '直连回放',
                            style: TextStyle(fontSize: 11.5, color: t.ink3),
                          ),
                  ),
                ),

                // Feed Content
                Expanded(
                  child: _subTab == 0
                      ? RoomDanmuList(items: visibleDanmus, isIdle: isIdle)
                      : RoomHistoryList(
                          history: _history,
                          uploadFailReason: _uploadFailReason,
                          onPlayVod: _playVod,
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
