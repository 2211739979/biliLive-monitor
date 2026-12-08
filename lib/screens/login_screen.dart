import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/baolive_controller.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';

/// 1:1 Finalized Pure-White Flush Login Screen (`连接服务器`).
/// - Zero gray input boxes, zero cards, zero capsule buttons, zero decorative symbols on actions.
/// - Compatible with any self-hosted `biliLive-tools` server (`:18010`).
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.controller,
    this.isSwitching = false,
    this.onCancelSwitch,
  });

  final BaoLiveController controller;
  final bool isSwitching;
  final VoidCallback? onCancelSwitch;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _keyCtrl;
  bool _showKey = false;
  int? _busySide; // 0 = 联通测试, 1 = 确认连接
  String _tipText = '默认端口为 18010（若未填 http:// 将自动补全）';
  _TipKind _tipKind = _TipKind.idle;

  @override
  void initState() {
    super.initState();
    _hostCtrl = TextEditingController(text: widget.controller.serverHost);
    _keyCtrl = TextEditingController(text: widget.controller.savedPasskey);
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleTest() async {
    FocusScope.of(context).unfocus();
    setState(() => _busySide = 0);
    try {
      final res = await widget.controller.testServer(
        host: _hostCtrl.text,
        key: _keyCtrl.text,
      );
      if (!mounted) return;
      _hostCtrl.text = res.normalizedHost;
      setState(() {
        _tipKind = _TipKind.ok;
        _tipText = '联通成功 · 服务端版本 v${res.version} (${res.latencyMs}ms)';
      });
    } on ApiAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _tipKind = _TipKind.error;
        _tipText = e.message;
      });
    } on ApiEndpointException catch (e) {
      if (!mounted) return;
      setState(() {
        _tipKind = _TipKind.error;
        _tipText = e.message;
      });
    } finally {
      if (mounted) setState(() => _busySide = null);
    }
  }

  Future<void> _handleConfirm() async {
    FocusScope.of(context).unfocus();
    setState(() => _busySide = 1);
    try {
      final res = await widget.controller.connectAndLogin(
        host: _hostCtrl.text,
        key: _keyCtrl.text,
      );
      if (!mounted) return;
      showFlushToast(context, '已连接 v${res.version}');
      widget.onCancelSwitch?.call();
    } on ApiAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _tipKind = _TipKind.error;
        _tipText = e.message;
      });
    } on ApiEndpointException catch (e) {
      if (!mounted) return;
      setState(() {
        _tipKind = _TipKind.error;
        _tipText = e.message;
      });
    } finally {
      if (mounted) setState(() => _busySide = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final tipColor = switch (_tipKind) {
      _TipKind.ok => t.emerald,
      _TipKind.error => t.red,
      _TipKind.idle => t.ink3,
    };

    return Scaffold(
      backgroundColor: t.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(26, 16, 26, 22),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 38).clamp(0, 9999),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.isSwitching)
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: widget.onCancelSwitch,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                '返回',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: t.ink2,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 18),

                      const BareDuotoneIcon(BareIconKind.brandMark, size: 36),
                      const SizedBox(height: 16),
                      Text(
                        '连接服务器',
                        style: TextStyle(
                          fontSize: 22.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: t.ink1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '填写自建 biliLive-tools 服务器地址与密钥即可登录',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: t.ink3,
                        ),
                      ),

                      const SizedBox(height: 32),

                      FlushUnderlineField(
                        label: '服务器地址',
                        controller: _hostCtrl,
                        hintText: '如 http://127.0.0.1:18010',
                        keyboardType: TextInputType.url,
                        leading: const BareDuotoneIcon(
                          BareIconKind.server,
                          size: 18,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FlushUnderlineField(
                        label: '密钥',
                        controller: _keyCtrl,
                        hintText: '请输入服务器密钥',
                        obscureText: !_showKey,
                        onSubmitted: (_) => _handleConfirm(),
                        leading: const BareDuotoneIcon(
                          BareIconKind.key,
                          size: 18,
                        ),
                        trailing: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _showKey = !_showKey),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              _showKey
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 17,
                              color: t.ink3,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Pure-text 2-action hairline bar (ZERO capsule buttons, ZERO extra symbols!)
                      FlushTwoActionRow(
                        leftLabel: '联通测试',
                        onLeftTap: _handleTest,
                        rightLabel: '确认连接',
                        onRightTap: _handleConfirm,
                        topBorder: true,
                        bottomBorder: true,
                        verticalPadding: 16,
                        busySide: _busySide,
                      ),

                      const SizedBox(height: 13),
                      Center(
                        child: Text(
                          _tipText,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: _tipKind == _TipKind.idle
                                ? FontWeight.w400
                                : FontWeight.w600,
                            color: tipColor,
                          ),
                        ),
                      ),

                      const Spacer(),
                      const SizedBox(height: 28),

                      if (widget.isSwitching && widget.controller.isAuthenticated)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Center(
                            child: GestureDetector(
                              onTap: () async {
                                await widget.controller.logout();
                                widget.onCancelSwitch?.call();
                              },
                              child: Text(
                                '退出当前服务器登录',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.red,
                                ),
                              ),
                            ),
                          ),
                        ),

                      Center(
                        child: Text(
                          '服务器地址与密钥仅保存在手机本地\n登录态失效时将自动退回此页',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.6,
                            color: t.ink3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

enum _TipKind { idle, ok, error }
