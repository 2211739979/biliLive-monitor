import 'dart:async';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';

/// Pure-White One-Tap Local Bilibili App Authorization & QR Fallback Sheet.
/// Calls `POST /bili/login` -> launches `bilibili://browser/?url=...` on the same phone
/// (no 2nd device required!) and polls `GET /bili/login/poll` until completed.
Future<void> openBiliAuthSheet({
  required BuildContext context,
  required BaoLiveController controller,
}) {
  return showFlushBottomSheet<void>(
    context: context,
    builder: (ctx) => _BiliAuthSheetBody(controller: controller),
  );
}

class _BiliAuthSheetBody extends StatefulWidget {
  const _BiliAuthSheetBody({required this.controller});

  final BaoLiveController controller;

  @override
  State<_BiliAuthSheetBody> createState() => _BiliAuthSheetBodyState();
}

class _BiliAuthSheetBodyState extends State<_BiliAuthSheetBody> {
  bool _qrMode = false;
  bool _starting = false;
  String? _sessionId;
  String? _authUrl;
  String? _statusHint;
  bool _hasError = false;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_sessionId != null) {
      widget.controller.api.cancelBiliLogin(_sessionId!);
    }
    super.dispose();
  }

  Future<String?> _ensureAuthSession({bool reset = false}) async {
    if (!reset && _authUrl != null && _authUrl!.isNotEmpty) return _authUrl;
    _pollTimer?.cancel();
    if (_sessionId != null) {
      unawaited(widget.controller.api.cancelBiliLogin(_sessionId!));
      _sessionId = null;
    }
    setState(() {
      _starting = true;
      _authUrl = null;
      _statusHint = null;
      _hasError = false;
    });
    try {
      final session = await widget.controller.api.startBiliLogin();
      if (!mounted) return null;
      _sessionId = session.id;
      _authUrl = session.url;
      _startPolling(session.id);
      setState(() {});
      return session.url;
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _statusHint = e.toString();
        });
      }
      return null;
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _startPolling(String id) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final res = await widget.controller.api.pollBiliLogin(id);
        if (!mounted) return;
        if (res.status == 'completed') {
          _pollTimer?.cancel();
          _sessionId = null; // Prevent cancel on close
          await widget.controller.refreshAll(silent: true);
          if (!mounted) return;
          Navigator.of(context).pop();
          showFlushToast(context, '授权成功');
        } else if (res.status == 'error') {
          _pollTimer?.cancel();
          _sessionId = null;
          setState(() {
            _hasError = true;
            _authUrl = null;
            _statusHint = (res.failReason?.isNotEmpty ?? false)
                ? res.failReason
                : '二维码已失效';
          });
        } else if (res.status == 'scan' &&
            (res.message?.contains('已扫码') ?? false)) {
          setState(() => _statusHint = res.message);
        }
      } catch (_) {}
    });
  }

  Future<void> _launchOneTapBiliApp() async {
    final url = await _ensureAuthSession();
    if (url == null || url.isEmpty) return;

    final biliScheme = Uri.parse(
      'bilibili://browser/?url=${Uri.encodeComponent(url)}',
    );
    var launched = false;
    try {
      // Launch directly without gating on canLaunchUrl, which often returns
      // false on Android 11+ ROMs even when Bilibili is installed.
      launched = await launchUrl(
        biliScheme,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (mounted) {
      setState(() {
        _statusHint = launched ? '在 B站确认后返回即可' : '未能唤起 B站，请扫码确认';
        if (!launched) _qrMode = true;
      });
    }
  }

  Future<void> _switchToQr() async {
    setState(() => _qrMode = true);
    await _ensureAuthSession();
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final now = DateTime.now();
    final PlatformUser? primaryUser = widget.controller.biliUsers.isNotEmpty
        ? widget.controller.biliUsers.first
        : null;
    final remDays = primaryUser?.remainingDays(now);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '哔哩哔哩投稿账号',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: t.ink1,
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Text(
                '关闭',
                style: TextStyle(fontSize: 12.5, color: t.ink3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Current Bilibili Account Flush Row
        Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.line, width: 1)),
          ),
          child: Row(
            children: [
              const BareDuotoneIcon(BareIconKind.tvBili, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primaryUser?.name ?? '尚未绑定 B站账号',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: t.ink1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      primaryUser != null ? 'UID ${primaryUser.uid}' : '未授权',
                      style: numStyle(TextStyle(fontSize: 11.5, color: t.ink3)),
                    ),
                  ],
                ),
              ),
              Text(
                primaryUser == null
                    ? '未登录'
                    : (remDays != null
                          ? '有效 ${remDays.clamp(0, 365)} 天'
                          : '有效'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: primaryUser == null
                      ? t.ink3
                      : ((remDays ?? 30) <= 5 ? t.amber : t.emerald),
                ),
              ),
            ],
          ),
        ),

        if (_qrMode) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Column(
                children: [
                  Container(
                    width: 148,
                    height: 148,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: t.canvas,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.lineStrong),
                    ),
                    alignment: Alignment.center,
                    child: (_authUrl != null && _authUrl!.isNotEmpty)
                        ? QrImageView(
                            data: _authUrl!,
                            size: 126,
                            backgroundColor: Colors.white,
                          )
                        : (_hasError
                              ? Text(
                                  '已失效',
                                  style: TextStyle(fontSize: 12, color: t.ink3),
                                )
                              : SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: t.navActive,
                                  ),
                                )),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _statusHint ?? '用 B站 App 扫码',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: _hasError ? t.red : t.ink2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          FlushTwoActionRow(
            leftLabel: '刷新二维码',
            leftColor: t.ink2,
            onLeftTap: _starting ? null : () => _ensureAuthSession(reset: true),
            rightLabel: '本机授权',
            onRightTap: () => setState(() => _qrMode = false),
            topBorder: true,
            bottomBorder: false,
            verticalPadding: 14,
            busySide: _starting ? 0 : null,
          ),
        ] else ...[
          if (_statusHint != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                _statusHint!,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: t.navActive,
                ),
              ),
            )
          else
            const SizedBox(height: 8),
          // Pure-text 2-action hairline bar (ZERO capsule buttons, ZERO decorative symbols!)
          FlushTwoActionRow(
            leftLabel: '二维码扫码',
            onLeftTap: _switchToQr,
            rightLabel: '本机 App 续期',
            onRightTap: _launchOneTapBiliApp,
            topBorder: true,
            bottomBorder: false,
            verticalPadding: 14,
            busySide: _starting ? 1 : null,
          ),
        ],
      ],
    );
  }
}
