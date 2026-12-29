import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:baolive_mobile/models/baolive_models.dart';
import 'package:baolive_mobile/models/server_files.dart';
import 'package:baolive_mobile/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late BaoLiveApiClient client;
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = BaoLiveApiClient()
      ..configure(
        baseUrl: 'http://127.0.0.1:${server.port}',
        passkey: 'test-key',
      );
  });
  tearDown(() async => server.close(force: true));

  test(
    'file listing preserves opaque server paths and delete permissions',
    () async {
      server.listen((req) async {
        expect(req.headers.value('Authorization'), 'test-key');
        expect(req.uri.queryParameters['path'], r'D:\录制\主播');
        req.response.write(
          jsonEncode({
            'rootPath': r'D:\录制',
            'currentPath': r'D:\录制\主播',
            'parentPath': r'D:\录制',
            'deleteEnabled': true,
            'list': [
              {
                'name': '下一场',
                'path': r'D:\录制\主播\下一场',
                'type': 'directory',
                'canDelete': false,
              },
              {
                'name': '回放.mp4',
                'path': r'D:\录制\主播\回放.mp4',
                'type': 'file',
                'size': 9000000000,
                'mtimeMs': 1234.5,
                'canDelete': false,
                'fileKind': 'video',
              },
            ],
          }),
        );
        await req.response.close();
      });
      final listing = await client.listFiles(r'D:\录制\主播');
      expect(listing.displayPath, '录制目录 / 主播');
      expect(listing.files.first.isDirectory, isTrue);
      expect(listing.files.last.size, 9000000000);
      expect(listing.files.last.canDelete, isFalse);
    },
  );

  test('malformed or error-shaped listing is not treated as empty', () async {
    server.listen((req) async {
      req.response.write('{"message":"not supported"}');
      await req.response.close();
    });
    expect(client.listFiles(), throwsA(isA<ApiEndpointException>()));
  });

  test(
    'download and playback obtain IDs with auth and exact JSON paths',
    () async {
      server.listen((req) async {
        expect(req.method, 'POST');
        expect(req.headers.value('Authorization'), 'test-key');
        final body = jsonDecode(await utf8.decoder.bind(req).join());
        final video = req.uri.path == '/common/applyVideoId';
        expect(body[video ? 'videoPath' : 'path'], '/record/回放.mp4');
        req.response.write(
          jsonEncode(video ? {'videoId': 'v1'} : {'fileId': 'f1'}),
        );
        await req.response.close();
      });
      expect(
        (await client.createFileDownload('/record/回放.mp4')).path,
        '/assets/download/f1',
      );
      expect(
        (await client.resolveFileVideo('/record/回放.mp4')).path,
        '/common/video/v1',
      );
    },
  );

  test(
    'switching server during ID resolution rejects stale file URLs',
    () async {
      final received = Completer<void>();
      final release = Completer<void>();
      server.listen((req) async {
        received.complete();
        await release.future;
        req.response.write('{"fileId":"old-server-id"}');
        await req.response.close();
      });
      final pending = client.createFileDownload('/record/a.mp4');
      final expectation = expectLater(
        pending,
        throwsA(isA<ApiEndpointException>()),
      );
      await received.future;
      client.configure(baseUrl: 'https://example.invalid', passkey: 'new-key');
      release.complete();
      await expectation;
    },
  );

  test('semantic delete failure on HTTP 200 is rejected', () async {
    server.listen((req) async {
      req.response.write('{"message":"permission denied"}');
      await req.response.close();
    });
    expect(
      client.deleteFile('/record/a.mp4'),
      throwsA(isA<ApiEndpointException>()),
    );
  });

  test('delete success must match requested path', () async {
    server.listen((req) async {
      final body = jsonDecode(await utf8.decoder.bind(req).join());
      req.response.write(jsonEncode({'message': '删除成功', 'path': body['path']}));
      await req.response.close();
    });
    await client.deleteFile('/record/a.mp4');
  });

  test(
    'directory deletion sends explicit confirmation and preserves ordinary file requests',
    () async {
      final confirmations = <bool>[];
      server.listen((req) async {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        confirmations.add(body['confirmDirectory'] == true);
        req.response.write(
          jsonEncode({'message': '删除成功', 'path': body['path']}),
        );
        await req.response.close();
      });
      await client.deleteFile('/record/folder', confirmDirectory: true);
      await client.deleteFile('/record/a.mp4');
      expect(confirmations, [true, false]);
    },
  );

  test(
    'directory delete capability defaults off for older servers and never deletes root',
    () {
      const folder = ServerFile(
        name: 'folder',
        path: '/record/folder',
        isDirectory: true,
        mtimeMs: 0,
        canDelete: true,
      );
      ServerFileListing listing(bool capability) => ServerFileListing.fromJson({
        'rootPath': '/record',
        'currentPath': '/record',
        'parentPath': null,
        'deleteEnabled': true,
        if (capability) 'supportsDirectoryDelete': true,
        'list': [
          {
            'name': folder.name,
            'path': folder.path,
            'type': 'directory',
            'canDelete': true,
          },
        ],
      });
      expect(listing(false).files.single.canDelete, isTrue);
      expect(listing(false).allowsDelete(folder), isFalse);
      expect(listing(true).allowsDelete(folder), isTrue);
      expect(
        listing(true).allowsDelete(
          const ServerFile(
            name: 'root',
            path: '/record',
            isDirectory: true,
            mtimeMs: 0,
            canDelete: true,
          ),
        ),
        isFalse,
      );
    },
  );

  test(
    'directory download enumerates nested supported files once and deduplicates selection',
    () async {
      final paths = <String>[];
      server.listen((req) async {
        final path = req.uri.queryParameters['path']!;
        paths.add(path);
        req.response.write(
          jsonEncode({
            'rootPath': '/record',
            'currentPath': path,
            'supportsDirectoryDownload': true,
            'parentPath': '/record',
            'deleteEnabled': true,
            'list': path == '/record/folder'
                ? [
                    {
                      'name': 'a.mp4',
                      'path': '$path/a.mp4',
                      'type': 'file',
                      'fileKind': 'video',
                    },
                    {
                      'name': 'nested',
                      'path': '$path/nested',
                      'type': 'directory',
                    },
                  ]
                : [
                    {
                      'name': 'a.xml',
                      'path': '$path/a.xml',
                      'type': 'file',
                      'fileKind': 'danmaku',
                    },
                  ],
          }),
        );
        await req.response.close();
      });
      final result = await client.expandFileDownloads(const [
        ServerFile(
          name: 'folder',
          path: '/record/folder',
          isDirectory: true,
          mtimeMs: 0,
        ),
        ServerFile(
          name: 'a.mp4',
          path: '/record/folder/a.mp4',
          isDirectory: false,
          mtimeMs: 0,
        ),
      ]);
      expect(result.map((file) => file.path), [
        '/record/folder/a.mp4',
        '/record/folder/nested/a.xml',
      ]);
      expect(paths, ['/record/folder', '/record/folder/nested']);
    },
  );

  test(
    'directory download rejects escapes instead of queueing unrelated files',
    () async {
      server.listen((req) async {
        req.response.write(
          jsonEncode({
            'rootPath': '/record',
            'currentPath': '/record/folder',
            'supportsDirectoryDownload': true,
            'parentPath': '/record',
            'list': [
              {
                'name': 'outside.mp4',
                'path': '/record/other/outside.mp4',
                'type': 'file',
              },
            ],
          }),
        );
        await req.response.close();
      });
      expect(
        client.expandFileDownloads(const [
          ServerFile(
            name: 'folder',
            path: '/record/folder',
            isDirectory: true,
            mtimeMs: 0,
          ),
        ]),
        throwsA(isA<ApiEndpointException>()),
      );
    },
  );

  test(
    'directory download depth limit prevents endless nested traversal',
    () async {
      var requests = 0;
      server.listen((req) async {
        requests++;
        final path = req.uri.queryParameters['path']!;
        req.response.write(
          jsonEncode({
            'rootPath': '/record',
            'currentPath': path,
            'supportsDirectoryDownload': true,
            'list': [
              {'name': 'nested', 'path': '$path/nested', 'type': 'directory'},
            ],
          }),
        );
        await req.response.close();
      });
      await expectLater(
        client.expandFileDownloads(const [
          ServerFile(
            name: 'folder',
            path: '/record/folder',
            isDirectory: true,
            mtimeMs: 0,
          ),
        ]),
        throwsA(isA<ApiEndpointException>()),
      );
      expect(requests, 33);
    },
  );

  test(
    'folder download fails closed against legacy servers without safe traversal capability',
    () async {
      server.listen((req) async {
        req.response.write(
          jsonEncode({
            'rootPath': '/record',
            'currentPath': '/record/folder',
            'parentPath': '/record',
            'list': [],
          }),
        );
        await req.response.close();
      });
      expect(
        client.expandFileDownloads(const [
          ServerFile(
            name: 'folder',
            path: '/record/folder',
            isDirectory: true,
            mtimeMs: 0,
          ),
        ]),
        throwsA(isA<ApiEndpointException>()),
      );
    },
  );

  test(
    'directory preflight blocks recordings inside nested folders but not sibling prefixes',
    () {
      const folder = ServerFile(
        name: 'folder',
        path: '/record/folder',
        isDirectory: true,
        mtimeMs: 0,
        canDelete: true,
      );
      RecorderItem recorder(String path) => RecorderItem.fromJson({
        'id': 'r',
        'state': 'recording',
        'recordHandle': {'savePath': path},
      });
      expect(
        fileDeleteBlockReason(folder, [
          recorder('/record/folder/nested/live.mp4'),
        ], []),
        '文件夹内有正在录制的文件',
      );
      expect(
        fileDeleteBlockReason(folder, [
          recorder('/record/folder-other/live.mp4'),
        ], []),
        isNull,
      );
    },
  );

  test('unauthorized file request is not swallowed', () async {
    server.listen((req) async {
      req.response.statusCode = 401;
      await req.response.close();
    });
    expect(client.listFiles(), throwsA(isA<ApiAuthException>()));
  });

  test(
    'text preview sends header auth and bounds memory for large XML',
    () async {
      server.listen((req) async {
        expect(req.headers.value('Authorization'), 'test-key');
        if (req.uri.path == '/files/download') {
          req.response.write('{"fileId":"text"}');
        } else {
          req.response.add(List.filled(600 * 1024, 97));
        }
        try {
          await req.response.close();
        } catch (_) {}
      });
      final text = await client.previewFileText('/record/a.xml');
      expect(text, contains('仅预览前 512 KB'));
      expect(text.length, lessThan(513 * 1024));
    },
  );

  test('strict task preflight rejects malformed status response', () async {
    server.listen((req) async {
      req.response.write('{}');
      await req.response.close();
    });
    expect(
      client.getTasks(strictResponse: true),
      throwsA(isA<ApiEndpointException>()),
    );
  });

  const file = ServerFile(
    name: 'a.mp4',
    path: '/record/a.mp4',
    isDirectory: false,
    mtimeMs: 0,
    canDelete: true,
  );
  test(
    'deletion preflight protects active recording and its XML companion',
    () {
      final room = RecorderItem.fromJson({
        'id': '1',
        'state': 'recording',
        'recordHandle': {'savePath': '/record/a.mp4'},
      });
      expect(fileDeleteBlockReason(file, [room], []), '文件正在录制');
      expect(
        fileDeleteBlockReason(
          const ServerFile(
            name: 'a.xml',
            path: '/record/a.xml',
            isDirectory: false,
            mtimeMs: 0,
            canDelete: true,
          ),
          [room],
          [],
        ),
        '文件正在录制',
      );
      expect(
        fileDeleteBlockReason(
          const ServerFile(
            name: 'b.mp4',
            path: '/record/b.mp4',
            isDirectory: false,
            mtimeMs: 0,
            canDelete: true,
          ),
          [room],
          [],
        ),
        isNull,
      );
    },
  );

  test('unknown recording paths and active processing fail closed', () {
    expect(
      fileDeleteBlockReason(file, [
        RecorderItem.fromJson({'id': '1', 'state': 'recording'}),
      ], []),
      isNotNull,
    );
    expect(
      fileDeleteBlockReason(file, [], [
        QueueTaskItem.fromJson({
          'taskId': '1',
          'status': 'running',
          'type': 'bili',
        }),
      ]),
      isNotNull,
    );
    expect(fileDeleteBlockReason(file, [], []), isNull);
  });
}
