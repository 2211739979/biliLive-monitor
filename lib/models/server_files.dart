import 'baolive_models.dart';

/// Server paths are opaque: never resolve them using the phone's filesystem.
class ServerFile {
  const ServerFile({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.mtimeMs,
    this.size,
    this.canDelete = false,
    this.fileKind,
  });

  final String name;
  final String path;
  final bool isDirectory;
  final int mtimeMs;
  final int? size;
  final bool canDelete;
  final String? fileKind;

  factory ServerFile.fromJson(Map<String, dynamic> json) {
    if (json['name'] is! String ||
        json['path'] is! String ||
        !['file', 'directory'].contains(json['type'])) {
      throw const FormatException('文件信息格式异常');
    }
    return ServerFile(
      name: json['name'] as String,
      path: json['path'] as String,
      isDirectory: json['type'] == 'directory',
      mtimeMs: (json['mtimeMs'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt(),
      canDelete: json['canDelete'] == true,
      fileKind: json['fileKind'] as String?,
    );
  }
}

class ServerFileListing {
  const ServerFileListing({
    required this.rootPath,
    required this.currentPath,
    required this.parentPath,
    required this.deleteEnabled,
    required this.files,
    this.supportsDirectoryDelete = false,
    this.supportsDirectoryDownload = false,
  });

  final String rootPath;
  final String currentPath;
  final String? parentPath;
  final bool deleteEnabled;
  final bool supportsDirectoryDelete;
  final bool supportsDirectoryDownload;
  final List<ServerFile> files;

  bool allowsDelete(ServerFile file) =>
      deleteEnabled &&
      file.canDelete &&
      (!file.isDirectory || (supportsDirectoryDelete && file.path != rootPath));

  factory ServerFileListing.fromJson(Map<String, dynamic> json) {
    if (json['rootPath'] is! String ||
        json['currentPath'] is! String ||
        json['list'] is! List) {
      throw const FormatException('文件列表格式异常');
    }
    return ServerFileListing(
      rootPath: json['rootPath'] as String,
      currentPath: json['currentPath'] as String,
      parentPath: json['parentPath'] as String?,
      deleteEnabled: json['deleteEnabled'] == true,
      supportsDirectoryDelete: json['supportsDirectoryDelete'] == true,
      supportsDirectoryDownload: json['supportsDirectoryDownload'] == true,
      files: (json['list'] as List)
          .map((e) => ServerFile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
    );
  }

  String get displayPath {
    if (currentPath == rootPath) return '录制目录';
    final relative = currentPath.startsWith(rootPath)
        ? currentPath.substring(rootPath.length)
        : currentPath;
    return '录制目录 / ${relative.split(RegExp(r'[\\/]+')).where((s) => s.isNotEmpty).join(' / ')}';
  }
}

/// Conservative client preflight, not a replacement for server-side locking.
/// The task endpoint does not expose every input, so any active processing or
/// upload task blocks deletion rather than guessing which files it holds.
String? fileDeleteBlockReason(
  ServerFile file,
  List<RecorderItem> recorders,
  List<QueueTaskItem> tasks,
) {
  if (!file.canDelete) return '此项目不允许删除';
  bool activeTask(QueueTaskItem task) =>
      task.isRunning ||
      task.isPaused ||
      task.isPending ||
      task.children.any(activeTask);
  if (tasks.any(activeTask)) return '队列处理中，暂不能删除';
  String normalized(String path) {
    final p = path.replaceAll('\\', '/');
    return path.contains('\\') || RegExp(r'^[A-Za-z]:').hasMatch(p)
        ? p.toLowerCase()
        : p;
  }

  String stem(String path) => path.replaceFirst(RegExp(r'\.[^/.]+$'), '');
  final target = stem(normalized(file.path));
  for (final room in recorders) {
    if (!room.isRecording && room.state != 'stopping-record') continue;
    final handle = room.rawConfig['recordHandle'];
    final savePath = handle is Map ? handle['savePath']?.toString() : null;
    if (savePath == null || savePath.isEmpty) return '录制中，暂不能确认文件占用';
    final activePath = normalized(savePath);
    if (file.isDirectory) {
      final directory = normalized(file.path).replaceFirst(RegExp(r'/+$'), '');
      if (activePath == directory || activePath.startsWith('$directory/')) {
        return '文件夹内有正在录制的文件';
      }
    } else {
      final active = stem(activePath);
      if (target == active || target.startsWith('$active.')) return '文件正在录制';
    }
  }
  return null;
}
