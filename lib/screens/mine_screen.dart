import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../services/update_service.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';
import 'bili_auth_sheet.dart';
import 'douyu_auth_sheet.dart';
import 'update_sheet.dart';

/// 1:1 Pure-White Flush Mine / Settings Screen (`④ 我的`).
/// Clean 3-section hierarchy on unbroken `#FFFFFF` canvas (zero gray cards):
/// Top: Storage metric & bar
/// 1. 连接与账号 (Server & Passkey, Bilibili, Douyu)
/// 2. 偏好与提醒 (Palette, Rooms Default View, Notifications Sheet, Haptic Feedback)
/// 3. 关于与版本 (About biliLive-monitor, Current Version / In-app Update)
class MineScreen extends StatelessWidget {
  const MineScreen({
    super.key,
    required this.controller,
    required this.onOpenServerSwitch,
  });

  final BaoLiveController controller;
  final VoidCallback onOpenServerSwitch;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final now = DateTime.now();
    final disk = controller.diskSpace;

    final freeGbText = disk != null ? disk.freeGb.toStringAsFixed(1) : '--';
    final totalGbText = disk != null ? '${disk.totalGb.round()} GB' : '-- GB';
    final estHours = disk?.estimatedRecordHours ?? 0;
    final usedFrac = disk?.usedFraction ?? 0.0;
    final reclaimBytes = controller.reclaimableBytes;
    final reclaimFrac = (disk != null && disk.totalBytes > 0)
        ? (reclaimBytes / disk.totalBytes).clamp(0.0, 0.35)
        : 0.0;

    final biliUser = controller.biliUsers.isNotEmpty
        ? controller.biliUsers.first
        : null;
    final biliDays = biliUser?.remainingDays(now);
    final biliExpiring = biliUser?.isExpiringSoon(now) ?? false;

    final douyuUser = controller.douyuUsers.isNotEmpty
        ? controller.douyuUsers.first
        : null;
    final douyuDays = douyuUser?.remainingDays(now);
    final douyuExpiring = douyuUser?.isExpiringSoon(now) ?? false;

    final isOnline = controller.serverOnline;
    final verLabel = !isOnline
        ? '连接断开'
        : (controller.serverVersion.isNotEmpty
              ? 'v${controller.serverVersion} 在线'
              : '已连接');
    final serverStatusText = !isOnline
        ? '离线 ›'
        : (controller.latencyMs > 0
              ? '在线 · ${controller.latencyMs}ms ›'
              : '已连接 ›');
    final serverStatusColor = isOnline ? t.emerald : t.red;

    final notifyOnCount =
        (controller.liveNotifyEnabled ? 1 : 0) +
        (controller.alertNotifyEnabled ? 1 : 0) +
        (controller.diskNotifyEnabled ? 1 : 0);
    final notifySummary = switch (notifyOnCount) {
      3 => '已开启 ›',
      0 => '已关闭 ›',
      1 =>
        controller.liveNotifyEnabled
            ? '仅开播 ›'
            : (controller.alertNotifyEnabled ? '仅异常 ›' : '仅磁盘 ›'),
      _ => '已开 $notifyOnCount 项 ›',
    };

    final hasUpdate = controller.availableUpdate != null;

