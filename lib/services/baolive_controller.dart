import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/baolive_models.dart';
import '../theme/flush_theme.dart';
import 'api_client.dart';
import 'native_bridge.dart';
import 'sse_client.dart';
import 'update_service.dart';

/// Regex extractor for live room URLs pasted or shared from Bilibili / Douyu / Huya / Douyin / XHS.
final RegExp kLiveUrlRegex = RegExp(
  r'https?://(?:live\.bilibili\.com|b23\.tv|(?:www\.|m\.)?douyu\.com|(?:www\.|m\.)?huya\.com|live\.douyin\.com|v\.douyin\.com|xhslink\.com|www\.tiktok\.com)/[^\s"<>，。！]+',
  caseSensitive: false,
);

class SentinelSummary {
  const SentinelSummary({
    required this.isNormal,
    required this.message,
    required this.actionLabel,
    this.failedTask,
    this.targetTab,
  });

  final bool isNormal;
  final String message;
  final String actionLabel;
  final QueueTaskItem? failedTask;
  final int? targetTab;
}

/// Central `ChangeNotifier` micro-kernel controller (BaoCode WorkbenchServices style).
/// Zero reflection, zero codegen, surgical UI rebuilds.
class BaoLiveController extends ChangeNotifier {
  BaoLiveController({BaoLiveApiClient? apiClient}) {
    api = apiClient ?? BaoLiveApiClient(onUnauthorized: _handleUnauthorized);
  }

  late final BaoLiveApiClient api;
  final UpdateService updater = UpdateService();
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  SharedPreferences? _prefs;
  AppReleaseInfo? _availableUpdate;

  static const _kHostKey = 'baolive.host';
  static const _kPasskeyFallback = 'baolive.passkey.fallback';
  static const _kPaletteKey = 'baolive.palette';
  static const _kAppearanceKey = 'baolive.appearance';
  static const _kLiveSwKey = 'baolive.sw_live';
  static const _kAlertSwKey = 'baolive.sw_alert';
  static const _kDiskSwKey = 'baolive.sw_disk';
  static const _kRoomsGridKey = 'baolive.rooms_grid';
  static const _kHapticsKey = 'baolive.haptics';
  static const _kOnboardKey = 'baolive.onboarding_seen';
  static const _kLastClipKey = 'baolive.last_clip_url';
  static const _kDismissedUpdateKey = 'baolive.dismissed_update_version';

  bool _booting = true;
  bool _authenticated = false;
  bool _serverOnline = true;
  bool _inForeground = true;
  bool _refreshing = false;
  BaoPaletteId _palette = BaoPaletteId.cloudMulti;
  BaoAppearanceMode _appearance = BaoAppearanceMode.system;

  String _serverVersion = '';
  int _latencyMs = 0;

  List<RecorderItem> _recorders = const [];
  List<QueueTaskItem> _tasks = const [];
  List<PlatformUser> _biliUsers = const [];
  List<PlatformUser> _douyuUsers = const [];
  DiskSpaceInfo? _diskSpace;

  bool _liveNotifyEnabled = true;
  bool _alertNotifyEnabled = true;
  bool _diskNotifyEnabled = true;
  bool _roomsGridMode = false;
  bool _hapticsEnabled = true;
  bool _onboardingSeen = true;
  String _dismissedUpdateVersion = '';
  DateTime? _lastUpdateCheckAt;

  int _currentTab = 0; // 0:首页, 1:录制, 2:队列, 3:文件, 4:我的
  String _roomFilter = 'all'; // 'all' | 'rec' | 'idle'
  String _queueFilter = 'all'; // 'all' | 'run' | 'done'
  String? _expandedTaskId;

  // Pending quick-add URL detected from OS share intent or clipboard
  String? _pendingQuickAddUrl;
  String? _pendingRouteRoomId;

  // Background polling, 1s clock tick for recording timers, and SSE task stream
  Timer? _pollTimer;
  Timer? _clockTimer;
  BaoSseSubscription? _taskSse;

  // State tracking for key event notifications
  final Set<String> _knownLiveIds = <String>{};
  final Set<String> _mutedLiveRoomIds = <String>{};
  final Set<String> _knownFailedTaskIds = <String>{};

