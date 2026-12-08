import 'package:baolive_mobile/main.dart';
import 'package:baolive_mobile/models/baolive_models.dart';
import 'package:baolive_mobile/services/api_client.dart';
import 'package:baolive_mobile/services/baolive_controller.dart';
import 'package:baolive_mobile/services/update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:baolive_mobile/widgets/room_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('hiResImageUrl upgrades platform thumbnail avatars', () {
    expect(
      hiResImageUrl('https://p3.douyinpic.com/aweme/100x100/aweme-avatar/abc.jpeg?from=1'),
      'https://p3.douyinpic.com/aweme/720x720/aweme-avatar/abc.jpeg?from=1',
    );
    expect(
      hiResImageUrl('https://p11.douyinpic.com/img/aweme-avatar/abc~c5_100x100.jpeg'),
      'https://p11.douyinpic.com/img/aweme-avatar/abc~c5_720x720.jpeg',
    );
    expect(
      hiResImageUrl('https://i0.hdslb.com/bfs/face/abc.jpg@100w_100h_1c.webp'),
      'https://i0.hdslb.com/bfs/face/abc.jpg',
    );
    expect(
      hiResImageUrl('https://apic.douyucdn.cn/upload/avatar/abc_middle.jpg'),
      'https://apic.douyucdn.cn/upload/avatar/abc_big.jpg',
    );
    // Already high-res / unknown CDN stays untouched.
    expect(
      hiResImageUrl('https://p3.douyinpic.com/aweme/1080x1080/abc.jpeg'),
      'https://p3.douyinpic.com/aweme/1080x1080/abc.jpeg',
    );
    expect(hiResImageUrl('https://example.com/a.png'), 'https://example.com/a.png');
  });

  test('normalizeHost auto-completes http:// and trims trailing slash', () {
    expect(
      BaoLiveApiClient.normalizeHost('127.0.0.1:18010/'),
      'http://127.0.0.1:18010',
    );
    expect(
      BaoLiveApiClient.normalizeHost('https://live.example.com/'),
      'https://live.example.com',
    );
  });

  test('kLiveUrlRegex extracts live URL from platform share text', () {
    const shared = '【永雏塔菲的直播间】快来围观 https://live.bilibili.com/22603245?broadcast_type=0 精彩直播';
    final match = kLiveUrlRegex.firstMatch(shared);
    expect(match, isNotNull);
    expect(match!.group(0), contains('live.bilibili.com/22603245'));
  });

  test('QueueTaskItem.groupByPid nests biliUpload parts under parent bili task', () {
    final raw = [
      QueueTaskItem.fromJson({
        'taskId': 'parent-1',
        'name': '姿态Zz1tai · 投稿',
        'type': 'bili',
        'status': 'running',
        'progress': 0,
        'duration': 60000,
        'action': ['pause', 'kill'],
      }),
      QueueTaskItem.fromJson({
        'taskId': 'part-1',
        'pid': 'parent-1',
        'name': 'P1',
        'type': 'biliUpload',
        'status': 'completed',
        'progress': 100,
        'duration': 30000,
      }),
      QueueTaskItem.fromJson({
        'taskId': 'part-2',
        'pid': 'parent-1',
        'name': 'P2',
        'type': 'biliUpload',
        'status': 'running',
        'progress': 64,
        'duration': 30000,
      }),
    ];

    final grouped = QueueTaskItem.groupByPid(raw);
    expect(grouped.length, 1);
    expect(grouped.first.children.length, 2);
    expect(grouped.first.effectiveProgress, 82);
    expect(grouped.first.conciseSubtitle, contains('P2/P2'));
  });

  test('DiskSpaceInfo parses native biliLive-tools GB values without double-dividing', () {
    final info = DiskSpaceInfo.fromJson({
      'total': 195.8,
      'free': 157.4,
      'used': 38.4,
      'usedPercentage': 19.61,
    });
    expect(info.freeGb, closeTo(157.4, 0.01));
    expect(info.totalGb, closeTo(195.8, 0.01));
    expect(info.estimatedRecordHours, greaterThan(40));
  });

  test('UpdateService.compareVersions handles semantic version ordering', () {
    expect(UpdateService.compareVersions('v1.0.3', '1.0.2'), greaterThan(0));
    expect(UpdateService.compareVersions('1.1.0', '1.0.9'), greaterThan(0));
    expect(UpdateService.compareVersions('v1.0.2', '1.0.2'), 0);
    expect(UpdateService.compareVersions('1.0.1', '1.0.2'), lessThan(0));
  });

  testWidgets('First launch shows tutorial, then skip leads to LoginScreen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final controller = BaoLiveController();
    await controller.init();

    await tester.pumpWidget(BaoLiveApp(controller: controller));
    await tester.pump();

    expect(find.text('连接你的服务器'), findsOneWidget);
    expect(find.text('跳过'), findsOneWidget);
    await tester.tap(find.text('跳过'));
    await tester.pump();
    expect(controller.onboardingSeen, isTrue);

    expect(find.text('连接服务器'), findsOneWidget);
    expect(find.text('服务器地址'), findsOneWidget);
    expect(find.text('密钥'), findsOneWidget);
    expect(find.text('联通测试'), findsOneWidget);
    expect(find.text('确认连接'), findsOneWidget);

    // Enforce strict cardless & zero-capsule design contract
    expect(find.byType(Card), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });
}
