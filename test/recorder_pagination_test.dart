import 'dart:convert';
import 'dart:io';

import 'package:baolive_mobile/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late BaoLiveApiClient client;
  late List<int> pages;
  late List<String> infoIds;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = BaoLiveApiClient()
      ..configure(baseUrl: 'http://127.0.0.1:${server.port}', passkey: 'test');
    pages = [];
    infoIds = [];
  });

  tearDown(() async {
    await server.close(force: true);
  });

  void serve(int total, {bool legacy = false, bool repeat = false, int? fail}) {
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      if (request.uri.path == '/recorder/list') {
        final page = int.parse(request.uri.queryParameters['page']!);
        final size = int.parse(request.uri.queryParameters['pageSize']!);
        pages.add(page);
        final start = repeat ? 0 : (page - 1) * size;
        final rows = [
          for (var i = start; i < start + size && i < total; i++)
            {'id': 'r$i', 'channelId': '$i'},
        ];
        if (page == fail) {
          response.statusCode = 503;
        } else {
          response.write(
            jsonEncode({
              'payload': legacy
                  ? rows
                  : {
                      'data': rows,
                      'pagination': {
                        'page': page,
                        'pageSize': size,
                        'total': total,
                      },
                    },
            }),
          );
        }
      } else if (request.uri.path == '/recorder/manager/live-info') {
        final data = jsonDecode(await utf8.decoder.bind(request).join());
        infoIds.addAll((data['ids'] as List).cast<String>());
        response.write(
          jsonEncode({
            'payload': [
              {'channelId': '236', 'title': '最后一个房间'},
            ],
          }),
        );
      } else {
        response.statusCode = 404;
      }
      await response.close();
    });
  }

  test(
    'loads 237 rooms and enriches the last page on manual refresh',
    () async {
      serve(237);
      final rooms = await client.getRecorders(fetchLiveInfo: true);
      expect(pages, [1, 2, 3]);
      expect(rooms.map((r) => r.id), List.generate(237, (i) => 'r$i'));
      expect(infoIds, rooms.map((r) => r.id));
      expect(rooms.last.roomTitle, '最后一个房间');
    },
  );

  for (final total in [0, 7, 100, 101, 200]) {
    test(
      'background refresh loads $total rooms without extra requests',
      () async {
        serve(total);
        expect(await client.getRecorders(), hasLength(total));
        expect(pages, total <= 100 ? [1] : [1, 2]);
        expect(infoIds, isEmpty);
      },
    );
  }

  test('supports a paged list without pagination metadata', () async {
    serve(105, legacy: true);
    expect(await client.getRecorders(), hasLength(105));
    expect(pages, [1, 2]);
  });

  test('stops if an older server repeats a full page', () async {
    serve(100, legacy: true, repeat: true);
    expect(await client.getRecorders(), hasLength(100));
    expect(pages, [1, 2]);
  });

  test('a failed second page does not return a truncated list', () async {
    serve(137, fail: 2);
    await expectLater(
      client.getRecorders(),
      throwsA(isA<ApiEndpointException>()),
    );
    expect(pages, [1, 2]);
  });
}
