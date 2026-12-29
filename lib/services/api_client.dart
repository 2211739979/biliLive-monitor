import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/baolive_models.dart';
import '../models/server_files.dart';

class ApiAuthException implements Exception {
  const ApiAuthException([this.message = '访问密码不对或已失效']);
  final String message;
  @override
  String toString() => message;
}

class ApiEndpointException implements Exception {
  const ApiEndpointException(this.message);
  final String message;
  @override
  String toString() => message;
}

class VersionCheckResult {
  const VersionCheckResult({
    required this.version,
    required this.latencyMs,
    required this.normalizedHost,
  });

  final String version;
  final int latencyMs;
  final String normalizedHost;
}

/// Pure Dart REST client speaking 100% native `renmu123/biliLive-tools` `:18010` protocol.
class BaoLiveApiClient {
  BaoLiveApiClient({this.onUnauthorized});

  final void Function()? onUnauthorized;

  String _baseUrl = '';
  String _passkey = '';
  int _configurationRevision = 0;
  int get configurationRevision => _configurationRevision;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);

  String get baseUrl => _baseUrl;
  String get passkey => _passkey;
  bool get isConfigured => _baseUrl.isNotEmpty && _passkey.isNotEmpty;

  void configure({required String baseUrl, required String passkey}) {
    _configurationRevision++;
    _baseUrl = normalizeHost(baseUrl);
    _passkey = passkey.trim();
  }

  static String normalizeHost(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'http://$s';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    // Bare IPv4 without a port: biliLive-tools listens on 18010 by default.
    final m = RegExp(r'^http://(\d{1,3}(?:\.\d{1,3}){3})(/.*)?$').firstMatch(s);
    if (m != null) {
      s = 'http://${m.group(1)}:18010${m.group(2) ?? ''}';
    }
    return s;
  }

  /// Grey hint shown after what the user typed (":18010" for a bare IPv4).
  static String portHintFor(String raw) {
    final t = raw.trim();
    if (t.startsWith('https://')) return '';
    final s = t.replaceFirst('http://', '');
    return RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(s) ? ':18010' : '';
  }

  /// Exact replica of `Login/index.vue` `commonApi.versionTest(api, key)`.
  Future<VersionCheckResult> testConnection({
    required String hostInput,
    required String keyInput,
  }) async {
    final normalized = normalizeHost(hostInput);
    final key = keyInput.trim();
    if (normalized.isEmpty || key.isEmpty) {
      throw const ApiEndpointException('请填写地址和访问密码');
    }

    final uri = Uri.tryParse('$normalized/common/version');
    if (uri == null || !uri.hasAuthority) {
      throw const ApiEndpointException('服务器地址格式有误');
    }

    final sw = Stopwatch()..start();
    try {
      final req = await _http.getUrl(uri);
      req.headers.set('Authorization', key);
      req.headers.set('Accept', 'application/json, text/plain, */*');
      final res = await req.close().timeout(const Duration(seconds: 8));
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      sw.stop();

      if (res.statusCode == 401 || res.statusCode == 403) {
        throw const ApiAuthException('访问密码不对');
      }
      if (body.contains('id="app"') || body.contains('<!DOCTYPE html')) {
        throw const ApiEndpointException('请填写 18010 接口地址，勿填 3000 网页端口');
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiEndpointException('服务器返回异常 (${res.statusCode})');
      }

      var ver = body.trim();
      if (ver.startsWith('"') && ver.endsWith('"') && ver.length >= 2) {
        ver = ver.substring(1, ver.length - 1);
      }
      return VersionCheckResult(
        version: ver.isEmpty ? 'unknown' : ver,
        latencyMs: sw.elapsedMilliseconds.clamp(1, 9999),
        normalizedHost: normalized,
      );
    } on ApiAuthException {
      rethrow;
    } on ApiEndpointException {
      rethrow;
    } on TimeoutException {
      throw const ApiEndpointException('连接超时');
    } catch (_) {
      throw const ApiEndpointException('无法连接服务器');
    }
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? jsonBody,
    bool suppressAuthRedirect = false,
  }) async {
    if (_baseUrl.isEmpty) {
      throw const ApiEndpointException('未配置服务器地址');
    }
    var uri = Uri.parse('$_baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }

    final req = await _http.openUrl(method, uri);
    if (_passkey.isNotEmpty) {
      req.headers.set('Authorization', _passkey);
    }
    req.headers.set('Accept', 'application/json, text/plain, */*');

    if (jsonBody != null) {
      final encoded = utf8.encode(jsonEncode(jsonBody));
      req.headers.contentType = ContentType.json;
      req.contentLength = encoded.length;
      req.add(encoded);
    }

    final res = await req.close().timeout(const Duration(seconds: 12));
    final text = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 401 || res.statusCode == 403) {
      if (!suppressAuthRedirect) onUnauthorized?.call();
      throw const ApiAuthException();
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiEndpointException(
        text.isNotEmpty && text.length < 120
            ? text
            : '请求失败 (${res.statusCode})',
      );
    }
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return text.trim();
    }
  }

  // ---------------------------------------------------------------------------
  // Common & Health Endpoints
  // ---------------------------------------------------------------------------

  Future<(String, int)> pingVersion() async {
    final sw = Stopwatch()..start();
    final data = await _request('GET', '/common/version');
    sw.stop();
    return (data?.toString() ?? '', sw.elapsedMilliseconds.clamp(1, 9999));
  }

  Future<DiskSpaceInfo?> getDiskSpace() async {
    final data = await _request('GET', '/common/diskSpace');
    if (data is Map<String, dynamic>) {
      return DiskSpaceInfo.fromJson(data);
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> testWebhook() async {
    final data = await _request('POST', '/common/testWebhook');
    if (data is List) {
      return data.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }

  Future<void> handleWebhook(List<String> ids) async {
    await _request(
      'POST',
      '/common/handleWebhook',
      jsonBody: {
        'data': ids.map((id) => {'id': id}).toList(),
      },
    );
  }

  Future<String?> whyUploadFailed(String roomId) async {
    final data = await _request(
      'GET',
      '/common/whyUploadFailed',
      query: {'roomId': roomId},
    );
    if (data == null) return null;
    if (data is Map) {
      return (data['reason'] ?? data['message'] ?? data.toString()).toString();
    }
    final s = data.toString().trim();
    return s.isEmpty ? null : s;
  }

  // ---------------------------------------------------------------------------
  // Recorder Endpoints (`/recorder/*` wraps response in `{ payload: ... }`)
  // ---------------------------------------------------------------------------

  dynamic _unwrapPayload(dynamic raw) {
    if (raw is Map<String, dynamic> && raw.containsKey('payload')) {
      return raw['payload'];
    }
    return raw;
  }

  Future<List<RecorderItem>> getRecorders({bool fetchLiveInfo = false}) async {
    const pageSize = 100;
    final items = <RecorderItem>[];
    final seenIds = <String>{};
    for (var page = 1; ; page++) {
      final raw = await _request(
        'GET',
        '/recorder/list',
        query: {'page': '$page', 'pageSize': '$pageSize'},
      );
      final payload = _unwrapPayload(raw);
      final rows = payload is Map ? payload['data'] : payload;
      if (rows is! List) {
        throw const ApiEndpointException('房间列表格式异常');
      }
      final pagination = payload is Map ? payload['pagination'] : null;
      final total = pagination is Map
          ? int.tryParse('${pagination['total']}')
          : null;
      final previousCount = items.length;
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        final room = RecorderItem.fromJson(row);
        if (seenIds.add(room.id)) items.add(room);
      }
      // Older servers may omit pagination or ignore the page parameter.
      if (total != null && items.length >= total) break;
      if (items.length == previousCount) {
        if (total != null) {
          throw const ApiEndpointException('房间列表未加载完整');
        }
        break;
      }
      if (total == null && rows.length < pageSize) break;
    }

    // `/recorder/manager/live-info` is NOT cached on biliLive-tools: each call
    // hits upstream Douyin/Bilibili APIs for every room. Only invoke it on
    // initial load or explicit manual refresh, never in the 12s background loop.
    if (fetchLiveInfo && items.isNotEmpty) {
      try {
        final liveRaw = await _request(
          'POST',
          '/recorder/manager/live-info',
          jsonBody: {
            'ids': items.map((e) => e.id).toList(),
            'forceRequest': false,
          },
        );
        final livePayload = _unwrapPayload(liveRaw);
        if (livePayload is List) {
          final byChannel = <String, Map<String, dynamic>>{};
          for (final entry in livePayload.whereType<Map<String, dynamic>>()) {
            final cid = entry['channelId']?.toString() ?? '';
            if (cid.isNotEmpty) byChannel[cid] = entry;
          }
          return items.map((r) {
            final info = byChannel[r.channelId];
            if (info == null) return r;
            final owner = (info['owner'] ?? '').toString().trim();
            final title = (info['title'] ?? '').toString().trim();
            final living = info['living'] == true;
            final rawAvatar = (info['avatar'] ?? '').toString().trim();
            final rawCover = (info['cover'] ?? '').toString().trim();
            return r.copyWith(
              ownerName: (r.ownerName.startsWith('直播间 ') && owner.isNotEmpty)
                  ? owner
                  : null,
              roomTitle: r.roomTitle.isEmpty && title.isNotEmpty ? title : null,
              living: r.living || living,
              avatarUrl: rawAvatar.startsWith('http') ? rawAvatar : null,
              coverUrl: rawCover.startsWith('http') ? rawCover : null,
            );
          }).toList();
        }
      } catch (_) {}
    }
    return items;
  }

  Future<Map<String, dynamic>> getRecorderConfig(String id) async {
    final raw = await _request('GET', '/recorder/$id');
    final payload = _unwrapPayload(raw);
    if (payload is Map<String, dynamic>) return payload;
    return const {};
  }

  Future<void> startRecord(
    String id, {
    SessionUploadOverride? uploadOverride,
  }) async {
    await _request(
      'POST',
      '/recorder/$id/start',
      jsonBody: {
        'id': id,
        if (uploadOverride != null) 'uploadOverride': uploadOverride.toJson(),
      },
    );
  }

  Future<SessionUploadOverride?> getSessionUploadOverride(String id) async {
    final raw = await _request('GET', '/recorder/$id/session-upload');
    final payload = _unwrapPayload(raw);
    return SessionUploadOverride.fromJson(payload);
  }

  Future<SessionUploadOverride?> setSessionUploadOverride(
    String id,
    SessionUploadOverride? uploadOverride,
  ) async {
    final raw = await _request(
      'PUT',
      '/recorder/$id/session-upload',
      jsonBody: {'uploadOverride': uploadOverride?.toJson()},
    );
    final payload = _unwrapPayload(raw);
    return SessionUploadOverride.fromJson(payload);
  }

  Future<List<BiliPresetOption>> getVideoPresets() async {
    final raw = await _request('GET', '/preset/video');
    final list = raw is List ? raw : _unwrapPayload(raw);
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => BiliPresetOption.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty && e.id != 'default')
          .toList();
    }
    return const [];
  }

  Future<List<BiliSeasonOption>> getBiliSeasons(int uid) async {
    final raw = await _request(
      'GET',
      '/bili/seasons',
      query: {'uid': '$uid'},
    );
    final data = raw is Map<String, dynamic> ? raw : null;
    final seasons = data?['seasons'];
    if (seasons is List) {
      return seasons
          .whereType<Map>()
          .map((e) => BiliSeasonOption.fromJson(Map<String, dynamic>.from(e)))
          .whereType<BiliSeasonOption>()
          .toList();
    }
    return const [];
  }

  Future<int?> getDefaultWebhookUid() async {
    try {
      final raw = await _request('GET', '/config');
      if (raw is Map<String, dynamic>) {
        final webhook = raw['webhook'];
        if (webhook is Map && webhook['uid'] != null) {
          final v = webhook['uid'];
          return v is num ? v.toInt() : int.tryParse(v.toString());
        }
      }
    } catch (_) {}
    return null;
  }

  Future<({String sessionId, int count, String username, String title})>
  submitFilesUpload({
    required List<String> files,
    required SessionUploadOverride override,
    String? title,
  }) async {
    final body = <String, dynamic>{
      'files': files,
      if (override.uploadPresetId != null)
        'uploadPresetId': override.uploadPresetId,
      if (override.seasonId != null) 'seasonId': override.seasonId,
      if (override.seasonId != null && override.sectionId != null)
        'sectionId': override.sectionId,
      if (override.uid != null) 'uid': override.uid,
      if (override.usernameOverride != null &&
          override.usernameOverride!.trim().isNotEmpty)
        'usernameOverride': override.usernameOverride!.trim(),
      if (override.label != null && override.label!.trim().isNotEmpty)
        'label': override.label!.trim(),
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    };
    final raw = await _request('POST', '/files/submit-upload', jsonBody: body);
    if (raw is Map<String, dynamic>) {
      return (
        sessionId: (raw['sessionId'] ?? '').toString(),
        count: (raw['count'] is num)
            ? (raw['count'] as num).toInt()
            : files.length,
        username: (raw['username'] ?? '').toString(),
        title: (raw['title'] ?? '').toString(),
      );
    }
    throw const ApiEndpointException('提交投稿失败');
  }

  Future<void> stopRecord(String id) async {
    await _request('POST', '/recorder/$id/stop', jsonBody: {'id': id});
  }

  Future<void> updateRecorderSettings({
    required String id,
    bool? autoRecord,
    bool? onlyAudio,
    bool? notifyEnabled,
  }) async {
    final current = Map<String, dynamic>.from(await getRecorderConfig(id));
    current['id'] = id;
    if (autoRecord != null) {
      current['disableAutoCheck'] = !autoRecord;
    }
    if (onlyAudio != null) {
      current['onlyAudio'] = onlyAudio;
    }
    if (notifyEnabled != null) {
      current['liveStartNotification'] = notifyEnabled;
      current['liveEndNotification'] = notifyEnabled;
    }
    await _request('PUT', '/recorder/$id', jsonBody: current);
  }

  Future<String?> getLiveStreamUrl(String id) async {
    final raw = await _request('POST', '/recorder/$id/stream');
    final payload = _unwrapPayload(raw);
    if (payload is Map<String, dynamic>) {
      final u = payload['url']?.toString();
      if (u != null && u.isNotEmpty) {
        if (u.startsWith('http://') || u.startsWith('https://')) return u;
        return '$_baseUrl${u.startsWith('/') ? '' : '/'}$u';
      }
    }
    return null;
  }

  Future<ResolvedChannel?> resolveChannel(String url) async {
    final raw = await _request(
      'GET',
      '/recorder/manager/resolve-channel',
      query: {'url': url},
    );
    final payload = _unwrapPayload(raw);
    if (payload is Map<String, dynamic> &&
        (payload['channelId']?.toString().isNotEmpty ?? false)) {
      return ResolvedChannel.fromJson(payload, url);
    }
    return null;
  }

  /// Adds a live room using `defaultRecordConfig` from `@biliLive-tools/shared/enum.ts`.
  Future<void> addRecorder({
    required ResolvedChannel channel,
    required bool autoRecord,
    required bool useServerUploadTemplate,
  }) async {
    final body = <String, dynamic>{
      'providerId': channel.providerId,
      'channelId': channel.channelId,
      'remarks': channel.owner,
      'segment': '60',
      'quality': 'highest',
      'disableProvideCommentsWhenRecording': false,
      'saveGiftDanma': false,
      'saveSCDanma': true,
      'saveDanmaStats2DB': false,
      'streamPriorities': <String>[],
      'sourcePriorities': <String>[],
      'disableAutoCheck': !autoRecord,
      'sendToWebhook': useServerUploadTemplate,
      'noGlobalFollowFields': <String>[],
      'saveCover': false,
      'convert2Mp4': false,
      'extra': {'owner': channel.owner},
      'qualityRetry': 0,
      'formatName': 'auto',
      'useM3U8Proxy': false,
      'codecName': 'auto',
      'titleKeywords': '',
      'segmentOnTitleChange': false,
      'liveStartNotification': true,
      'chargeLiveNotification': true,
      'liveEndNotification': false,
      'weight': 10,
      'source': 'auto',
      'videoFormat': 'auto',
      'recorderType': 'ffmpeg',
      'cookie': '',
      'proxy': '',
      'cookieMode': 'all',
      'doubleScreen': true,
      'useServerTimestamp': false,
      'handleTime': [null, null],
      'debugLevel': 'none',
      'api': 'web',
    };
    await _request('POST', '/recorder/add', jsonBody: body);
  }

  Future<void> deleteRecorder(String id) async {
    await _request('DELETE', '/recorder/$id');
  }

  // ---------------------------------------------------------------------------
  // Record History & Server VOD Playback
  // ---------------------------------------------------------------------------

  Future<List<RecordHistoryEntry>> getRecordHistory({
    required String channelId,
    required String providerId,
  }) async {
    final data = await _request(
      'GET',
      '/record-history/list',
      query: {
        'room_id': channelId,
        'platform': providerId,
        'page': '1',
        'pageSize': '20',
      },
    );
    if (data is Map<String, dynamic> && data['data'] is List) {
      return (data['data'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(RecordHistoryEntry.fromJson)
          .toList();
    }
    return const [];
  }

  // File-browser endpoints return their payload directly (not recorder envelopes).
  Future<ServerFileListing> listFiles([String? path]) async {
    final raw = await _request(
      'GET',
      '/files/list',
      query: {if (path != null && path.isNotEmpty) 'path': path},
    );
    if (raw is! Map<String, dynamic>) {
      throw const ApiEndpointException('文件列表格式异常');
    }
    try {
      return ServerFileListing.fromJson(raw);
    } catch (_) {
      throw const ApiEndpointException('文件列表格式异常');
    }
  }

  /// Enumerates selected directories before queueing downloads. Bounded and
  /// deduplicated, with no recursive traversal outside the requested subtree.
  Future<List<ServerFile>> expandFileDownloads(
    List<ServerFile> selected,
  ) async {
    final revision = _configurationRevision;
    final files = <String, ServerFile>{};
    final visited = <String>{};
    var entries = 0;
    String key(String path) {
      final value = path.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');
      return path.contains('\\') || RegExp(r'^[A-Za-z]:').hasMatch(value)
          ? value.toLowerCase()
          : value;
    }

    Future<void> visit(ServerFile item, int depth) async {
      if (revision != _configurationRevision) {
        throw const ApiEndpointException('服务器已切换');
      }
      if (++entries > 10000 || depth > 32) {
        throw const ApiEndpointException('文件夹内容过多，请分批下载');
      }
      if (!item.isDirectory) {
        files[key(item.path)] = item;
        return;
      }
      final directory = key(item.path);
      if (!visited.add(directory)) return;
      final listing = await listFiles(item.path);
      if (!listing.supportsDirectoryDownload) {
        throw const ApiEndpointException('服务器需更新后才能下载文件夹');
      }
      if (revision != _configurationRevision ||
          key(listing.currentPath) != directory) {
        throw const ApiEndpointException('文件夹路径已变化，请刷新');
      }
      for (final child in listing.files) {
        final childKey = key(child.path);
        final relative = childKey.startsWith('$directory/')
            ? childKey.substring(directory.length + 1)
            : '';
        if (relative.isEmpty ||
            relative.contains('/') ||
            relative == '.' ||
            relative == '..') {
          throw const ApiEndpointException('文件夹路径异常');
        }
        await visit(child, depth + 1);
      }
    }

    for (final item in selected) {
      await visit(item, 0);
    }
    return files.values.toList(growable: false);
  }

  Future<Uri> createFileDownload(String path) async {
    final revision = _configurationRevision;
    final raw = await _request(
      'POST',
      '/files/download',
      jsonBody: {'path': path},
    );
    if (revision != _configurationRevision) {
      throw const ApiEndpointException('服务器已切换');
    }
    final id = raw is Map ? raw['fileId'] : null;
    if (id is! String || id.isEmpty) {
      throw const ApiEndpointException('无法创建下载');
    }
    return Uri.parse('$_baseUrl/assets/download/${Uri.encodeComponent(id)}');
  }

  Future<Uri> resolveFileVideo(String path) async {
    final revision = _configurationRevision;
    final raw = await _request(
      'POST',
      '/common/applyVideoId',
      jsonBody: {'videoPath': path},
    );
    if (revision != _configurationRevision) {
      throw const ApiEndpointException('服务器已切换');
    }
    final id = raw is Map ? raw['videoId'] : null;
    if (id is! String || id.isEmpty) {
      throw const ApiEndpointException('无法打开视频');
    }
    return Uri.parse('$_baseUrl/common/video/${Uri.encodeComponent(id)}');
  }

  Future<void> deleteFile(String path, {bool confirmDirectory = false}) async {
    final raw = await _request(
      'POST',
      '/files/delete',
      jsonBody: {'path': path, if (confirmDirectory) 'confirmDirectory': true},
    );
    if (raw is! Map || raw['path'] != path || raw['message'] != '删除成功') {
      throw const ApiEndpointException('服务器未确认删除成功');
    }
  }

  /// Text only, capped at 512 KiB; never buffers an entire recording or XML dump.
  Future<String> previewFileText(String path) async {
    final revision = _configurationRevision;
    final authorization = _passkey;
    final uri = await createFileDownload(path);
    if (revision != _configurationRevision) {
      throw const ApiEndpointException('服务器已切换');
    }
    final req = await _http.getUrl(uri);
    req.followRedirects = false;
    req.headers.set('Authorization', authorization);
    final res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode == 401 || res.statusCode == 403) {
      await res.drain<void>();
      onUnauthorized?.call();
      throw const ApiAuthException();
    }
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw const ApiEndpointException('无法读取弹幕');
    }
    const limit = 512 * 1024;
    final bytes = <int>[];
    var truncated = false;
    await for (final chunk in res.timeout(const Duration(seconds: 15))) {
      final remaining = limit - bytes.length;
      if (chunk.length > remaining) {
        bytes.addAll(chunk.take(remaining));
        truncated = true;
        break;
      }
      bytes.addAll(chunk);
    }
    return '${utf8.decode(bytes, allowMalformed: true)}${truncated ? '\n\n…仅预览前 512 KB，完整内容请下载' : ''}';
  }

  Future<String?> resolveVodPlayUrl(RecordHistoryEntry entry) async {
    if (entry.videoFilePath != null && entry.videoFilePath!.isNotEmpty) {
      final applied = await _request(
        'POST',
        '/common/applyVideoId',
        jsonBody: {'videoPath': entry.videoFilePath},
      );
      if (applied is Map<String, dynamic>) {
        final vid = applied['videoId']?.toString();
        if (vid != null && vid.isNotEmpty) {
          return '$_baseUrl/common/video/$vid';
        }
      }
    }
    if (entry.id > 0) {
      final info = await _request('GET', '/record-history/file/${entry.id}');
      if (info is Map<String, dynamic>) {
        final fid = info['videoFileId']?.toString();
        if (fid != null && fid.isNotEmpty) {
          return '$_baseUrl/assets/download/$fid';
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Task Queue Endpoints (`/task/*`)
  // ---------------------------------------------------------------------------

  Future<List<QueueTaskItem>> getTasks({bool strictResponse = false}) async {
    final data = await _request('GET', '/task');
    if (data is Map<String, dynamic> && data['list'] is List) {
      if (strictResponse &&
          (data['list'] as List).any(
            (row) =>
                row is! Map<String, dynamic> ||
                ![
                  'pending',
                  'running',
                  'paused',
                  'completed',
                  'error',
                  'canceled',
                ].contains(row['status']),
          )) {
        throw const ApiEndpointException('无法确认队列状态');
      }
      final raw = (data['list'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(QueueTaskItem.fromJson)
          .toList();
      return QueueTaskItem.groupByPid(raw);
    }
    if (strictResponse) throw const ApiEndpointException('无法确认队列状态');
    return const [];
  }

  Future<void> pauseTask(String taskId) async {
    await _request('POST', '/task/$taskId/pause');
  }

  Future<void> resumeTask(String taskId) async {
    await _request('POST', '/task/$taskId/resume');
  }

  Future<void> startTask(String taskId) async {
    await _request('POST', '/task/$taskId/start');
  }

  Future<void> restartTask(String taskId) async {
    await _request('POST', '/task/$taskId/restart');
  }

  Future<void> cancelTask(QueueTaskItem item) async {
    if (item.type == 'ffmpeg') {
      await _request('POST', '/task/${item.taskId}/interrupt');
    } else {
      await _request('POST', '/task/${item.taskId}/kill');
    }
  }

  Future<void> removeTasksBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    await _request('POST', '/task/removeBatch', jsonBody: {'ids': ids});
  }

  Future<void> removeTaskFile(String taskId) async {
    await _request('POST', '/task/$taskId/removeFile');
  }

  // ---------------------------------------------------------------------------
  // Platform Accounts & One-Tap / QR Login (`/user/*`, `/bili/*`, `/douyu/*`)
  // ---------------------------------------------------------------------------

  Future<List<PlatformUser>> getBiliUsers() async {
    final data = await _request('GET', '/user/list');
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(PlatformUser.fromBiliJson)
          .toList();
    }
    return const [];
  }

  Future<List<PlatformUser>> getDouyuUsers() async {
    try {
      final data = await _request('GET', '/douyu/user/list');
      if (data is List) {
        return data
            .whereType<Map<String, dynamic>>()
            .map(PlatformUser.fromDouyuJson)
            .toList();
      }
    } catch (_) {
      // Older server versions without Douyu module return empty list gracefully.
    }
    return const [];
  }

  Future<({String id, String url})> startBiliLogin() async {
    final data = await _request('POST', '/bili/login');
    if (data is Map<String, dynamic>) {
      return (
        id: (data['id'] ?? '').toString(),
        url: (data['url'] ?? '').toString(),
      );
    }
    throw const ApiEndpointException('无法获取 B站授权地址');
  }

  Future<({String status, String? failReason, String? message})> pollBiliLogin(
    String id,
  ) async {
    final data = await _request('GET', '/bili/login/poll', query: {'id': id});
    if (data is Map<String, dynamic>) {
      return (
        status: (data['status'] ?? 'scan').toString(),
        failReason: data['failReason']?.toString(),
        message: data['res']?.toString(),
      );
    }
    return (status: 'scan', failReason: null, message: null);
  }

  Future<void> cancelBiliLogin(String id) async {
    if (id.isEmpty) return;
    try {
      await _request('POST', '/bili/login/cancel', jsonBody: {'id': id});
    } catch (_) {}
  }

  Future<void> refreshDouyuUser(int uid) async {
    await _request('POST', '/douyu/user/update_auth', jsonBody: {'uid': uid});
  }

  Future<({String id, String url})> startDouyuLogin() async {
    final data = await _request('POST', '/douyu/login');
    if (data is Map<String, dynamic>) {
      return (
        id: (data['id'] ?? '').toString(),
        url: (data['url'] ?? '').toString(),
      );
    }
    throw const ApiEndpointException('无法获取斗鱼扫码地址');
  }

  Future<({String status, String? failReason})> pollDouyuLogin(
    String id,
  ) async {
    final data = await _request('GET', '/douyu/login/poll', query: {'id': id});
    if (data is Map<String, dynamic>) {
      return (
        status: (data['status'] ?? 'scan').toString(),
        failReason: data['failReason']?.toString(),
      );
    }
    return (status: 'scan', failReason: null);
  }

  Future<void> cancelDouyuLogin(String id) async {
    if (id.isEmpty) return;
    try {
      await _request('POST', '/douyu/login/cancel', jsonBody: {'id': id});
    } catch (_) {}
  }

  Future<void> deleteDouyuUser(int uid) async {
    await _request('POST', '/douyu/user/delete', jsonBody: {'uid': uid});
  }

  Uri buildDanmaSseUri(String recorderId) {
    return Uri.parse(
      '$_baseUrl/sse/recorder/danma',
    ).replace(queryParameters: {'auth': _passkey, 'id': recorderId});
  }

  Uri buildRunningTaskSseUri() {
    return Uri.parse(
      '$_baseUrl/sse/task/runningNum',
    ).replace(queryParameters: {'auth': _passkey});
  }
}
