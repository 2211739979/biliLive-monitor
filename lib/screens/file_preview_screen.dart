import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/server_files.dart';
import '../services/api_client.dart';
import '../theme/flush_theme.dart';

/// Uses the same native video_player engine as room history playback.
class FilePreviewScreen extends StatefulWidget {
  const FilePreviewScreen({super.key, required this.api, required this.file});
  final BaoLiveApiClient api;
  final ServerFile file;

  @override
  State<FilePreviewScreen> createState() => _FilePreviewScreenState();
}

class _FilePreviewScreenState extends State<FilePreviewScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _video;
  String? _text;
  String? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    final revision = widget.api.configurationRevision;
    final authorization = widget.api.passkey;
    final old = _video;
    _video = null;
    await old?.dispose();
    VideoPlayerController? pending;
    try {
      if (widget.file.fileKind == 'video') {
        final uri = await widget.api.resolveFileVideo(widget.file.path);
        if (!mounted || generation != _generation) return;
        if (revision != widget.api.configurationRevision) {
          throw const ApiEndpointException('服务器已切换');
        }
        pending = VideoPlayerController.networkUrl(
          uri,
          httpHeaders: {'Authorization': authorization},
        );
        await pending.initialize();
        if (!mounted || generation != _generation) {
          await pending.dispose();
          return;
        }
        _video = pending;
        _video!.addListener(_videoChanged);
        await _video!.play();
      } else {
        final text = await widget.api.previewFileText(widget.file.path);
        if (!mounted || generation != _generation) return;
        _text = text;
      }
    } catch (_) {
      if (pending != _video) await pending?.dispose();
      if (mounted && generation == _generation) _error = '打开失败，请重试或下载';
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _videoChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _video?.pause();
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _video?.removeListener(_videoChanged);
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final video = _video;
    final value = video?.value;
    final error = _error ?? (value?.hasError == true ? '此格式无法播放，请下载后打开' : null);
    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        title: Text(
          widget.file.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : error != null
          ? Center(
              child: TextButton(onPressed: _load, child: Text(error)),
            )
          : video != null && value!.isInitialized
          ? SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: value.aspectRatio > 0
                            ? value.aspectRatio
                            : 16 / 9,
                        child: ColoredBox(
                          color: Colors.black,
                          child: VideoPlayer(video),
                        ),
                      ),
                    ),
                  ),
                  VideoProgressIndicator(
                    video,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    colors: VideoProgressColors(
                      playedColor: t.blue,
                      bufferedColor: t.lineStrong,
                      backgroundColor: t.line,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: value.isPlaying ? '暂停' : '播放',
                        onPressed: () =>
                            value.isPlaying ? video.pause() : video.play(),
                        icon: Icon(
                          value.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      Text(
                        '${_duration(value.position)} / ${_duration(value.duration)}',
                        style: TextStyle(fontSize: 12, color: t.ink2),
                      ),
                      TextButton(
                        onPressed: () => video.setPlaybackSpeed(
                          value.playbackSpeed == 1
                              ? 1.5
                              : value.playbackSpeed == 1.5
                              ? 2
                              : 1,
                        ),
                        child: Text('${value.playbackSpeed}×'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SelectableText(
                _text ?? '',
                style: TextStyle(color: t.ink1, fontSize: 12, height: 1.6),
              ),
            ),
    );
  }

  String _duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
