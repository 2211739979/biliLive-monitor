import 'dart:io';

import 'package:flutter/material.dart';

import '../models/baolive_models.dart';
import '../models/server_files.dart';
import '../services/baolive_controller.dart';
import '../services/native_bridge.dart';
import '../theme/flush_theme.dart';
import '../widgets/bare_icons.dart';
import '../widgets/flush_primitives.dart';
import 'file_preview_screen.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen({
    super.key,
    required this.controller,
    required this.active,
  });
  final BaoLiveController controller;
  final bool active;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _selected = <String>{};
  ServerFileListing? _listing;
  bool _loading = false;
  bool _managing = false;
  bool _searchOpen = false;
  bool _busy = false;
  bool _confirming = false;
  String? _openPath;
  String? _error;
  String? _retryPath;
  int _request = 0;
  late String _host;
  late String _authorization;

  BaoLiveController get _controller => widget.controller;
  bool get _sameServer =>
      _host == _controller.api.baseUrl &&
      _authorization == _controller.api.passkey;

  @override
  void initState() {
    super.initState();
    _host = _controller.api.baseUrl;
    _authorization = _controller.api.passkey;
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant FilesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameServer) {
      _request++;
      _host = _controller.api.baseUrl;
      _authorization = _controller.api.passkey;
      _listing = null;
      _loading = false;
      _busy = false;
      _confirming = false;
      _error = null;
      _retryPath = null;
      _managing = false;
      _selected.clear();
      _search.clear();
      _searchOpen = false;
    }
    if (!widget.active) {
      _openPath = null;
      _searchFocus.unfocus();
    } else if (!_loading && _listing == null && _error == null) {
      _load();
    }
  }

  @override
  void dispose() {
    _request++;
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _load([String? path]) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _openPath = null;
    });
    try {
      final listing = await _controller.api.listFiles(path);
      if (!mounted || !_sameServer || request != _request) return;
      setState(() {
        _listing = listing;
        _selected.clear();
      });
    } catch (e) {
      if (mounted && _sameServer && request == _request) {
        setState(() {
          _error = '$e';
          _retryPath = path;
        });
      }
    } finally {
      if (mounted && _sameServer && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  List<ServerFile> get _visible {
    final query = _search.text.trim().toLowerCase();
    return (_listing?.files ?? const <ServerFile>[])
        .where((file) => file.name.toLowerCase().contains(query))
        .toList();
  }

  List<ServerFile> get _selectedFiles =>
      (_listing?.files ?? const <ServerFile>[])
          .where((file) => !file.isDirectory && _selected.contains(file.path))
          .toList();

  void _setManaging(bool value) {
    setState(() {
      _managing = value;
      _selected.clear();
      _openPath = null;
    });
  }

  void _selectAll({bool invert = false}) {
    setState(() {
      for (final file in _visible.where((file) => !file.isDirectory)) {
        if (invert && _selected.contains(file.path)) {
          _selected.remove(file.path);
        } else {
          _selected.add(file.path);
        }
      }
    });
  }

  void _toggle(ServerFile file) {
    if (_busy || file.isDirectory) return;
    setState(() {
      if (!_selected.add(file.path)) _selected.remove(file.path);
    });
  }

  void _navigate(String path) {
    if (_busy || _loading) return;
    _search.clear();
    _searchFocus.unfocus();
    _load(path);
  }

  void _open(ServerFile file) {
    if (_busy || _loading) return;
    if (file.isDirectory) {
      if (!_managing) _navigate(file.path);
    } else if (_managing) {
      _toggle(file);
    } else if (_openPath != null) {
      setState(() => _openPath = null);
    } else {
      _preview(file);
    }
  }

  Future<void> _preview(ServerFile file) async {
    if (_busy || !_sameServer) return;
    setState(() => _openPath = null);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FilePreviewScreen(api: _controller.api, file: file),
      ),
    );
  }

  void _toast(String text) {
    if (mounted) showFlushToast(context, text);
  }

  Future<void> _download(List<ServerFile> files) async {
    if (_busy || files.isEmpty || !_sameServer) return;
    final host = _host;
    final authorization = _authorization;
    setState(() {
      _busy = true;
      _openPath = null;
    });
    var succeeded = 0;
    var failed = 0;
    var cancelled = false;
    try {
      // Sequential: bounded work, and at most one iOS save picker at a time.
      for (final file in files) {
        if (!mounted || !_sameServer || _host != host) break;
        try {
          final uri = await _controller.api.createFileDownload(file.path);
          if (!mounted || !_sameServer || _host != host) break;
          final accepted = await NativeBridge.instance.downloadServerFile(
            url: uri.toString(),
            authorization: authorization,
            fileName: file.name,
          );
          if (!accepted) {
            cancelled = true;
            break;
          }
          succeeded++;
        } catch (_) {
          failed++;
        }
      }
      if (mounted && _sameServer && _host == host) {
        final action = Platform.isAndroid ? '已加入下载' : '已保存';
        _toast(
          '$action $succeeded 项${failed > 0 ? '，失败 $failed 项' : ''}${cancelled ? '，已取消' : ''}',
        );
      }
    } finally {
      if (mounted && _sameServer && _host == host) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete(List<ServerFile> files) async {
    if (_busy || _loading || files.isEmpty || !_sameServer) return;
    final host = _host;
    final listing = _listing;
    final allowed = files
        .where(
          (f) =>
              !f.isDirectory && f.canDelete && listing?.deleteEnabled == true,
        )
        .toList();
    if (allowed.isEmpty) {
      _toast('所选文件不允许删除');
      return;
    }
    setState(() {
      _busy = true;
      _openPath = null;
    });
    try {
      setState(() => _confirming = true);
      final confirmed = await showFlushBottomSheet<bool>(
        context: context,
        builder: (ctx) {
          final t = BaoTokens.of(ctx);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '删除 ${allowed.length} 个文件？',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: t.ink1,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                allowed.length == 1 ? allowed.single.name : '删除后无法在 App 内恢复',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: t.ink2),
              ),
              if (allowed.length < files.length)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '跳过 ${files.length - allowed.length} 个只读文件',
                    style: TextStyle(fontSize: 12, color: t.ink3),
                  ),
                ),
              const SizedBox(height: 16),
              FlushTwoActionRow(
                leftLabel: '取消',
                onLeftTap: () => Navigator.pop(ctx, false),
                rightLabel: '删除',
                rightColor: t.red,
                onRightTap: () => Navigator.pop(ctx, true),
                topBorder: true,
              ),
            ],
          );
        },
      );
      if (mounted) setState(() => _confirming = false);
      if (confirmed != true || !mounted || !_sameServer || _host != host) {
        return;
      }
      // Fail closed when fresh recorder/task state cannot be fetched.
      final recorders = await _controller.api.getRecorders();
      if (!mounted || !_sameServer || _host != host) return;
      final tasks = await _controller.api.getTasks(strictResponse: true);
      if (!mounted || !_sameServer || _host != host) return;
      var succeeded = 0;
      var failed = 0;
      String? reason;
      for (final file in allowed) {
        if (!mounted || !_sameServer || _host != host) break;
        final blocked = fileDeleteBlockReason(file, recorders, tasks);
        if (blocked != null) {
          failed++;
          reason = blocked;
          continue;
        }
        try {
          await _controller.api.deleteFile(file.path);
          succeeded++;
          _selected.remove(file.path);
        } catch (_) {
          failed++;
        }
      }
      if (!mounted || !_sameServer || _host != host) return;
      await _load(listing?.currentPath);
      _toast(
        succeeded == 0 && reason != null
            ? reason
            : '已删除 $succeeded 项${failed > 0 ? '，未删除 $failed 项' : ''}',
      );
    } catch (_) {
      if (_sameServer && _host == host) _toast('删除未完成，请刷新后重试');
    } finally {
      if (mounted && _sameServer && _host == host) {
        setState(() => _busy = false);
      }
    }
  }

  bool get _interceptsBack =>
      widget.active &&
      (_busy ||
          _managing ||
          _searchOpen ||
          _openPath != null ||
          _listing?.parentPath != null);

  void _back() {
    if (_busy) return;
    if (_openPath != null) {
      setState(() => _openPath = null);
      return;
    }
    if (_managing) {
      _setManaging(false);
      return;
    }
    if (_searchOpen) {
      _closeSearch();
      return;
    }
    final parent = _listing?.parentPath;
    if (parent != null && !_loading) _navigate(parent);
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    setState(() {
      _searchOpen = false;
      _search.clear();
      _selected.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = BaoTokens.of(context);
    final visible = _visible;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_openPath != null) setState(() => _openPath = null);
      },
      child: PopScope(
        canPop: !_interceptsBack,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _back();
        },
        child: ColoredBox(
          color: t.canvas,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _managing ? '已选 ${_selected.length} 项' : '文件',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: _managing ? 16 : 20,
                            fontWeight: FontWeight.w700,
                            color: t.ink1,
                          ),
                        ),
                      ),
                      if (_managing) ...[
                        _action('全选', () => _selectAll()),
                        _action('反选', () => _selectAll(invert: true)),
                        _action(
                          '下载',
                          _selected.isEmpty
                              ? null
                              : () => _download(_selectedFiles),
                        ),
                        _action(
                          '删除',
                          _selectedFiles.any((f) => f.canDelete) &&
                                  _listing?.deleteEnabled == true
                              ? () => _delete(_selectedFiles)
                              : null,
                          color: t.red,
                        ),
                        _action('完成', () => _setManaging(false)),
                      ] else ...[
                        _action('刷新', () => _load(_listing?.currentPath)),
                        _action(
                          '管理',
                          _listing == null ? null : () => _setManaging(true),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.line)),
                  ),
                  child: Row(
                    children: [
                      if (_listing?.parentPath != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _busy || _loading
                                ? null
                                : () => _navigate(_listing!.parentPath!),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Icon(
                                Icons.chevron_left,
                                size: 19,
                                color: t.ink2,
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: Text(
                            _listing?.displayPath ?? '录制目录',
                            style: TextStyle(fontSize: 12, color: t.ink2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_searchOpen)
                  Container(
                    color: t.isDark
                        ? const Color(0xFF252529)
                        : const Color(0xFFF3F5F8),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Icon(Icons.search, size: 19, color: t.ink3),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _search,
                            focusNode: _searchFocus,
                            enabled: !_busy,
                            style: TextStyle(fontSize: 13, color: t.ink1),
                            decoration: const InputDecoration(
                              hintText: '搜索当前文件夹',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                            ),
                            onChanged: (_) => setState(() {
                              _selected.clear();
                              _openPath = null;
                            }),
                          ),
                        ),
                        if (_search.text.isNotEmpty)
                          IconButton(
                            tooltip: '清除搜索',
                            icon: Icon(Icons.close, size: 16, color: t.ink3),
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                    _search.clear();
                                    _selected.clear();
                                  }),
                          ),
                        _action('取消', _closeSearch),
                      ],
                    ),
                  ),
                if (_loading || _busy)
                  LinearProgressIndicator(
                    value: _confirming ? 0 : null,
                    minHeight: 1,
                    color: t.blue,
                    backgroundColor: t.line,
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: NotificationListener<ScrollStartNotification>(
                          onNotification: (notification) {
                            if (_openPath != null) {
                              setState(() => _openPath = null);
                            }
                            return false;
                          },
                          child: RefreshIndicator(
                            color: t.navActive,
                            backgroundColor: t.canvas,
                            onRefresh: () async {
                              if (!_busy) await _load(_listing?.currentPath);
                            },
                            child: ListView.builder(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: 76),
                              itemCount: _error != null || visible.isEmpty
                                  ? 1
                                  : visible.length,
                              itemBuilder: (context, index) {
                                if (_error != null) {
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      60,
                                      20,
                                      20,
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          _error!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: t.ink3,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: _busy || _loading
                                              ? null
                                              : () => _load(_retryPath),
                                          child: const Text('重试'),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                if (visible.isEmpty) {
                                  return GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () =>
                                        setState(() => _openPath = null),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 64,
                                      ),
                                      child: Text(
                                        _loading
                                            ? '加载中'
                                            : _search.text.isNotEmpty
                                            ? '没有匹配的文件'
                                            : '暂无文件',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: t.ink3,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final file = visible[index];
                                final row = _fileContent(file);
                                if (file.isDirectory || _managing) return row;
                                return _SwipeFileRow(
                                  key: ValueKey(file.path),
                                  open: _openPath == file.path,
                                  enabled: !_busy && !_loading,
                                  onOpenChanged: (open) => setState(
                                    () => _openPath = open ? file.path : null,
                                  ),
                                  actions: [
                                    _swipeAction(
                                      file.fileKind == 'video' ? '播放' : '预览',
                                      t.blue,
                                      () => _preview(file),
                                    ),
                                    _swipeAction(
                                      '下载',
                                      t.emerald,
                                      () => _download([file]),
                                    ),
                                    _swipeAction(
                                      '删除',
                                      t.red,
                                      file.canDelete &&
                                              _listing?.deleteEnabled == true
                                          ? () => _delete([file])
                                          : null,
                                    ),
                                  ],
                                  child: row,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      if (!_searchOpen)
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: IconButton(
                            tooltip: '搜索文件',
                            style: IconButton.styleFrom(
                              backgroundColor: t.canvas,
                            ),
                            onPressed: _busy
                                ? null
                                : () {
                                    setState(() {
                                      _searchOpen = true;
                                      _openPath = null;
                                    });
                                    _searchFocus.requestFocus();
                                  },
                            icon: Icon(Icons.search, size: 25, color: t.ink2),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(String label, VoidCallback? onTap, {Color? color}) {
    final t = BaoTokens.of(context);
    final enabled = !_busy && !_loading && onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: enabled ? color ?? t.blue : t.ink3,
            ),
          ),
        ),
      ),
    );
  }

  Widget _fileContent(ServerFile file) {
    final t = BaoTokens.of(context);
    final selected = _selected.contains(file.path);
    final date = file.mtimeMs <= 0
        ? '--'
        : DateTime.fromMillisecondsSinceEpoch(file.mtimeMs);
    final time = date is DateTime
        ? '${date.year}-${_two(date.month)}-${_two(date.day)} ${_two(date.hour)}:${_two(date.minute)}'
        : '--';
    return Material(
      color: t.canvas,
      child: InkWell(
        onTap: () => _open(file),
        onLongPress: file.isDirectory || _busy || _loading
            ? null
            : () {
                _setManaging(true);
                _toggle(file);
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.line)),
          ),
          child: Row(
            children: [
              BareDuotoneIcon(
                file.isDirectory
                    ? BareIconKind.tabFiles
                    : file.fileKind == 'video'
                    ? BareIconKind.fileVideo
                    : BareIconKind.fileText,
                size: 25,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.ink1,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${file.isDirectory
                          ? '文件夹'
                          : file.size != null
                          ? formatBytes(file.size!)
                          : '--'} · $time',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: t.ink3),
                    ),
                  ],
                ),
              ),
              if (_managing && !file.isDirectory) ...[
                const SizedBox(width: 10),
                Semantics(
                  checked: selected,
                  label: '选择 ${file.name}',
                  child: Icon(
                    selected
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: selected ? t.blue : t.ink3,
                  ),
                ),
              ] else if (file.isDirectory)
                Icon(Icons.chevron_right, size: 17, color: t.ink3),
            ],
          ),
        ),
      ),
    );
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  Widget _swipeAction(String label, Color color, VoidCallback? action) =>
      Expanded(
        child: Semantics(
          button: true,
          enabled: action != null && !_busy,
          child: Material(
            color: color,
            child: InkWell(
              onTap: _busy ? null : action,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: action != null ? Colors.white : Colors.white54,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Actions are not painted at all for closed rows: no fractional-pixel color leak.
class _SwipeFileRow extends StatefulWidget {
  const _SwipeFileRow({
    super.key,
    required this.open,
    required this.enabled,
    required this.onOpenChanged,
    required this.actions,
    required this.child,
  });
  final bool open;
  final bool enabled;
  final ValueChanged<bool> onOpenChanged;
  final List<Widget> actions;
  final Widget child;

  @override
  State<_SwipeFileRow> createState() => _SwipeFileRowState();
}

class _SwipeFileRowState extends State<_SwipeFileRow>
    with SingleTickerProviderStateMixin {
  static const _width = 198.0;
  bool _dragging = false;
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    value: widget.open ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant _SwipeFileRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((!_dragging && oldWidget.open != widget.open) ||
        !widget.enabled ||
        (_dragging && !widget.open)) {
      _dragging = false;
      _animation.animateTo(
        widget.open && widget.enabled ? 1 : 0,
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  void _finish([double velocity = 0]) {
    _dragging = false;
    final open =
        velocity < -300 || (velocity <= 300 && _animation.value >= .45);
    widget.onOpenChanged(open);
    _animation.animateTo(open ? 1 : 0, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) => ClipRect(
      child: Stack(
        children: [
          if (_animation.value > 0)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: _width,
                  height: double.infinity,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: widget.actions,
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(-_animation.value * _width, 0),
            child: GestureDetector(
              onHorizontalDragStart: widget.enabled
                  ? (_) {
                      _animation.stop();
                      _dragging = true;
                      widget.onOpenChanged(true);
                    }
                  : null,
              onHorizontalDragUpdate: widget.enabled
                  ? (details) {
                      _animation.stop();
                      _animation.value =
                          (_animation.value - details.delta.dx / _width).clamp(
                            0,
                            1,
                          );
                    }
                  : null,
              onHorizontalDragEnd: widget.enabled
                  ? (details) => _finish(details.primaryVelocity ?? 0)
                  : null,
              onHorizontalDragCancel: widget.enabled
                  ? () {
                      _dragging = false;
                      widget.onOpenChanged(false);
                      _animation.animateTo(0);
                    }
                  : null,
              child: widget.child,
            ),
          ),
        ],
      ),
    ),
  );
}