  void setRoomLiveNotifyCached(String roomId, bool enabled) {
    if (enabled) {
      _mutedLiveRoomIds.remove(roomId);
    } else {
      _mutedLiveRoomIds.add(roomId);
    }
  }

  bool _notifiedLowDisk = false;
  bool _notifiedCookieExpiring = false;
  bool _hasBaselineSnapshot = false;
  bool _loadedOnce = false;
  DateTime? _lastLiveInfoAt;

  /// True once the first full refresh after login/boot has finished
  /// (successfully or not), so screens can wait for real data.
  bool get hasLoadedOnce => _loadedOnce;

  // Getters
  bool get isBooting => _booting;
  bool get isAuthenticated => _authenticated;
  bool get serverOnline => _serverOnline;
  bool get isRefreshing => _refreshing;
  BaoPaletteId get palette => _palette;
  BaoAppearanceMode get appearance => _appearance;
  String get serverHost => api.baseUrl;
  String get savedPasskey => api.passkey;
  String get serverVersion => _serverVersion;
  int get latencyMs => _latencyMs;

  List<RecorderItem> get recorders => _recorders;
  List<QueueTaskItem> get tasks => _tasks;
  List<PlatformUser> get biliUsers => _biliUsers;
  List<PlatformUser> get douyuUsers => _douyuUsers;
  DiskSpaceInfo? get diskSpace => _diskSpace;

  bool get liveNotifyEnabled => _liveNotifyEnabled;
  bool get alertNotifyEnabled => _alertNotifyEnabled;
  bool get diskNotifyEnabled => _diskNotifyEnabled;
  bool get roomsGridMode => _roomsGridMode;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get onboardingSeen => _onboardingSeen;

  void markOnboardingSeen() {
    if (_onboardingSeen) return;
    _onboardingSeen = true;
    _prefs?.setBool(_kOnboardKey, true);
    notifyListeners();
  }

  int _tourRun = 0;
  int get tourRun => _tourRun;

  /// Test/preview only: show the main shell with sample data, no server.
  @visibleForTesting
  void debugSeed({
    required List<RecorderItem> recorders,
    List<QueueTaskItem> tasks = const [],
    List<PlatformUser> biliUsers = const [],
    List<PlatformUser> douyuUsers = const [],
    DiskSpaceInfo? disk,
    int latencyMs = 38,
    bool loaded = true,
    bool? serverOnline,
    bool? onboardingSeen,
    AppReleaseInfo? availableUpdate,
  }) {
    _booting = false;
    _authenticated = true;
    _loadedOnce = loaded;
    if (serverOnline != null) _serverOnline = serverOnline;
    if (onboardingSeen != null) _onboardingSeen = onboardingSeen;
    if (availableUpdate != null) _availableUpdate = availableUpdate;
    _recorders = recorders;
    _tasks = tasks;
    _biliUsers = biliUsers;
    _douyuUsers = douyuUsers;
    _diskSpace = disk;
    _latencyMs = latencyMs;
    notifyListeners();
  }

  /// Replays the home-screen spotlight tour (from 我的 → 使用教程).
  void replayTutorial() {
    _onboardingSeen = false;
    _tourRun++;
    _currentTab = 0;
    notifyListeners();
  }

  int get currentTab => _currentTab;
  String get roomFilter => _roomFilter;
  String get queueFilter => _queueFilter;
  String? get expandedTaskId => _expandedTaskId;
  String? get pendingQuickAddUrl => _pendingQuickAddUrl;
  String? get pendingRouteRoomId => _pendingRouteRoomId;
  AppReleaseInfo? get availableUpdate => _availableUpdate;
  bool get hasAppUpdate => _availableUpdate != null;
  String get dismissedUpdateVersion => _dismissedUpdateVersion;

  /// Newer release that should auto-prompt the user (null if already dismissed).
  AppReleaseInfo? get pendingUpdatePrompt {
    final rel = _availableUpdate;
    if (rel == null) return null;
    if (rel.version == _dismissedUpdateVersion) return null;
    return rel;
  }

