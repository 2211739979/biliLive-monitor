import 'package:baolive_mobile/models/baolive_models.dart';
import 'package:baolive_mobile/services/api_client.dart';
import 'package:baolive_mobile/services/baolive_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class CleanupApi extends BaoLiveApiClient {
  List<QueueTaskItem> tasks = [];
  final removedRecords = <String>[];
  final removedFiles = <String>[];
  int removals = 0;
  bool fail = false;

  @override
  Future<void> removeTasksBatch(List<String> ids) async {
    removals++;
    if (fail) throw const ApiEndpointException('删除记录失败');
    removedRecords.addAll(ids);
    tasks = tasks.where((task) => !ids.contains(task.taskId)).toList();
  }

  @override
  Future<void> removeTaskFile(String taskId) async {
    removedFiles.add(taskId);
    throw StateError('Record cleanup must never delete files');
  }

  @override
  Future<List<QueueTaskItem>> getTasks({bool strictResponse = false}) async =>
      tasks;
}

QueueTaskItem task(String id, String type, String status) => QueueTaskItem(
  taskId: id,
  name: id,
  type: type,
  status: status,
  progress: 100,
  durationMs: 1000,
  actions: const [],
  fileSizeBytes: 1000000000,
  output: '/record/$id.mp4',
);

void main() {
  late CleanupApi api;
  late BaoLiveController controller;
  setUp(() {
    api = CleanupApi();
    controller = BaoLiveController(apiClient: api);
  });
  tearDown(() => controller.dispose());

  void seed(List<QueueTaskItem> tasks) {
    api.tasks = tasks;
    controller.debugSeed(recorders: [], tasks: tasks);
  }

  test(
    'cleanup removes completed records without deleting any output files',
    () async {
      seed([
        task('encoded', 'ffmpeg', 'completed'),
        task('danmaku', 'danmu', 'completed'),
        task('repair', 'flvRepair', 'completed'),
        task('upload', 'bili', 'completed'),
        task('running', 'ffmpeg', 'running'),
        task('paused', 'bili', 'paused'),
        task('pending', 'ffmpeg', 'pending'),
        task('failed', 'ffmpeg', 'error'),
        task('cancelled', 'ffmpeg', 'canceled'),
      ]);
      expect(await controller.cleanCompletedRecords(), '已清理 4 条记录');
      expect(api.removedRecords, ['encoded', 'danmaku', 'repair', 'upload']);
      expect(api.removedFiles, isEmpty);
      expect(controller.tasks.map((task) => task.taskId), [
        'running',
        'paused',
        'pending',
        'failed',
        'cancelled',
      ]);
      expect(await controller.cleanCompletedRecords(), '没有可清理的记录');
      expect(api.removals, 1);
    },
  );

  test('empty cleanup makes no deletion calls', () async {
    seed([]);
    expect(await controller.cleanCompletedRecords(), '没有可清理的记录');
    expect(api.removals, 0);
    expect(api.removedFiles, isEmpty);
  });

  test(
    'failed cleanup reports failure without deleting files or losing records',
    () async {
      seed([task('encoded', 'ffmpeg', 'completed')]);
      api.fail = true;
      expect(await controller.cleanCompletedRecords(), '清理失败，请重试');
      expect(api.removedFiles, isEmpty);
      expect(api.removedRecords, isEmpty);
      expect(controller.tasks.single.taskId, 'encoded');
    },
  );
}
