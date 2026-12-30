import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/baolive_models.dart';
import 'native_bridge.dart';

/// Current compiled app version (kept in sync with `pubspec.yaml`).
const String kAppVersion = '1.0.13';
const String kAppBuildNumber = '17';

/// Public GitHub repository slug hosting Releases for in-app updates.
const String kUpdateRepo = '2211739979/biliLive-monitor';

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.releaseNotes,
    required this.htmlUrl,
    this.apkDownloadUrl,
    this.apkSizeBytes,
  });

  final String version;
  final String releaseNotes;
  final String htmlUrl;
  final String? apkDownloadUrl;
  final int? apkSizeBytes;

  bool get hasApkAsset =>
      apkDownloadUrl != null && apkDownloadUrl!.trim().isNotEmpty;
}

/// Lightweight GitHub Releases in-app updater with China download proxy fallback.
class UpdateService {
  UpdateService({this.repoSlug = kUpdateRepo});

  final String repoSlug;

  static const _downloadMirrors = <String>[
    'https://ghfast.top/',
    'https://gh-proxy.com/',
    '', // Direct GitHub Release URL as fallback/probe candidate
  ];

  /// Races all candidate mirrors with a small Range probe (up to 128 KB, 4s timeout)
  /// and returns them ordered from fastest measured throughput to slowest.
  Future<List<String>> _rankMirrorUrls(String rawUrl) async {
    final candidates = _downloadMirrors
        .map((prefix) => prefix.isEmpty ? rawUrl : '$prefix$rawUrl')
        .toList();

    final scored = await Future.wait(
      candidates.map((url) async {
        final speed = await _probeSpeedBytesPerSec(url);
        return (url: url, speed: speed);
      }),
    );

    final reachable = scored.where((e) => e.speed > 0).toList()
      ..sort((a, b) => b.speed.compareTo(a.speed));
    if (reachable.isEmpty) return candidates;

    final unreachable = scored
        .where((e) => e.speed <= 0)
        .map((e) => e.url)
        .toList();
    return [...reachable.map((e) => e.url), ...unreachable];
  }