    return ColoredBox(
      color: t.canvas,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '我的',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: t.ink1,
                    ),
                  ),
                  GestureDetector(
                    onTap: onOpenServerSwitch,
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusDot(color: serverStatusColor, size: 6.5),
                        const SizedBox(width: 6),
                        Text(
                          verLabel,
                          style: numStyle(
                            TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: serverStatusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                color: t.navActive,
                backgroundColor: t.canvas,
                onRefresh: () => controller.refreshAll(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    // Top Asset: Storage Metric Directly Flush on #FFFFFF
                    Container(
                      padding: const EdgeInsets.only(bottom: 22),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: t.line, width: 1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                disk != null
                                    ? '可用存储 (约可录 $estHours 小时)'
                                    : '可用存储',
                                style: TextStyle(fontSize: 12.5, color: t.ink2),
                              ),
                              GestureDetector(
                                onTap: () async {
                                  controller.triggerHaptic();
                                  final msg = await controller
                                      .cleanCompletedOutputs();
                                  if (context.mounted) {
                                    showFlushToast(context, msg);
                                  }
                                },
                                child: Text(
                                  reclaimBytes > 0
                                      ? '释放 ${formatBytes(reclaimBytes)} ›'
                                      : '清理缓存 ›',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: t.blue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                freeGbText,
                                style: numStyle(
                                  TextStyle(
                                    fontSize: 28,
                                    height: 1,
                                    fontWeight: FontWeight.w700,
                                    color: t.ink1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'GB / $totalGbText',
                                style: numStyle(
                                  TextStyle(fontSize: 13, color: t.ink3),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ThinProgressBar(
                            progress: (usedFrac - reclaimFrac).clamp(0.0, 1.0),
                            color: t.blue,
                            secondaryFraction: reclaimFrac,
                            secondaryColor: t.amber,
                            height: 6,
                          ),
                        ],
                      ),
                    ),

                    // Section 1: Connection & Accounts
                    const _FlushSectionTitle('连接与账号'),

                    _MineFlushRow(
                      icon: BareIconKind.server,
                      title: '服务器',
                      trailing: Text(
                        serverStatusText,
                        style: numStyle(
                          TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: (t.isDark && isOnline)
                                ? t.ink2
                                : serverStatusColor,
                          ),
                        ),
                      ),
                      onTap: onOpenServerSwitch,
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.tvBili,
                      title: '哔哩哔哩账号',
                      trailing: Text(
                        biliUser == null
                            ? '去绑定 ›'
                            : (biliDays != null
                                  ? (biliExpiring
                                        ? '剩 ${biliDays.clamp(0, 99)} 天 · 续期 ›'
                                        : '有效 $biliDays 天 ›')
                                  : '${biliUser.name} ›'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: biliUser == null
                              ? (t.isDark ? t.ink3 : t.blue)
                              : (biliExpiring
                                    ? t.amber
                                    : (t.isDark ? t.ink2 : t.emerald)),
                        ),
                      ),
                      onTap: () => openBiliAuthSheet(
                        context: context,
                        controller: controller,
                      ),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.accDouyu,
                      title: '斗鱼直播账号',
                      hasBorder: false,
                      trailing: Text(
                        douyuUser == null
                            ? '未绑定 ›'
                            : (douyuDays != null
                                  ? (douyuExpiring
                                        ? '剩 ${douyuDays.clamp(0, 99)} 天 · 续期 ›'
                                        : '有效 $douyuDays 天 ›')
                                  : '${douyuUser.name} ›'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: douyuUser == null
                              ? (t.isDark ? t.ink3 : t.blue)
                              : (douyuExpiring
                                    ? t.amber
                                    : (t.isDark ? t.ink2 : t.emerald)),
                        ),
                      ),
                      onTap: () => openDouyuAuthSheet(
                        context: context,
                        controller: controller,
                      ),
                    ),

                    // Section 2: Preferences & Alerts
                    const _FlushSectionTitle('偏好与提醒'),

                    _MineFlushRow(
                      icon: BareIconKind.appearance,
                      title: '外观',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (
                            var i = 0;
                            i < BaoAppearanceMode.values.length;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: 14),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => controller.setAppearance(
                                BaoAppearanceMode.values[i],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  BaoAppearanceMode.values[i].label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight:
                                        controller.appearance ==
                                            BaoAppearanceMode.values[i]
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color:
                                        controller.appearance ==
                                            BaoAppearanceMode.values[i]
                                        ? (t.isDark ? t.ink1 : t.navActive)
                                        : t.ink3,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      onTap: () {
                        final vals = BaoAppearanceMode.values;
                        final next =
                            vals[(controller.appearance.index + 1) %
                                vals.length];
                        controller.setAppearance(next);
                      },
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.palette,
                      title: '主题配色',
                      trailing: Text(
                        '${controller.palette.label} ›',
                        style: TextStyle(fontSize: 12.5, color: t.ink2),
                      ),
                      onTap: () => _openPaletteSheet(context),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.layoutView,
                      title: '录制页视图',
                      trailing: Text(
                        controller.roomsGridMode ? '2 列宫格 ›' : '渐隐长条 ›',
                        style: TextStyle(fontSize: 12.5, color: t.ink2),
                      ),
                      onTap: () => _openRoomsViewSheet(context),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.bell,
                      title: '通知提醒',
                      trailing: Text(
                        notifySummary,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: notifyOnCount > 0 ? t.ink2 : t.ink3,
                        ),
                      ),
                      onTap: () => _openNotifySheet(context),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.haptic,
                      title: '触感反馈',
                      hasBorder: false,
                      trailing: FlushSwitch(value: controller.hapticsEnabled),
                      onTap: () => controller.setHapticsEnabled(
                        !controller.hapticsEnabled,
                      ),
                    ),

                    // Section 3: About & Version
                    const _FlushSectionTitle('关于与版本'),

                    _MineFlushRow(
                      icon: BareIconKind.tutorial,
                      title: '使用教程',
                      trailing: Text(
                        '›',
                        style: TextStyle(fontSize: 13, color: t.ink3),
                      ),
                      onTap: controller.replayTutorial,
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.info,
                      title: '关于 biliLive-monitor',
                      trailing: Text(
                        'GitHub ›',
                        style: TextStyle(fontSize: 12.5, color: t.ink3),
                      ),
                      onTap: () => _openAboutSheet(context),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.versionTag,
                      title: '当前版本',
                      hasBorder: false,
                      trailing: Text(
                        hasUpdate
                            ? '新版本 v${controller.availableUpdate!.version} ›'
                            : '$kAppVersion ($kAppBuildNumber) ›',
                        style: numStyle(
                          TextStyle(
                            fontSize: 12.5,
                            fontWeight: hasUpdate
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: hasUpdate ? t.orange : t.ink3,
                          ),
                        ),
                      ),
                      onTap: () => openUpdateSheet(
                        context: context,
                        controller: controller,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openPaletteSheet(BuildContext context) {
    showFlushBottomSheet(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final t = BaoTokens.of(context);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '主题配色',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),

              const SizedBox(height: 12),
              for (var i = 0; i < BaoPaletteId.values.length; i++)
                _SheetOptionRow(
                  label: BaoPaletteId.values[i].label,
                  selected: controller.palette == BaoPaletteId.values[i],
                  swatchColor: BaoTokens.ofPalette(
                    BaoPaletteId.values[i],
                  ).headBg,
                  hasBorder: i < BaoPaletteId.values.length - 1,
                  onTap: () {
                    controller.setPalette(BaoPaletteId.values[i]);
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  void _openRoomsViewSheet(BuildContext context) {
    showFlushBottomSheet(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final t = BaoTokens.of(context);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '录制页默认视图',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),

              const SizedBox(height: 12),
              _SheetOptionRow(
                label: '渐隐长条',

                selected: !controller.roomsGridMode,
                hasBorder: true,
                onTap: () {
                  controller.setRoomsGridMode(false);
                  Navigator.of(ctx).pop();
                },
              ),
              _SheetOptionRow(
                label: '2 列宫格',

                selected: controller.roomsGridMode,
                hasBorder: false,
                onTap: () {
                  controller.setRoomsGridMode(true);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _openNotifySheet(BuildContext context) {
    showFlushBottomSheet(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final t = BaoTokens.of(context);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '通知提醒',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),

              const SizedBox(height: 10),
              _MineFlushRow(
                icon: BareIconKind.tabRooms,
                title: '主播开播提醒',
                trailing: FlushSwitch(value: controller.liveNotifyEnabled),
                onTap: () {
                  controller.triggerHaptic();
                  controller.setLiveNotify(!controller.liveNotifyEnabled);
                },
              ),
              _MineFlushRow(
                icon: BareIconKind.bell,
                title: '录制与上传异常提醒',
                trailing: FlushSwitch(value: controller.alertNotifyEnabled),
                onTap: () {
                  controller.triggerHaptic();
                  controller.setAlertNotify(!controller.alertNotifyEnabled);
                },
              ),
              _MineFlushRow(
                icon: BareIconKind.disk,
                title: '磁盘空间不足提醒',
                hasBorder: false,
                trailing: FlushSwitch(value: controller.diskNotifyEnabled),
                onTap: () {
                  controller.triggerHaptic();
                  controller.setDiskNotify(!controller.diskNotifyEnabled);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _openAboutSheet(BuildContext context) {
    showFlushBottomSheet(
      context: context,
      builder: (ctx) {
        final t = BaoTokens.of(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const BareDuotoneIcon(BareIconKind.brandMark, size: 28),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'biliLive-monitor',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: t.ink1,
                      ),
                    ),
                    Text(
                      'v$kAppVersion ($kAppBuildNumber)',
                      style: numStyle(TextStyle(fontSize: 12, color: t.ink3)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'biliLive-tools 手机端',
              style: TextStyle(fontSize: 13, height: 1.6, color: t.ink2),
            ),
            const SizedBox(height: 10),
            Text(
              '服务端 renmu123/biliLive-tools',
              style: TextStyle(fontSize: 12, color: t.ink3),
            ),
            const SizedBox(height: 16),
            FlushTwoActionRow(
              leftLabel: '关闭',
              leftColor: t.ink2,
              onLeftTap: () => Navigator.of(ctx).pop(),
              rightLabel: 'GitHub',
              rightColor: t.blue,
              onRightTap: () async {
                Navigator.of(ctx).pop();
                await launchUrl(
                  Uri.parse('https://github.com/$kUpdateRepo'),
                  mode: LaunchMode.externalApplication,
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _FlushSectionTitle extends StatelessWidget {
  const _FlushSectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: t.ink3,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _SheetOptionRow extends StatelessWidget {
  const _SheetOptionRow({
    required this.label,
    required this.selected,
    required this.hasBorder,
    required this.onTap,
    this.swatchColor,
  });

  final String label;
  final bool selected;
  final bool hasBorder;
  final Color? swatchColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: hasBorder
                ? BorderSide(color: t.line, width: 1)
                : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            if (swatchColor != null) ...[
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: swatchColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.line, width: 1),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? t.blue : t.ink1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MineFlushRow extends StatelessWidget {
  const _MineFlushRow({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.hasBorder = true,
  });

  final BareIconKind icon;
  final String title;
  final Widget trailing;
  final VoidCallback onTap;
  final bool hasBorder;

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
          children: [
            BareDuotoneIcon(icon, size: 19),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: t.ink1,
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
