import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../services/baolive_controller.dart';
import '../services/update_service.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';
import 'bili_auth_sheet.dart';
import 'update_sheet.dart';

/// 1:1 Pure-White Flush Mine Screen (`④ 我的`).
/// - Storage metric directly flush on `#FFFFFF` + 6px dual-color bar.
/// - Bare duotone line icon rows (`哔哩哔哩账号`, `斗鱼直播账号`, `录制与上传异常提醒`, `磁盘空间不足提醒`, `服务器与密钥`).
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

    final freeGbText =
        disk != null ? disk.freeGb.toStringAsFixed(1) : '--';
    final totalGbText =
        disk != null ? '${disk.totalGb.round()} GB' : '-- GB';
    final estHours = disk?.estimatedRecordHours ?? 0;
    final usedFrac = disk?.usedFraction ?? 0.0;
    final reclaimBytes = controller.reclaimableBytes;
    final reclaimFrac = (disk != null && disk.totalBytes > 0)
        ? (reclaimBytes / disk.totalBytes).clamp(0.0, 0.35)
        : 0.0;

    final biliUser =
        controller.biliUsers.isNotEmpty ? controller.biliUsers.first : null;
    final biliDays = biliUser?.remainingDays(now);
    final biliExpiring = biliUser?.isExpiringSoon(now) ?? false;

    final douyuUser =
        controller.douyuUsers.isNotEmpty ? controller.douyuUsers.first : null;
    final douyuDays = douyuUser?.remainingDays(now);
    final douyuExpiring = douyuUser?.isExpiringSoon(now) ?? false;

    final verLabel = controller.serverVersion.isNotEmpty
        ? '● v${controller.serverVersion} 已连接 ›'
        : '● 已连接 ›';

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
                    child: Text(
                      verLabel,
                      style: numStyle(
                        TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: t.emerald,
                        ),
                      ),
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
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    // Storage Metric Directly on #FFFFFF (ZERO gray card!)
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
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: t.ink2,
                                ),
                              ),
                              GestureDetector(
                                onTap: () async {
                                  final msg =
                                      await controller.cleanCompletedOutputs();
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
                                  TextStyle(
                                    fontSize: 13,
                                    color: t.ink3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ThinProgressBar(
                            progress:
                                (usedFrac - reclaimFrac).clamp(0.0, 1.0),
                            color: t.blue,
                            secondaryFraction: reclaimFrac,
                            secondaryColor: t.amber,
                            height: 6,
                          ),
                        ],
                      ),
                    ),

                    // Bare Duotone Account & Settings Rows Directly on #FFFFFF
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
                              ? t.blue
                              : (biliExpiring ? t.amber : t.emerald),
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
                      trailing: Text(
                        douyuUser == null
                            ? '未绑定'
                            : (douyuDays != null
                                ? (douyuExpiring
                                    ? '剩 ${douyuDays.clamp(0, 99)} 天 · 续期 ›'
                                    : '有效 $douyuDays 天')
                                : douyuUser.name),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: douyuUser == null
                              ? t.ink3
                              : (douyuExpiring ? t.amber : t.emerald),
                        ),
                      ),
                      onTap: () async {
                        if (douyuUser != null) {
                          try {
                            await controller.api
                                .refreshDouyuUser(douyuUser.uid);
                            await controller.refreshAll(silent: true);
                            if (context.mounted) {
                              showFlushToast(context, '斗鱼账号登录态已刷新');
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showFlushToast(context, e.toString());
                            }
                          }
                        } else {
                          showFlushToast(context, '当前未绑定斗鱼账号');
                        }
                      },
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.bell,
                      title: '录制与上传异常提醒',
                      trailing: FlushSwitch(
                        value: controller.alertNotifyEnabled,
                      ),
                      onTap: () => controller.setAlertNotify(
                        !controller.alertNotifyEnabled,
                      ),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.disk,
                      title: '磁盘空间不足提醒',
                      trailing: FlushSwitch(
                        value: controller.diskNotifyEnabled,
                      ),
                      onTap: () => controller.setDiskNotify(
                        !controller.diskNotifyEnabled,
                      ),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.update,
                      title: '检查更新',
                      trailing: Text(
                        controller.availableUpdate != null
                            ? '新版本 v${controller.availableUpdate!.version} ›'
                            : 'v$kAppVersion ›',
                        style: numStyle(
                          TextStyle(
                            fontSize: 12.5,
                            fontWeight: controller.availableUpdate != null
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: controller.availableUpdate != null
                                ? t.orange
                                : t.ink3,
                          ),
                        ),
                      ),
                      onTap: () => openUpdateSheet(
                        context: context,
                        controller: controller,
                      ),
                    ),

                    _MineFlushRow(
                      icon: BareIconKind.server,
                      title: '服务器与密钥',
                      hasBorder: false,
                      trailing: Text(
                        '切换 / 退出 ›',
                        style: TextStyle(
                          fontSize: 12,
                          color: t.ink3,
                        ),
                      ),
                      onTap: onOpenServerSwitch,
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
        padding: const EdgeInsets.symmetric(vertical: 16),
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