  Future<double> _probeSpeedBytesPerSec(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3);
    try {
      final sw = Stopwatch()..start();
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'biliLive-monitor/$kAppVersion');
      req.headers.set('Range', 'bytes=0-131071');
      final res = await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode < 200 || res.statusCode >= 300) return 0;

      var bytes = 0;
      await for (final chunk in res.timeout(const Duration(seconds: 3))) {
        bytes += chunk.length;
        if (bytes >= 131072 || sw.elapsedMilliseconds >= 3000) break;
      }
      final sec = sw.elapsedMilliseconds / 1000.0;
      if (bytes <= 0 || sec <= 0) return 0;
      return bytes / sec;
    } catch (_) {
      return 0;
    } finally {
      client.close(force: true);
    }
  }

  /// Compares two semantic version strings (`v1.0.2` vs `1.0.1`).
  /// Returns `> 0` if `latest` is newer than `current`.
  static int compareVersions(String latest, String current) {
    List<int> parse(String s) {
      final cleaned = s
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split('+')
          .first;
      return cleaned
          .split('.')
          .map(
            (part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
          )
          .toList();
    }

    final a = parse(latest);
    final b = parse(current);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }

  /// Queries GitHub Releases `latest` API and returns [AppReleaseInfo] if reachable.
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    final uri = Uri.parse(
      'https://api.github.com/repos/$repoSlug/releases/latest',
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'biliLive-monitor/$kAppVersion');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode == 404) return null;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('检查更新失败 (${res.statusCode})');
      }
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) return null;

      final tag = (json['tag_name'] ?? '').toString().trim();
      if (tag.isEmpty) return null;

      String? apkUrl;
      int? apkSize;
      final assets = json['assets'];
      if (assets is List) {
        for (final item in assets.whereType<Map<String, dynamic>>()) {
          final name = (item['name'] ?? '').toString().toLowerCase();
          if (name.endsWith('.apk') &&
              (name.contains('arm64') || apkUrl == null)) {
            apkUrl = item['browser_download_url']?.toString();
            apkSize = (item['size'] is num)
                ? (item['size'] as num).toInt()
                : null;
            if (name.contains('arm64')) break;
          }
        }
      }

      final notes = (json['body'] ?? '').toString().trim();
      final htmlUrl =
          (json['html_url'] ?? 'https://github.com/$repoSlug/releases/latest')
              .toString();

      return AppReleaseInfo(
        version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
        releaseNotes: notes.isEmpty ? '性能优化与细节改进' : notes,
        htmlUrl: htmlUrl,
        apkDownloadUrl: apkUrl,
        apkSizeBytes: apkSize,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<AppReleaseInfo?> checkForNewerRelease({
    String currentVersion = kAppVersion,
  }) async {
    final latest = await fetchLatestRelease();
    if (latest == null) return null;
    if (compareVersions(latest.version, currentVersion) > 0) {
      return latest;
    }
    return null;
  }

  /// Downloads APK into Android app cache (`updates/baolive-update.apk`) with live progress
  /// and automatically falls back to China GitHub mirrors if direct download fails.
  Future<String> downloadApk({
    required AppReleaseInfo release,
    required void Function(double progress, String statusText) onProgress,
  }) async {
    final rawUrl = release.apkDownloadUrl;
    if (rawUrl == null || rawUrl.isEmpty) {
      throw Exception('该版本未附带安卓安装包');
    }

    final cacheRoot = await NativeBridge.instance.getCacheDirPath();
    final dirPath = cacheRoot != null && cacheRoot.isNotEmpty
        ? '$cacheRoot/updates'
        : '${Directory.systemTemp.path}/baolive_updates';
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    } else {
      // Clean stale APKs from previous updates so cache doesn't grow unbounded.
      try {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
            await entity.delete();
          }
        }
      } catch (_) {}
    }
    final targetPath = '$dirPath/biliLive-monitor-${release.version}.apk';

    onProgress(0.0, '正在测速选择线路…');
    final orderedUrls = await _rankMirrorUrls(rawUrl);

    Object? lastError;
    for (var i = 0; i < orderedUrls.length; i++) {
      final candidateUrl = orderedUrls[i];
      try {
        onProgress(0.0, i == 0 ? '正在连接最快线路…' : '正在切换备用线路…');
        await _streamDownload(
          url: candidateUrl,
          targetPath: targetPath,
          expectedBytes: release.apkSizeBytes,
          onProgress: onProgress,
        );
        return targetPath;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('下载失败：${lastError ?? '网络不可达'}');
  }

  Future<void> _streamDownload({
    required String url,
    required String targetPath,
    required int? expectedBytes,
    required void Function(double progress, String statusText) onProgress,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    final file = File(targetPath);
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'biliLive-monitor/$kAppVersion');
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }

      final total = res.contentLength > 0
          ? res.contentLength
          : (expectedBytes ?? 0);
      sink = file.openWrite();
      var received = 0;
      var lastEmitMs = 0;
      var slowSinceMs = 0;
      var windowStartMs = DateTime.now().millisecondsSinceEpoch;
      var windowBytes = 0;

      await for (final chunk in res.timeout(const Duration(seconds: 15))) {
        sink.add(chunk);
        received += chunk.length;
        windowBytes += chunk.length;
        final nowMs = DateTime.now().millisecondsSinceEpoch;

        // Abort slow line if sustained throughput stays under 80 KB/s for 6s
        final windowElapsed = nowMs - windowStartMs;
        if (windowElapsed >= 2000) {
          final speedBps = windowBytes / (windowElapsed / 1000.0);
          windowStartMs = nowMs;
          windowBytes = 0;
          final remaining = total > 0 ? total - received : 10 * 1024 * 1024;
          if (speedBps < 80 * 1024 && remaining > 512 * 1024) {
            if (slowSinceMs == 0) {
              slowSinceMs = nowMs;
            } else if (nowMs - slowSinceMs >= 6000) {
              throw Exception('当前线路过慢');
            }
          } else {
            slowSinceMs = 0;
          }
        }

        if (nowMs - lastEmitMs >= 120) {
          lastEmitMs = nowMs;
          final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          final txt = total > 0
              ? '已下载 ${formatBytes(received)} / ${formatBytes(total)}'
              : '已下载 ${formatBytes(received)}';
          onProgress(ratio, txt);
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (received < 1024 * 1024) {
        throw Exception('安装包体积异常');
      }
      onProgress(1.0, '下载完成');
    } catch (_) {
      await sink?.close();
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}
