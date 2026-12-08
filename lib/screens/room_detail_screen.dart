import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../services/native_bridge.dart';
import '../services/sse_client.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';

/// 1:1 Pure-White Flush Room 2nd-Level Detail Screen (`② 直播间详情`).
/// - Real HLS/FLV/MP4 live & VOD player + Audio-only (`省流听播`) + System PiP (`画中画`).
/// - Flush 2-action bar (`跳过本场 | 停止录制`).
/// - Flush underline tabs (`实时弹幕 | 往期录播`) + SC filter + 1-sentence failure diagnosis.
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
  List<RecordHistoryEntry> _history = const [];
  String? _uploadFailReason;

  bool _loadingStream = false;
  String? _streamError;
  bool _audioOnly = false;
  bool _danmuOverlay = true;
  bool _scOnly = false;
  int _subTab = 0; // 0: 实时弹幕, 1: 往期录播
  RecordHistoryEntry? _activeVod;
  int _speedIdx = 0;
  int? _actionBusySide;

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
    )..repeat(reverse: true);

    final room = _room;
    if (room.runStatus == RoomRunStatus.idle) {
      _subTab = 1;
    } else {
      _connectLiveStream();
    }
    _subscribeDanmaku();
    _loadHistoryAndDiagnosis();
  }

  @override
  void dispose() {
    NativeBridge.instance.setAutoPiP(false);
    _danmaSse?.dispose();
    _videoCtrl?.dispose();
    _eqAnim.dispose();
    super.dispose();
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
      await _mountVideoUrl(url, isLive: true);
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
        setState(() => _streamError = '服务器原片已清理或路径不可达');
        return;
      }
      await _mountVideoUrl(url, isLive: false);
      if (mounted) {
        showFlushToast(context, '正在回放：${item.formattedDateTitle}');
      }
    } catch (_) {
      if (mounted) setState(() => _streamError = '录像流加载失败');
    } finally {
      if (mounted) setState(() => _loadingStream = false);
    }
  }

  Future<void> _mountVideoUrl(String url, {required bool isLive}) async {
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
    await ctrl.initialize();
    await ctrl.play();
    ctrl.addListener(() {
      if (mounted) setState(() {});
    });
    if (!_audioOnly) {
      unawaited(NativeBridge.instance.setAutoPiP(true));
    }
    if (mounted) setState(() {});
  }

  void _stopVod() {
    setState(() => _activeVod = null);
    if (_room.runStatus != RoomRunStatus.idle) {
      _connectLiveStream();
    } else {
      final old = _videoCtrl;
      _videoCtrl = null;
      old?.dispose();
      NativeBridge.instance.setAutoPiP(false);
    }
  }

  void _toggleAudioOnly() {
    setState(() => _audioOnly = !_audioOnly);
    NativeBridge.instance.setAutoPiP(!_audioOnly && _videoCtrl != null);
    showFlushToast(
      context,
      _audioOnly ? '已切至纯音频省流听播（锁屏可持续播放）' : '已恢复直播视频画面',
    );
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
    Uri? appUri;
    if (room.providerId.toLowerCase().contains('bili')) {
      appUri = Uri.parse('bilibili://live/${room.channelId}');
    }
    if (appUri != null && await canLaunchUrl(appUri)) {
      await launchUrl(appUri, mode: LaunchMode.externalApplication);
      return;
    }
    final webUrl = room.channelUrl.isNotEmpty
        ? room.channelUrl
        : 'https://live.bilibili.com/${room.channelId}';
    final webUri = Uri.tryParse(webUrl);
    if (webUri != null) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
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

  void _openRoomSettingsSheet() {
    showFlushBottomSheet<void>(
      context: context,
      builder: (ctx) => _RoomSettingsSheet(
        controller: widget.controller,
        room: _room,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final t = BaoTokens.of(context);
        final room = _room;
        final now = DateTime.now();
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
                        onPressed: _openRoomSettingsSheet,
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
                  child: _buildPlayerViewport(t, room, now),
                ),

                // Pure-White 2-Action Row Below Player (ZERO gray bar, ZERO capsules!)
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
                      ? _buildDanmuList(t, visibleDanmus, isIdle: isIdle)
                      : _buildHistoryList(t),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlayerViewport(BaoTokens t, RecorderItem room, DateTime now) {
    final isRec = room.isRecording;
    final isIdle = room.runStatus == RoomRunStatus.idle;

    // 1. Calm pure-white idle surface when offline and not playing VOD
    if (isIdle && _activeVod == null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            color: t.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.lineStrong),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '当前未开播',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: t.ink1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                room.disableAutoCheck ? '自动监听已关闭' : '每 60 秒自动监听开播中',
                style: TextStyle(fontSize: 12, color: t.ink3),
              ),
            ],
          ),
        ),
      );
    }

    // 2. Audio-only equalizer surface (`省流听播`)
    if (_audioOnly && _activeVod == null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            color: t.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.lineStrong),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 11,
                right: 14,
                child: GestureDetector(
                  onTap: _toggleAudioOnly,
                  child: Text(
                    '恢复画面 ›',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: t.blue,
                    ),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _eqAnim,
                      builder: (context, _) {
                        final v = _eqAnim.value;
                        final heights = [
                          10 + 10 * v,
                          18 - 8 * v,
                          12 + 8 * (1 - v),
                          15 - 6 * v,
                        ];
                        return SizedBox(
                          height: 22,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < heights.length; i++)
                                Container(
                                  width: 3.5,
                                  height: heights[i],
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.blue,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '省流纯音频监听中',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: t.blue,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '已停用画面渲染 · 锁屏可持续后台听播',
                      style: TextStyle(fontSize: 11.5, color: t.ink3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 3. Active Video Viewport (Live Stream or Server VOD)
    final vc = _videoCtrl;
    final initialized = vc != null && vc.value.isInitialized;
    final leadDm = _danmus.isNotEmpty ? _danmus.first : null;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ColoredBox(
          color: t.playerBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (initialized)
                Center(
                  child: AspectRatio(
                    aspectRatio: vc.value.aspectRatio > 0
                        ? vc.value.aspectRatio
                        : 16 / 9,
                    child: VideoPlayer(vc),
                  ),
                ),

              // Subtle HUD gradient Scrim
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x66000000),
                      Color(0x11000000),
                      Color(0x77000000),
                    ],
                  ),
                ),
              ),

              // Center status when stream is loading or no video frames yet
              if (!initialized)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingStream)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        _activeVod != null
                            ? _activeVod!.formattedDateTitle
                            : (room.roomTitle.isNotEmpty
                                ? room.roomTitle
                                : '${room.ownerName} 直播间'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_streamError != null) ...[
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: _activeVod != null
                              ? () => _playVod(_activeVod!)
                              : _connectLiveStream,
                          child: Text(
                            '$_streamError · 点击重试',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Floating Danmaku Hint Overlay
              if (_danmuOverlay && leadDm != null && _activeVod == null)
                Positioned(
                  left: 16,
                  right: 16,
                  top: 44,
                  child: Text(
                    leadDm.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xCCFFFFFF),
                      fontSize: 12,
                      shadows: [
                        Shadow(color: Colors.black54, blurRadius: 4),
                      ],
                    ),
                  ),
                ),

              // Top Player HUD Bar
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_activeVod != null)
                      _OsdTag(
                        label: '回放 · ${_activeVod!.formattedDateTitle}',
                      )
                    else
                      _OsdTag(
                        leadingDot: isRec
                            ? const Color(0xFFFF5A5F)
                            : const Color(0xFFF59E0B),
                        label: isRec ? room.elapsedText(now) : '直播中 · 未录',
                      ),
                    if (_activeVod != null)
                      _OsdTag(
                        label: room.runStatus != RoomRunStatus.idle
                            ? '返回直播'
                            : '关闭回放',
                        onTap: _stopVod,
                      )
                    else
                      _OsdTag(
                        label: '省流听播',
                        onTap: _toggleAudioOnly,
                      ),
                  ],
                ),
              ),

              // Bottom Player HUD Bar
              Positioned(
                bottom: 10,
                left: 12,
                right: 12,
                child: _activeVod != null
                    ? _buildVodSeekBar(vc)
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${room.platformLabel} · 实时代理流',
                            style: const TextStyle(
                              color: Color(0xB8FFFFFF),
                              fontSize: 11,
                            ),
                          ),
                          Row(
                            children: [
                              _OsdTag(
                                label: '弹幕',
                                activeColor: _danmuOverlay ? t.blue : null,
                                onTap: () => setState(
                                  () => _danmuOverlay = !_danmuOverlay,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _OsdTag(
                                label: '小窗',
                                onTap: () async {
                                  final ok =
                                      await NativeBridge.instance.enterPiP();
                                  if (!ok && mounted) {
                                    showFlushToast(
                                      context,
                                      '请在安卓设备上播放时开启系统小窗',
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVodSeekBar(VideoPlayerController? vc) {
    final pos = vc?.value.position ?? Duration.zero;
    final dur = vc?.value.duration ?? Duration.zero;
    final ratio = dur.inMilliseconds > 0
        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Row(
      children: [
        Text(
          formatHms(pos.inSeconds),
          style: numStyle(
            const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTapDown: (details) {
              if (vc == null || dur.inMilliseconds <= 0) return;
              final box = context.findRenderObject() as RenderBox?;
              final width = (box?.size.width ?? 240) - 140;
              if (width <= 0) return;
              final f = (details.localPosition.dx / width).clamp(0.0, 1.0);
              vc.seekTo(
                Duration(milliseconds: (dur.inMilliseconds * f).round()),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: LinearProgressIndicator(
                  value: ratio,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF60A5FA),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _OsdTag(
          label: '${_speeds[_speedIdx].toStringAsFixed(1)}x',
          onTap: _cycleVodSpeed,
        ),
      ],
    );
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
        onLeftTap: () => _stopOrSkipRecord(isSkip: true),
        rightLeading: const BareDuotoneIcon(BareIconKind.stop, size: 16),
        rightLabel: '停止录制',
        rightColor: t.red,
        onRightTap: () => _stopOrSkipRecord(isSkip: false),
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
        onRightTap: _openRoomSettingsSheet,
        busySide: _actionBusySide,
      );
    }
    return FlushTwoActionRow(
      leftLeading: StatusDot(color: t.emerald),
      leftLabel: _room.disableAutoCheck ? '自动监听已停' : '监听正常',
      onLeftTap: () => showFlushToast(
        context,
        _room.disableAutoCheck ? '可在右侧房间设置开启自动录制' : '服务器正在自动监听开播状态',
      ),
      rightLabel: '房间设置',
      rightColor: t.ink1,
      rightBold: false,
      onRightTap: _openRoomSettingsSheet,
    );
  }

  Widget _buildDanmuList(
    BaoTokens t,
    List<DanmuMessage> items, {
    required bool isIdle,
  }) {
    if (items.isEmpty) {
      return Center(
        child: Text(
          isIdle ? '当前未开播，暂无实时弹幕' : '等待实时弹幕流入…',
          style: TextStyle(fontSize: 12.5, color: t.ink3),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 11),
      itemBuilder: (context, index) {
        final d = items[index];
        return RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: 13,
              height: 1.48,
              color: d.isHighlight ? t.orange : t.ink1,
              fontWeight: d.isHighlight ? FontWeight.w600 : FontWeight.w400,
            ),
            children: [
              TextSpan(
                text: '${d.user}：',
                style: TextStyle(
                  color: d.isHighlight ? t.orange : t.blue,
                  fontWeight: FontWeight.w500,
                ),
              ),
              TextSpan(text: d.text),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHistoryList(BaoTokens t) {
    if (_history.isEmpty) {
      return Center(
        child: Text(
          '暂无往期录播记录',
          style: TextStyle(fontSize: 12.5, color: t.ink3),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      itemCount: _history.length,
      itemBuilder: (context, index) {
        final h = _history[index];
        final showDiag = index == 0 &&
            _uploadFailReason != null &&
            _uploadFailReason!.isNotEmpty;

        return InkWell(
          onTap: () => _playVod(h),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 15),
            decoration: BoxDecoration(
              border: Border(
                bottom: index < _history.length - 1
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
                      Text(
                        h.formattedDateTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: t.ink1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        h.metaLine,
                        style: numStyle(
                          TextStyle(fontSize: 11.5, color: t.ink3),
                        ),
                      ),
                    ],
                  ),
                ),
                if (showDiag) ...[
                  GestureDetector(
                    onTap: () =>
                        showFlushToast(context, '原因：$_uploadFailReason'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '诊断',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: t.amber,
                        ),
                      ),
                    ),
                  ),
                ],
                Text(
                  '回放 ›',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.blue,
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

class _OsdTag extends StatelessWidget {
  const _OsdTag({
    required this.label,
    this.leadingDot,
    this.activeColor,
    this.onTap,
  });

  final String label;
  final Color? leadingDot;
  final Color? activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      height: 25,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: activeColor ?? const Color(0x2BFFFFFF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingDot != null) ...[
            StatusDot(color: leadingDot!, size: 6),
            const SizedBox(width: 5),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 165),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: numStyle(
                const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}

class _RoomSettingsSheet extends StatefulWidget {
  const _RoomSettingsSheet({
    required this.controller,
    required this.room,
  });

  final BaoLiveController controller;
  final RecorderItem room;

  @override
  State<_RoomSettingsSheet> createState() => _RoomSettingsSheetState();
}

class _RoomSettingsSheetState extends State<_RoomSettingsSheet> {
  late bool _autoRec;
  late bool _onlyAudio;
  late bool _notify;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _autoRec = !widget.room.disableAutoCheck;
    _onlyAudio = widget.room.onlyAudio;
    _notify = widget.room.liveStartNotification;
  }

  Future<void> _applyPatch({
    bool? autoRec,
    bool? onlyAudio,
    bool? notify,
  }) async {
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
      await widget.controller.refreshAll(silent: true);
    } catch (e) {
      if (mounted) showFlushToast(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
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
              onTap: _saving ? null : () => Navigator.of(context).pop(),
              child: Text(
                _saving ? '保存中…' : '完成',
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
          title: '仅录制音频 (省空间)',
          value: _onlyAudio,
          hasBorder: true,
          onTap: () => _applyPatch(onlyAudio: !_onlyAudio),
        ),
        _SettingSwitchRow(
          title: '本房间开播与异常提醒',
          value: _notify,
          hasBorder: false,
          onTap: () => _applyPatch(notify: !_notify),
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
