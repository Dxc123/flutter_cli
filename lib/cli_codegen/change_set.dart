import 'dart:io';

import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import 'flutter_project.dart';

/// 一次命令要做的全部文件改动：先在内存里算好，再一起写入，避免中途失败留下半成品。
///
/// 路径一律相对项目根目录、用 `/` 分隔。
class ChangeSet {
  ChangeSet(this.project);

  final FlutterProject project;

  final _contents = <String, String>{};
  final _manualSteps = <String>[];

  final _notes = <String>[];

  /// 需要用户确认才能覆盖的已有文件。
  final _overwrites = <String>{};

  /// 需要用户手动完成的步骤（自动修改找不到插入位置时）。
  List<String> get manualSteps => List.unmodifiable(_manualSteps);

  /// 写入后显示的提示；用户取消或命令出错时不显示。
  void note(String message) => _notes.add(message);

  /// 将要写入的文件：相对路径 → 内容。
  Map<String, String> get contents => Map.unmodifiable(_contents);

  /// 读取文件，优先取本次已改动的内容；不存在时返回 null。
  String? read(String path) => _contents[path] ?? project.read(path);

  bool exists(String path) => _contents.containsKey(path) || project.exists(path);

  /// 生成文件；磁盘上已有且内容不同时，写入前会要求确认，内容相同时不处理。
  void create(String path, String content) {
    final old = project.read(path);
    if (old == content) return;
    if (old != null) _overwrites.add(path);
    _contents[path] = content;
  }

  /// 在已有文件上追加内容，不需要确认。
  ///
  /// [transform] 返回 null 表示找不到插入位置，此时不改动文件，改为提示用户 [manualStep]。
  void edit(String path, String? Function(String source) transform, {required String manualStep}) {
    final source = read(path);
    final result = source == null ? null : transform(source);
    if (result == null) {
      _manualSteps.add('$path\n$manualStep');
    } else if (result != source) {
      _contents[path] = result;
    }
  }

  /// 写入全部改动。用户拒绝覆盖时不写入任何文件并返回 false；
  /// 写入失败时还原已写的文件并抛出 [CliException]。
  bool apply({Confirm confirm = askUser}) {
    for (final path in _contents.keys) {
      final type = FileSystemEntity.typeSync(project.file(path).path);
      if (type != FileSystemEntityType.file && type != FileSystemEntityType.notFound) {
        throw CliException('目标路径已存在且不是文件: $path，未写入任何文件');
      }
    }
    if (_overwrites.isNotEmpty) {
      logWarning('以下 ${_overwrites.length} 个文件已存在:');
      for (final path in _overwrites) {
        logWarning('  - $path');
      }
      if (!confirm('是否覆盖这些文件？')) {
        logWarning('❎ 已取消，未修改任何文件。');
        return false;
      }
    }

    final originals = <String, List<int>?>{};
    final createdDirs = <Directory>[];
    try {
      for (final MapEntry(key: path, value: content) in _contents.entries) {
        final file = project.file(path);
        final old = file.existsSync() ? file.readAsBytesSync() : null;
        originals[path] = old;
        for (var dir = file.parent; !dir.existsSync(); dir = dir.parent) {
          createdDirs.add(dir);
        }
        file.parent.createSync(recursive: true);
        // 保持原文件的换行风格
        final crlf = old != null && String.fromCharCodes(old).contains('\r\n');
        file.writeAsStringSync(crlf ? content.replaceAll('\n', '\r\n') : content);
      }
    } on FileSystemException catch (e) {
      final failed = _restore(originals, createdDirs);
      throw CliException([
        '写入失败，${failed.isEmpty ? '已还原' : '且以下文件未能还原'}: ${e.path} → ${e.message}',
        for (final path in failed) '  - $path',
      ].join('\n'));
    }

    for (final path in _contents.keys) {
      logSuccess(originals[path] == null ? '✅ 新增 $path' : '✏️ 修改 $path');
    }
    for (final step in _manualSteps) {
      logWarning('⚠️ 无法自动修改，请手动处理 $step');
    }
    _notes.forEach(logInfo);
    return true;
  }

  /// 还原已写的文件并删除新建的目录，返回未能还原的文件。
  List<String> _restore(Map<String, List<int>?> originals, List<Directory> createdDirs) {
    final failed = <String>[];
    for (final MapEntry(key: path, value: old) in originals.entries) {
      final file = project.file(path);
      try {
        if (old == null) {
          if (file.existsSync()) file.deleteSync();
        } else if (!_sameBytes(file.readAsBytesSync(), old)) {
          file.writeAsBytesSync(old);
        }
      } on FileSystemException {
        failed.add(path);
      }
    }
    // 先删子目录；目录非空时保留
    createdDirs.sort((a, b) => b.path.length.compareTo(a.path.length));
    for (final dir in createdDirs) {
      try {
        if (dir.existsSync()) dir.deleteSync();
      } on FileSystemException {
        // 空目录不影响项目
      }
    }
    return failed;
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