  int get recordingCount => _recorders.where((r) => r.isRecording).length;
  int get activeQueueCount => _tasks.where((t) => t.isActive).length;
  bool get hasQueueError => _tasks.any((t) => t.isError);
  bool get hasAccountWarning {
    final now = DateTime.now();
    return _biliUsers.any((u) => u.isExpiringSoon(now)) ||
        _douyuUsers.any((u) => u.isExpiringSoon(now));
  }

  /// Reclaimable bytes from completed FFmpeg / burn output tasks.
  int get reclaimableBytes {
    var sum = 0;
    for (final t in _tasks) {
      if (t.isCompleted && t.isEncoding && t.fileSizeBytes != null) {
        sum += t.fileSizeBytes!;
      }
    }
    return sum;
  }

  SentinelSummary get sentinel {
    for (final t in _tasks) {
      if (t.isError) {
        final pct = t.effectiveProgress.round();
        final suffix = pct > 0 ? ' ($pct%)' : '';
        return SentinelSummary(
          isNormal: false,
          message: '${t.name}异常$suffix',
          actionLabel: t.canRestart ? '续传 ›' : '查看 ›',
          failedTask: t,
          targetTab: 2,
        );
      }
    }
    final now = DateTime.now();
    for (final u in [..._biliUsers, ..._douyuUsers]) {
      final days = u.remainingDays(now);
      if (days != null && days <= 3) {
        return SentinelSummary(
          isNormal: false,
          message:
              '${u.platform == 'bili' ? 'B站' : '斗鱼'}账号 ${u.name} 剩 ${days.clamp(0, 99)} 天过期',
          actionLabel: '续期 ›',
          targetTab: 4,
        );
      }
    }
    if (_diskSpace != null && _diskSpace!.freeGb < 15) {
      return SentinelSummary(
        isNormal: false,
        message: '服务器可用磁盘仅剩 ${_diskSpace!.freeGb.toStringAsFixed(1)} GB',
        actionLabel: '清理 ›',
        targetTab: 4,
      );
    }
    return const SentinelSummary(
      isNormal: true,
      message: '全部录制与投稿队列运行正常',
      actionLabel: '正常',
      targetTab: 2,
    );
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _palette = BaoPaletteId.fromKey(_prefs?.getString(_kPaletteKey));
    _appearance = BaoAppearanceMode.fromKey(_prefs?.getString(_kAppearanceKey));
    _liveNotifyEnabled = _prefs?.getBool(_kLiveSwKey) ?? true;
    _alertNotifyEnabled = _prefs?.getBool(_kAlertSwKey) ?? true;
    _diskNotifyEnabled = _prefs?.getBool(_kDiskSwKey) ?? true;
    _roomsGridMode = _prefs?.getBool(_kRoomsGridKey) ?? false;
    _hapticsEnabled = _prefs?.getBool(_kHapticsKey) ?? true;
    _onboardingSeen = _prefs?.getBool(_kOnboardKey) ?? false;
    _dismissedUpdateVersion = _prefs?.getString(_kDismissedUpdateKey) ?? '';

    final savedHost = _prefs?.getString(_kHostKey) ?? '';
    String savedKey = '';
    try {
      savedKey =
          (await _secure
              .read(key: 'baolive_passkey')
              .timeout(const Duration(seconds: 2))) ??
          '';
    } catch (_) {
      savedKey = _prefs?.getString(_kPasskeyFallback) ?? '';
    }

    NativeBridge.instance.onSharedText = handleIncomingShareText;
    NativeBridge.instance.onNotificationRoute = _handleNotificationRoute;
    await NativeBridge.instance.init();

    if (savedHost.isNotEmpty && savedKey.isNotEmpty) {
      api.configure(baseUrl: savedHost, passkey: savedKey);
      try {
        final check = await api.testConnection(
          hostInput: savedHost,
          keyInput: savedKey,
        );
        _serverVersion = check.version;
        _latencyMs = check.latencyMs;
        _serverOnline = true;
        _authenticated = true;
        _startLiveLoops();
        unawaited(refreshAll());
      } on ApiAuthException {
        await _clearSavedKeyOnly();
        _authenticated = false;
      } catch (_) {
        // Keep credentials if network is temporarily unreachable, enter & auto-retry.
        _serverOnline = false;
        _authenticated = true;
        _startLiveLoops();
      }
    }

    _booting = false;
    notifyListeners();
    unawaited(checkAppUpdate(silent: true));
  }

