import 'dart:async';

import 'package:baolive_mobile/main.dart';
import 'package:baolive_mobile/models/baolive_models.dart';
import 'package:flutter/services.dart';
import 'package:baolive_mobile/models/server_files.dart';
import 'package:baolive_mobile/screens/files_screen.dart';
import 'package:baolive_mobile/services/api_client.dart';
import 'package:baolive_mobile/services/baolive_controller.dart';
import 'package:baolive_mobile/theme/flush_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFilesApi extends BaoLiveApiClient {
  int calls = 0;
  final paths = <String?>[];
  final deleted = <String>[];
  final downloads = <String>[];
  String? failDelete;
  Completer<ServerFileListing>? delayedListing;
  List<QueueTaskItem> activeTasks = [];

  @override
  Future<List<RecorderItem>> getRecorders({bool fetchLiveInfo = false}) async =>
      [];
  @override
  Future<List<QueueTaskItem>> getTasks({bool strictResponse = false}) async =>
      activeTasks;
  @override
  Future<void> deleteFile(String path) async {
    if (path == failDelete) throw const ApiEndpointException('failed');
    deleted.add(path);
  }

  @override
  Future<Uri> createFileDownload(String path) async {
    downloads.add(path);
    return Uri.parse('https://example.invalid/assets/download/test');
  }

  @override
  Future<ServerFileListing> listFiles([String? path]) async {
    calls++;
    paths.add(path);
    if (delayedListing != null) return delayedListing!.future;
    return ServerFileListing(
      rootPath: '/record',
      currentPath: path ?? '/record',
      parentPath: path == null || path == '/record' ? null : '/record',
      deleteEnabled: true,
      files: const [
        ServerFile(
          name: '主播目录',
          path: '/record/主播目录',
          isDirectory: true,
          mtimeMs: 0,
        ),
        ServerFile(
          name: '回放.mp4',
          path: '/record/a.mp4',
          isDirectory: false,
          fileKind: 'video',
          mtimeMs: 0,
          size: 8000000000,
          canDelete: true,
        ),
        ServerFile(
          name: '只读弹幕.xml',
          path: '/record/a.xml',
          isDirectory: false,
          fileKind: 'danmaku',
          mtimeMs: 0,
          size: 1234,
          canDelete: false,
        ),
      ],
    );
  }
}

void main() {
  late FakeFilesApi api;
  late BaoLiveController controller;
  setUp(() {
    api = FakeFilesApi()
      ..configure(baseUrl: 'https://example.invalid', passkey: 'test-key');
    controller = BaoLiveController(apiClient: api)
      ..debugSeed(recorders: [], onboardingSeen: true);
  });
  tearDown(() => controller.dispose());

  Future<void> mount(
    WidgetTester tester, {
    bool active = true,
    bool dark = false,
  }) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: (dark ? BaoTokens.dark : BaoTokens.cloud).toThemeData(),
        home: Scaffold(
          body: FilesScreen(controller: controller, active: active),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('only loads files on demand, not controller clock updates', (
    tester,
  ) async {
    await mount(tester, active: false);
    expect(api.calls, 0);
    await mount(tester);
    expect(api.calls, 1);
    controller.debugSeed(recorders: []);
    await tester.pump();
    expect(api.calls, 1);
  });

  testWidgets(
    'management selects read-only files for download and has no bottom toolbar',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('管理'));
      await tester.pumpAndSettle();
      expect(find.text('已选 0 项'), findsOneWidget);
      await tester.tap(find.text('反选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 2 项'), findsOneWidget);
      expect(find.text('下载'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
      await tester.tap(find.text('反选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 0 项'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'current-folder search filters and clears without network requests',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byTooltip('搜索文件'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '只读');
      await tester.pumpAndSettle();
      expect(find.text('只读弹幕.xml'), findsOneWidget);
      expect(find.text('回放.mp4'), findsNothing);
      expect(api.calls, 1);
      await tester.tap(find.byTooltip('清除搜索'));
      await tester.pumpAndSettle();
      expect(find.text('回放.mp4'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets('left swipe exposes colored actions, only one row stays open', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('播放'), findsNothing);
    await tester.drag(find.text('回放.mp4'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('下载'), findsOneWidget);
    await tester.drag(find.text('只读弹幕.xml'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(find.text('播放'), findsNothing);
    expect(find.text('预览'), findsOneWidget);
    final rowY = tester.getCenter(find.text('只读弹幕.xml')).dy;
    await tester.dragFrom(Offset(90, rowY), const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(find.text('预览'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'directory navigation and dark management render at phone width',
    (tester) async {
      await mount(tester, dark: true);
      await tester.tap(find.text('主播目录'));
      await tester.pumpAndSettle();
      expect(api.paths.last, '/record/主播目录');
      expect(find.text('录制目录 / 主播目录'), findsOneWidget);
      await tester.tap(find.text('管理'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'short drags snap shut, scrolling closes actions, delete requires confirmation',
    (tester) async {
      await mount(tester);
      final y = tester.getCenter(find.text('回放.mp4')).dy;
      final gesture = await tester.startGesture(Offset(280, y));
      await gesture.moveBy(const Offset(-45, 0));
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('播放'), findsNothing);
      await tester.dragFrom(Offset(280, y), const Offset(-220, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(api.deleted, isEmpty);
      expect(find.text('删除 1 个文件？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(api.deleted, isEmpty);
      await tester.dragFrom(Offset(280, y), const Offset(-220, 0));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(70, 400), const Offset(0, -90));
      await tester.pumpAndSettle();
      expect(find.text('播放'), findsNothing);
    },
  );

  testWidgets('batch delete skips read-only files and blocks busy queue', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('跳过 1 个只读文件'), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(api.deleted, ['/record/a.mp4']);
    api.deleted.clear();
    api.activeTasks = [
      QueueTaskItem.fromJson({'taskId': 't', 'status': 'running'}),
    ];
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(api.deleted, isEmpty);
    expect(find.text('队列处理中，暂不能删除'), findsOneWidget);
  });

  testWidgets(
    'batch download includes read-only files and sends header credentials',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('dev.baolive/native');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await mount(tester);
      await tester.tap(find.text('管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      expect(api.downloads, ['/record/a.mp4', '/record/a.xml']);
      final downloadCalls = calls
          .where((call) => call.method == 'downloadServerFile')
          .toList();
      expect(downloadCalls, hasLength(2));
      for (final call in downloadCalls) {
        expect((call.arguments as Map)['authorization'], 'test-key');
        expect((call.arguments as Map)['url'], isNot(contains('test-key')));
      }
    },
  );

  testWidgets('late listing never calls setState after page disposal', (
    tester,
  ) async {
    api.delayedListing = Completer<ServerFileListing>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FilesScreen(controller: controller, active: true)),
      ),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    api.delayedListing!.complete(
      const ServerFileListing(
        rootPath: '/record',
        currentPath: '/record',
        parentPath: null,
        deleteEnabled: false,
        files: [],
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('main shell exposes five tabs and Mine remains reachable', (
    tester,
  ) async {
    await tester.pumpWidget(BaoLiveApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('文件'), findsOneWidget);
    expect(api.calls, 0);
    await tester.tap(find.text('文件'));
    await tester.pumpAndSettle();
    expect(controller.currentTab, 3);
    expect(api.calls, 1);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(controller.currentTab, 4);
    expect(find.text('偏好与提醒'), findsOneWidget);
  });
}
