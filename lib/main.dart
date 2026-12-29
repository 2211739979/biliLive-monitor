import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/baolive_models.dart';
import 'screens/home_screen.dart';
import 'screens/files_screen.dart';
import 'screens/login_screen.dart';
import 'screens/mine_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/room_detail_screen.dart';
import 'screens/rooms_screen.dart';
import 'screens/quick_add_sheet.dart';
import 'screens/update_sheet.dart';
import 'services/baolive_controller.dart';
import 'theme/flush_theme.dart';
import 'widgets/bare_icons.dart';
import 'widgets/coach_tour.dart';
import 'widgets/flush_primitives.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = BaoLiveController()..init();
  runApp(BaoLiveApp(controller: controller));
}

class BaoLiveApp extends StatelessWidget {
  const BaoLiveApp({super.key, required this.controller});

  final BaoLiveController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tokens = BaoTokens.ofPalette(controller.palette);
        return MaterialApp(
          title: 'biliLive 监控',
          debugShowCheckedModeBanner: false,
          theme: tokens.toThemeData(),
          darkTheme: BaoTokens.dark.toThemeData(),
          themeMode: controller.appearance.toThemeMode(),
          home: BaoLiveRootShell(controller: controller),
        );
      },
    );
  }
}

class BaoLiveRootShell extends StatefulWidget {
  const BaoLiveRootShell({super.key, required this.controller});

  final BaoLiveController controller;

  @override
  State<BaoLiveRootShell> createState() => _BaoLiveRootShellState();
}