  Future<AppReleaseInfo?> checkAppUpdate({bool silent = false}) async {
    _lastUpdateCheckAt = DateTime.now();
    try {
      final newer = await updater.checkForNewerRelease();
      _availableUpdate = newer;
      notifyListeners();
      return newer;
    } catch (_) {
      if (!silent) rethrow;
      return null;
    }
  }

  Future<void> checkAppUpdateIfStale({
    Duration minInterval = const Duration(hours: 3),
  }) async {
    final last = _lastUpdateCheckAt;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      return;
    }
    await checkAppUpdate(silent: true);
  }

  Future<void> dismissUpdatePrompt(String version) async {
    if (_dismissedUpdateVersion == version) return;
    _dismissedUpdateVersion = version;
    await _prefs?.setString(_kDismissedUpdateKey, version);
    notifyListeners();
  }

  void triggerHaptic() {
    if (_hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  void cyclePalette() {
    setPalette(_palette.next());
  }

  void setPalette(BaoPaletteId next) {
    if (_palette == next) return;
    _palette = next;
    _prefs?.setString(_kPaletteKey, _palette.key);
    triggerHaptic();
    notifyListeners();
  }

  void setAppearance(BaoAppearanceMode next) {
    if (_appearance == next) return;
    _appearance = next;
    _prefs?.setString(_kAppearanceKey, _appearance.key);
    triggerHaptic();
    notifyListeners();
  }

  void setRoomsGridMode(bool grid) {
    if (_roomsGridMode == grid) return;
    _roomsGridMode = grid;
    _prefs?.setBool(_kRoomsGridKey, grid);
    triggerHaptic();
    notifyListeners();
  }

  void setHapticsEnabled(bool enabled) {
    _hapticsEnabled = enabled;
    _prefs?.setBool(_kHapticsKey, enabled);
    if (enabled) HapticFeedback.selectionClick();
    notifyListeners();
  }

  void setTab(int idx) {
    if (idx < 0 || idx > 4 || _currentTab == idx) return;
    _currentTab = idx;
    triggerHaptic();
    notifyListeners();
  }

  void setRoomFilter(String f) {
    _roomFilter = f;
    notifyListeners();
  }

  void setQueueFilter(String f) {
    _queueFilter = f;
    notifyListeners();
  }

  void toggleExpandedTask(String taskId) {
    _expandedTaskId = (_expandedTaskId == taskId) ? null : taskId;
    notifyListeners();
  }

  void setLiveNotify(bool v) {
    _liveNotifyEnabled = v;
    _prefs?.setBool(_kLiveSwKey, v);
    notifyListeners();
  }

  void setAlertNotify(bool v) {
    _alertNotifyEnabled = v;
    _prefs?.setBool(_kAlertSwKey, v);
    notifyListeners();
  }

  void setDiskNotify(bool v) {
    _diskNotifyEnabled = v;
    _prefs?.setBool(_kDiskSwKey, v);
    notifyListeners();
  }

  Future<VersionCheckResult> testServer({
    required String host,
    required String key,
  }) {
    return api.testConnection(hostInput: host, keyInput: key);
  }

  Future<VersionCheckResult> connectAndLogin({
    required String host,
    required String key,
  }) async {
    final res = await api.testConnection(hostInput: host, keyInput: key);
    api.configure(baseUrl: res.normalizedHost, passkey: key.trim());

    await _prefs?.setString(_kHostKey, res.normalizedHost);
    try {
      await _secure
          .write(key: 'baolive_passkey', value: key.trim())
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      await _prefs?.setString(_kPasskeyFallback, key.trim());
    }

    _serverVersion = res.version;
    _latencyMs = res.latencyMs;
    _serverOnline = true;
    _authenticated = true;
    _currentTab = 0;
    _hasBaselineSnapshot = false;
    _loadedOnce = false;
    _lastLiveInfoAt = null;
    _startLiveLoops();
    notifyListeners();
    await refreshAll();
    return res;
  }

  Future<void> logout() async {
    _stopLiveLoops();
    await _clearSavedKeyOnly();
    _authenticated = false;
    _lastLiveInfoAt = null;
    _recorders = const [];
    _tasks = const [];
    _biliUsers = const [];
    _douyuUsers = const [];
    _diskSpace = null;
    notifyListeners();
  }

  void _handleUnauthorized() {
    if (!_authenticated) return;
    logout();
  }

  Future<void> _clearSavedKeyOnly() async {
    try {
      await _secure
          .delete(key: 'baolive_passkey')
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    await _prefs?.remove(_kPasskeyFallback);
  }

  void setAppForeground(bool foreground) {
    if (_inForeground == foreground) return;
    _inForeground = foreground;
    if (!_authenticated) return;
    _startLiveLoops();
  }

  void _startLiveLoops() {
    _stopLiveLoops();
    final pollInterval = _inForeground
        ? const Duration(seconds: 12)
        : const Duration(seconds: 60);
    _pollTimer = Timer.periodic(pollInterval, (_) => refreshAll(silent: true));
    if (_inForeground) {
      _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_recorders.any((r) => r.isRecording)) {
          notifyListeners();
        }
      });
    }
    _taskSse = BaoSseSubscription(
      uriBuilder: api.buildRunningTaskSseUri,
      onData: (_) => refreshTasksOnly(),
    )..start();
  }

  void _stopLiveLoops() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    _taskSse?.dispose();
    _taskSse = null;
  }

  Future<void> refreshTasksOnly() async {
    if (!_authenticated) return;
    try {
      final list = await api.getTasks();
      _tasks = list;
      _evaluateKeyAlerts();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshAll({bool silent = false}) async {
    if (!_authenticated) return;
    if (!silent) {
      _refreshing = true;
      notifyListeners();
    }

    try {
      final now = DateTime.now();
      final shouldFetchLiveInfo =
          !silent &&
          (_lastLiveInfoAt == null ||
              now.difference(_lastLiveInfoAt!) >= const Duration(seconds: 30));
      if (shouldFetchLiveInfo) _lastLiveInfoAt = now;

      final results = await Future.wait<Object?>([
        api.pingVersion().then<Object?>((v) => v).catchError((_) => null),
        api
            .getRecorders(fetchLiveInfo: shouldFetchLiveInfo)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        api.getTasks().then<Object?>((v) => v).catchError((_) => null),
        api.getDiskSpace().then<Object?>((v) => v).catchError((_) => null),
        api.getBiliUsers().then<Object?>((v) => v).catchError((_) => null),
        api.getDouyuUsers().then<Object?>((v) => v).catchError((_) => null),
      ]);

      final ping = results[0];
      if (ping is (String, int)) {
        _serverOnline = true;
        if (ping.$1.isNotEmpty) _serverVersion = ping.$1;
        _latencyMs = ping.$2;
      } else {
        _serverOnline = false;
      }
      if (results[1] is List<RecorderItem>) {
        final prevById = {for (final r in _recorders) r.id: r};
        _recorders = (results[1] as List<RecorderItem>).map((r) {
          final prev = prevById[r.id];
          if (prev == null) return r;
          return r.copyWith(
            ownerName:
                (r.ownerName.startsWith('直播间 ') &&
                    !prev.ownerName.startsWith('直播间 '))
                ? prev.ownerName
                : null,
            avatarUrl: r.avatarUrl ?? prev.avatarUrl,
            coverUrl: r.coverUrl ?? prev.coverUrl,
          );
        }).toList();
      }
      if (results[2] is List<QueueTaskItem>) {
        _tasks = results[2] as List<QueueTaskItem>;
      }
      if (results[3] is DiskSpaceInfo) {
        _diskSpace = results[3] as DiskSpaceInfo;
      }
      if (results[4] is List<PlatformUser>) {
        _biliUsers = results[4] as List<PlatformUser>;
      }
      if (results[5] is List<PlatformUser>) {
        _douyuUsers = results[5] as List<PlatformUser>;
      }

      _evaluateKeyAlerts();
    } finally {
      _refreshing = false;
      _loadedOnce = true;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 4 Key Event Push Notifications (Open stream, Upload stuck, Low disk, Cookie)
  // ---------------------------------------------------------------------------

  void _evaluateKeyAlerts() {
    if (!_hasBaselineSnapshot) {
      _knownLiveIds
        ..clear()
        ..addAll(
          _recorders.where((r) => r.isRecording || r.living).map((r) => r.id),
        );
      _knownFailedTaskIds
        ..clear()
        ..addAll(_tasks.where((t) => t.isError).map((t) => t.taskId));
      _hasBaselineSnapshot = true;
      return;
    }

    for (final r in _recorders) {
      final isNowLive = r.isRecording || r.living;
      if (isNowLive && !_knownLiveIds.contains(r.id)) {
        _knownLiveIds.add(r.id);
        if (_liveNotifyEnabled && !_mutedLiveRoomIds.contains(r.id)) {
          final body = r.roomTitle.isNotEmpty
              ? (r.isRecording ? '${r.roomTitle} · 录制中' : r.roomTitle)
              : (r.isRecording
                    ? '${r.platformLabel} · 录制中'
                    : '${r.platformLabel}直播中');
          NativeBridge.instance.showAlertNotification(
            id: r.id.hashCode & 0x7FFFFFFF,
            title: '${r.ownerName} 开播了',
            body: body,
            route: 'room:${r.id}',
          );
        }
      } else if (!isNowLive) {
        _knownLiveIds.remove(r.id);
      }
    }

    if (_alertNotifyEnabled) {
      for (final t in _tasks) {
        if (t.isError && !_knownFailedTaskIds.contains(t.taskId)) {
          _knownFailedTaskIds.add(t.taskId);
          NativeBridge.instance.showAlertNotification(
            id: t.taskId.hashCode & 0x7FFFFFFF,
            title: '队列任务异常：${t.name}',
            body: t.conciseSubtitle,
            route: 'tab:2',
          );
        } else if (!t.isError) {
          _knownFailedTaskIds.remove(t.taskId);
        }
      }

      final now = DateTime.now();
      final expiring = [
        ..._biliUsers,
        ..._douyuUsers,
      ].where((u) => (u.remainingDays(now) ?? 99) <= 2).toList();
      if (expiring.isNotEmpty && !_notifiedCookieExpiring) {
        _notifiedCookieExpiring = true;
        final u = expiring.first;
        NativeBridge.instance.showAlertNotification(
          id: 9002,
          title: '${u.platform == 'bili' ? 'B站' : '斗鱼'}账号即将过期',
          body: '${u.name} 登录即将过期',
          route: 'tab:mine',
        );
      } else if (expiring.isEmpty) {
        _notifiedCookieExpiring = false;
      }
    }

    if (_diskNotifyEnabled && _diskSpace != null) {
      if (_diskSpace!.freeGb < 15 && !_notifiedLowDisk) {
        _notifiedLowDisk = true;
        NativeBridge.instance.showAlertNotification(
          id: 9001,
          title: '服务器磁盘空间不足',
          body: '剩余 ${_diskSpace!.freeGb.toStringAsFixed(1)} GB',
          route: 'tab:mine',
        );
      } else if (_diskSpace!.freeGb >= 20) {
        _notifiedLowDisk = false;
      }
    }
  }

  void _handleNotificationRoute(String route) {
    if (route.startsWith('tab:')) {
      // Keep old account/disk notifications (tab:3) pointing to Mine.
      final target = route.substring(4);
      final idx = target == 'mine' || target == '3' ? 4 : int.tryParse(target);
      if (idx != null && idx >= 0 && idx <= 4) {
        _currentTab = idx;
        notifyListeners();
      }
    } else if (route.startsWith('room:')) {
      _pendingRouteRoomId = route.substring(5);
      notifyListeners();
    }
  }

  String? consumePendingRouteRoomId() {
    final v = _pendingRouteRoomId;
    _pendingRouteRoomId = null;
    return v;
  }

  // ---------------------------------------------------------------------------
  // System Share & Clipboard Sensing Quick-Add
  // ---------------------------------------------------------------------------

  void handleIncomingShareText(String rawText) {
    final match = kLiveUrlRegex.firstMatch(rawText);
    final url =
        match?.group(0) ?? (rawText.startsWith('http') ? rawText.trim() : null);
    if (url != null && url.isNotEmpty) {
      _pendingQuickAddUrl = url;
      notifyListeners();
    }
  }

  Future<void> checkClipboardForLiveUrl({bool forceOpenSheet = false}) async {
    if (!_authenticated) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      final match = kLiveUrlRegex.firstMatch(text);
      if (match != null) {
        final url = match.group(0)!;
        final lastSeen = _prefs?.getString(_kLastClipKey);
        final alreadyMonitored = _recorders.any(
          (r) => r.channelUrl.isNotEmpty && url.contains(r.channelId),
        );
        if (forceOpenSheet || (url != lastSeen && !alreadyMonitored)) {
          await _prefs?.setString(_kLastClipKey, url);
          _pendingQuickAddUrl = url;
          notifyListeners();
          return;
        }
      }
    } catch (_) {}

    if (forceOpenSheet) {
      _pendingQuickAddUrl = '';
      notifyListeners();
    }
  }

  String? consumePendingQuickAddUrl() {
    final v = _pendingQuickAddUrl;
    _pendingQuickAddUrl = null;
    return v;
  }

  // ---------------------------------------------------------------------------
  // Quick Actions (Home 4 Bare Duotone Actions, Room Controls, Queue Actions)
  // ---------------------------------------------------------------------------

  Future<String> retryAllFailed() async {
    var count = 0;
    for (final t in _tasks) {
      if (t.isError && t.canRestart) {
        await api.restartTask(t.taskId);
        count++;
      } else if (t.isPaused) {
        await api.resumeTask(t.taskId);
        count++;
      }
    }
    final abnormalWebhooks = await api.testWebhook().catchError(
      (_) => const <Map<String, dynamic>>[],
    );
    if (abnormalWebhooks.isNotEmpty) {
      final ids = abnormalWebhooks
          .map((e) => (e['id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toList();
      if (ids.isNotEmpty) {
        await api.handleWebhook(ids);
        count += ids.length;
      }
    }
    await refreshAll(silent: true);
    return count > 0 ? '已重试 $count 项' : '没有失败的任务';
  }

  Future<String> runSelfCheck() async {
    final abnormal = await api.testWebhook();
    await refreshAll(silent: true);
    if (abnormal.isEmpty && !hasAccountWarning && !hasQueueError) {
      return '一切正常';
    }
    if (abnormal.isNotEmpty) {
      return '${abnormal.length} 条录播记录异常';
    }
    if (hasAccountWarning) {
      return '账号即将过期';
    }
    return '队列存在待续传任务';
  }

  Future<String> cleanCompletedOutputs() async {
    final completedEncodes = _tasks
        .where((t) => t.isCompleted && t.isEncoding)
        .toList();
    final completedIds = _tasks
        .where((t) => t.isCompleted)
        .map((t) => t.taskId)
        .toList();

    var freed = 0;
    for (final item in completedEncodes) {
      try {
        await api.removeTaskFile(item.taskId);
        freed += item.fileSizeBytes ?? 0;
      } catch (_) {}
    }
    if (completedIds.isNotEmpty) {
      await api.removeTasksBatch(completedIds);
    }
    await refreshAll(silent: true);
    if (freed > 0) {
      return '已释放 ${formatBytes(freed)}';
    }
    if (completedIds.isNotEmpty) {
      return '已清理 ${completedIds.length} 条记录';
    }
    return '没有可清理的内容';
  }

  Future<int> clearFinishedQueueRecords() async {
    final ids = _tasks
        .where((t) => t.isCompleted)
        .map((t) => t.taskId)
        .toList();
    if (ids.isEmpty) return 0;
    await api.removeTasksBatch(ids);
    await refreshTasksOnly();
    return ids.length;
  }

  @override
  void dispose() {
    _stopLiveLoops();
    super.dispose();
  }
}
