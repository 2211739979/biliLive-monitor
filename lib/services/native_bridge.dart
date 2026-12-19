import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Zero-dependency native bridge for Android/iOS OS integrations:
/// 1. System Share Intent (`android.intent.action.SEND` live room links)
/// 2. System Picture-in-Picture (`enterPiP` & auto-PiP when returning to desktop)
/// 3. Key event system notifications with tap-to-route deep links
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  static const MethodChannel _ch = MethodChannel('dev.baolive/native');

  void Function(String sharedText)? onSharedText;
  void Function(String route)? onNotificationRoute;
  bool _initialized = false;

  /// True while the app is shown as a system picture-in-picture window.
  final ValueNotifier<bool> pipMode = ValueNotifier<bool>(false);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText' && call.arguments is String) {
        onSharedText?.call(call.arguments as String);
      } else if (call.method == 'onNotificationRoute' &&
          call.arguments is String) {
        onNotificationRoute?.call(call.arguments as String);
      } else if (call.method == 'onPipChanged' && call.arguments is bool) {
        pipMode.value = call.arguments as bool;
      }
    });

    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('requestNotificationPermission');
      final initialShare = await _ch.invokeMethod<String>(
        'consumeInitialSharedText',
      );
      if (initialShare != null && initialShare.trim().isNotEmpty) {
        onSharedText?.call(initialShare.trim());
      }
      final initialRoute = await _ch.invokeMethod<String>(
        'consumeInitialNotifyRoute',
      );
      if (initialRoute != null && initialRoute.trim().isNotEmpty) {
        onNotificationRoute?.call(initialRoute.trim());
      }
    } catch (_) {}
  }

  Future<bool> enterPiP({Size? videoSize}) async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _ch.invokeMethod<bool>(
        'enterPiP',
        _ratioArgs(videoSize),
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoPiP(bool enabled, {Size? videoSize}) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('setAutoPiP', {
        'enabled': enabled,
        ..._ratioArgs(videoSize),
      });
    } catch (_) {}
  }

  Map<String, int> _ratioArgs(Size? s) {
    if (s == null || s.width <= 0 || s.height <= 0) return const {};
    return {'w': s.width.round(), 'h': s.height.round()};
  }

  Future<void> showAlertNotification({
    required int id,
    required String title,
    required String body,
    required String route,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('showAlertNotification', {
        'id': id,
        'title': title,
        'body': body,
        'route': route,
      });
    } catch (_) {}
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {}
  }

  Future<String?> getCacheDirPath() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<String>('getCacheDirPath');
    } catch (_) {
      return null;
    }
  }

  /// Queues an authenticated Android download or exports a file on iOS.
  ///
  /// Returns false only when the iOS export picker is cancelled. Invalid input,
  /// download/export failures, and unsupported platforms throw instead. Android
  /// success confirms queueing, not completion of the background download.
  Future<bool> downloadServerFile({
    required String url,
    required String authorization,
    required String fileName,
  }) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      throw UnsupportedError('Native file downloads require Android or iOS.');
    }
    final result = await _ch.invokeMethod<bool>('downloadServerFile', {
      'url': url,
      'authorization': authorization,
      'fileName': fileName,
    });
    if (result == null) {
      throw PlatformException(
        code: 'download_failed',
        message: 'The native download returned no result.',
      );
    }
    return result;
  }

  Future<bool> installApk(String filePath) async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _ch.invokeMethod<bool>('installApk', {
        'path': filePath,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}