class _BaoLiveRootShellState extends State<BaoLiveRootShell>
    with WidgetsBindingObserver {
  bool _switchingServer = false;
  bool _quickAddDialogShowing = false;
  bool _updateDialogShowing = false;
  String? _autoPromptedVersion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_onControllerEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onControllerEvent());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerEvent);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.controller.isAuthenticated) return;
    if (state == AppLifecycleState.resumed) {
      widget.controller.setAppForeground(true);
      widget.controller.refreshAll(silent: true);
      // Sense clipboard for copied live stream links automatically on resume
      widget.controller.checkClipboardForLiveUrl();
      widget.controller.checkAppUpdateIfStale();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      widget.controller.setAppForeground(false);
    }
  }

  void _onControllerEvent() {
    if (!mounted || !widget.controller.isAuthenticated) return;

    // 1. Handle OS Share / Clipboard auto-detected live room URL
    final pendingUrl = widget.controller.pendingQuickAddUrl;
    if (pendingUrl != null && !_quickAddDialogShowing) {
      final url = widget.controller.consumePendingQuickAddUrl();
      if (url != null) {
        _quickAddDialogShowing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await openQuickAddSheet(
            context: context,
            controller: widget.controller,
            initialUrl: url,
          );
          _quickAddDialogShowing = false;
        });
      }
    }

    // 2. Handle Notification tap deep-link to Room Detail
    final routeRoomId = widget.controller.pendingRouteRoomId;
    if (routeRoomId != null) {
      final targetId = widget.controller.consumePendingRouteRoomId();
      if (targetId != null) {
        final match = widget.controller.recorders
            .where((r) => r.id == targetId)
            .toList();
        if (match.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openRoomDetail(match.first);
          });
        }
      }
    }

    // 3. Auto-prompt when a newer app release is detected (after onboarding,
    //    never over another modal, and once per version unless manually checked).
    _maybePromptUpdate();
  }

  void _maybePromptUpdate() {
    if (!mounted || _switchingServer) return;
    final c = widget.controller;
    if (!c.isAuthenticated || !c.onboardingSeen) return;
    if (_quickAddDialogShowing || _updateDialogShowing) return;

    final rel = c.pendingUpdatePrompt;
    if (rel == null || _autoPromptedVersion == rel.version) return;

    _autoPromptedVersion = rel.version;
    _updateDialogShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          !widget.controller.isAuthenticated ||
          _switchingServer ||
          !widget.controller.onboardingSeen) {
        _updateDialogShowing = false;
        _autoPromptedVersion = null;
        return;
      }
      await openUpdateSheet(
        context: context,
        controller: widget.controller,
        preloaded: rel,
        isAutoPrompt: true,
      );
      _updateDialogShowing = false;
    });
  }

  void _openRoomDetail(RecorderItem room) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            RoomDetailScreen(controller: widget.controller, initialRoom: room),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final t = BaoTokens.of(context);

    if (c.isBooting) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: t.systemOverlayStyle,
        child: Scaffold(
          backgroundColor: t.canvas,
          body: const SizedBox.expand(),
        ),
      );
    }

    if (!c.isAuthenticated || _switchingServer) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: t.systemOverlayStyle,
        child: LoginScreen(
          controller: c,
          isSwitching: _switchingServer && c.isAuthenticated,
          onCancelSwitch: () {
            if (mounted) setState(() => _switchingServer = false);
          },
        ),
      );
    }

    final body = IndexedStack(
      index: c.currentTab.clamp(0, 4),
      children: [
        HomeScreen(controller: c, onOpenRoom: _openRoomDetail),
        RoomsScreen(controller: c, onOpenRoom: _openRoomDetail),
        QueueScreen(controller: c),
        FilesScreen(controller: c, active: c.currentTab == 3),
        MineScreen(
          controller: c,
          onOpenServerSwitch: () => setState(() => _switchingServer = true),
        ),
      ],
    );

    // Wait for the first data load so the tour points at real rooms, even on
    // a slow remote server.
    final showTour = !c.onboardingSeen && c.currentTab == 0 && c.hasLoadedOnce;

    final scaffold = Scaffold(
      backgroundColor: t.canvas,
      body: body,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: t.canvas,
          border: c.currentTab == 3
              ? null
              : Border(top: BorderSide(color: t.line, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                _BottomNavCell(
                  label: '首页',
                  active: c.currentTab == 0,
                  icon: BareIconKind.tabHome,
                  activeIcon: BareIconKind.tabHomeActive,
                  showAlertDot: false,
                  onTap: () => c.setTab(0),
                ),
                _BottomNavCell(
                  key: TourTargets.roomsTab,
                  label: '录制',
                  active: c.currentTab == 1,
                  icon: BareIconKind.tabRooms,
                  activeIcon: BareIconKind.tabRoomsActive,
                  showAlertDot: false,
                  onTap: () => c.setTab(1),
                ),
                _BottomNavCell(
                  key: TourTargets.queueTab,
                  label: '队列',
                  active: c.currentTab == 2,
                  icon: BareIconKind.tabQueue,
                  activeIcon: BareIconKind.tabQueueActive,
                  showAlertDot: c.hasQueueError,
                  onTap: () => c.setTab(2),
                ),
                _BottomNavCell(
                  label: '文件',
                  active: c.currentTab == 3,
                  icon: BareIconKind.tabFiles,
                  activeIcon: BareIconKind.tabFilesActive,
                  showAlertDot: false,
                  onTap: () => c.setTab(3),
                ),
                _BottomNavCell(
                  key: TourTargets.mineTab,
                  label: '我的',
                  active: c.currentTab == 4,
                  icon: BareIconKind.tabMine,
                  activeIcon: BareIconKind.tabMineActive,
                  showAlertDot: c.hasAccountWarning || c.hasAppUpdate,
                  onTap: () => c.setTab(4),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final Widget root = showTour
        ? Stack(
            children: [
              scaffold,
              CoachTour(
                key: ValueKey('tour-${c.tourRun}'),
                steps: kHomeTourSteps,
                startDelay: const Duration(milliseconds: 400),
                onFinish: c.markOnboardingSeen,
              ),
            ],
          )
        : scaffold;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t.systemOverlayStyle,
      child: root,
    );
  }
}

class _BottomNavCell extends StatelessWidget {
  const _BottomNavCell({
    super.key,
    required this.label,
    required this.active,
    required this.icon,
    required this.activeIcon,
    required this.showAlertDot,
    required this.onTap,
  });

  final String label;
  final bool active;
  final BareIconKind icon;
  final BareIconKind activeIcon;
  final bool showAlertDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final color = active ? t.navActive : t.ink3;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BareDuotoneIcon(
                  active ? activeIcon : icon,
                  size: 20,
                  primaryOverride: color,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: color,
                  ),
                ),
              ],
            ),
            if (showAlertDot)
              Positioned(
                top: 8,
                right: 30,
                child: StatusDot(color: t.red, size: 5.5),
              ),
          ],
        ),
      ),
    );
  }
}
