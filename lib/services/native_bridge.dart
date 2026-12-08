import 'dart:io';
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

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText' && call.arguments is String) {
        onSharedText?.call(call.arguments as String);
      } else if (call.method == 'onNotificationRoute' &&
          call.arguments is String) {
        onNotificationRoute?.call(call.arguments as String);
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

  Future<bool> enterPiP() async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _ch.invokeMethod<bool>('enterPiP');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoPiP(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<bool>('setAutoPiP', {'enabled': enabled});
    } catch (_) {}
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

  Future<String?> getCacheDirPath() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<String>('getCacheDirPath');
    } catch (_) {
      return null;
    }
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
