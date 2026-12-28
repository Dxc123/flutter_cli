import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/cli_log_until.dart';
import '../utils/cli_project_files.dart';
import 'bloc_project.dart';
import 'source_editor.dart';

/// `cli sort <文件|目录|.>`：整理导入，见 [sortImportFiles]。
bool runSortImports(List<String> paths, {required Directory cwd}) {
  final changed = sortImportFiles(paths, cwd: cwd);
  if (changed.isEmpty) {
    logInfo('没有需要整理的文件');
  } else {
    logSuccess('✅ 已整理 ${changed.length} 个文件的导入');
  }
  return true;
}

/// 整理 [paths] 中 Dart 文件的导入（规则见 [sortImports]），返回有改动的文件。
///
/// 路径相对 [cwd]；项目根目录（如 `.`）表示其中的 lib。目录会递归处理，跳过生成的代码、
/// 隐藏目录和构建目录。
List<File> sortImportFiles(List<String> paths, {required Directory cwd}) {
  if (paths.isEmpty) throw const FormatException('缺少路径，用法: cli sort <文件|目录|.>');

  final files = <String>{};
  for (final path in paths) {
    var target = p.normalize(p.join(cwd.absolute.path, path));
    if (File(p.join(target, 'pubspec.yaml')).existsSync()) target = p.join(target, 'lib');
    switch (FileSystemEntity.typeSync(target)) {
      case FileSystemEntityType.directory:
        final found = collectProjectFiles(Directory(target), (file) {
          final hidden = p.split(p.relative(file, from: target)).any((s) => s.startsWith('.'));
          return file.endsWith('.dart') && !hidden && !_isGenerated(file);
        }, dartSource: true);
        files.addAll(found.map((f) => f.path).toList()..sort());
      case FileSystemEntityType.file when !target.endsWith('.dart'):
        throw BlocCliException('不是 Dart 文件: $path');
      case FileSystemEntityType.file when _isGenerated(target):
        logWarning('⚠️ 已跳过生成的文件: $path');
      case FileSystemEntityType.file:
        files.add(target);
      default:
        throw BlocCliException('文件或目录不存在: $path');
    }
  }

  String labelOf(String path) => p.relative(path, from: cwd.absolute.path);
  // 写入前先确定每个目录所属的项目，避免整理到一半才报错
  final packageNames = <String, String>{};
  for (final path in files) {
    final dir = File(path).parent;
    packageNames[dir.path] ??= BlocProject.find(dir, force: true)?.packageName ??
        (throw BlocCliException('找不到所属项目的 pubspec.yaml: ${labelOf(path)}'));
  }

  final changed = <File>[];
  for (final path in files) {
    final file = File(path);
    final label = labelOf(path);
    final packageName = packageNames[file.parent.path]!;
    try {
      final source = file.readAsStringSync();
      final sorted = _trySort(source, packageName);
      if (sorted == null) {
        logWarning('⚠️ 导入部分有无法识别的内容（如前后都是空行的注释），未修改: $label');
      } else if (sorted != source) {
        file.writeAsStringSync(sorted);
        changed.add(file);
        logSuccess('✏️ 已整理 $label');
      }
    } on FileSystemException catch (e) {
      throw BlocCliException('读写失败: $label → ${e.message}，此前已整理 ${changed.length} 个文件');
    }
  }
  return changed;
}

/// 生成的代码会被重新生成，不需要整理。
bool _isGenerated(String path) =>
    RegExp(r'(\.(g|freezed|mocks)|^app_localizations(_\w+)?)\.dart$').hasMatch(p.basename(path));

/// 整理 [source] 开头的 import 和 export，其余内容（文件头注释、library、part、代码）保持原样。
///
/// 按 dart:、三方包、本项目（package 导入在前，相对路径在后）分组，组间空一行，组内按字母序，
/// 完全相同的指令只保留一条；export 排在 import 之后。紧挨在指令上方和同一行后面的注释随指令移动。
/// 用注释分组的 export（如 models.dart）只在各分组内排序。有无法识别的内容时原样返回。
String sortImports(String source, {required String packageName}) =>
    _trySort(source, packageName) ?? source;

/// 一条 import / export，文本的换行均为 LF。
class _Entry {
  const _Entry({
    required this.keyword,
    required this.uri,
    required this.directive,
    required this.heading,
    required this.text,
    required this.fullText,
    required this.startsParagraph,
    required this.isBelowHeader,
  });

  final String keyword;
  final String uri;

  /// 指令本身，从关键字到分号。
  final String directive;

  /// 指令上方的注释，`// ignore:` 除外（它必须紧挨指令）。
  final String heading;

  /// 指令及 [heading] 以外的注释。
  final String text;

  /// 指令及全部注释。
  final String fullText;

  /// 前面有空行，或是第一条同类指令。
  final bool startsParagraph;

  /// 是紧挨着文件头注释的第一条指令。
  final bool isBelowHeader;
}

typedef _Comment = ({int start, int end, String text});

/// [start] 处的注释（块注释可以嵌套），不含行尾的换行；不是注释或没有闭合时返回 null。
_Comment? _commentAt(String source, int start) {
  int end;
  if (source.startsWith('//', start)) {
    end = source.indexOf('\n', start);
    if (end < 0) end = source.length;
    if (source[end - 1] == '\r') end--;
  } else if (source.startsWith('/*', start)) {
    end = start + 2;
    for (var depth = 1; depth > 0;) {
      final close = source.indexOf('*/', end);
      if (close < 0) return null;
      final open = source.indexOf('/*', end);
      final nested = open >= 0 && open < close;
      depth += nested ? 1 : -1;
      end = (nested ? open : close) + 2;
    }
  } else {
    return null;
  }
  return (start: start, end: end, text: source.substring(start, end));
}

final _spaces = RegExp(r'\s*');
final _ignoreComment = RegExp(r'//\s*ignore:');

/// 对整个文件生效的注释，不能跟着某条指令移动。
final _fileComment = RegExp(r'//\s*(ignore_for_file:|@dart\s*=)');

final _library = RegExp(r'library\b[^;]*;');
final _annotation = RegExp(r'@\s*[\w$]+(?:\s*\.\s*[\w$]+)*\s*');
final _importOrExport = RegExp(r'(import|export)\b');
final _uri = RegExp(r'''(?:import|export)\s*(['"])([^'"\n$\\]+)\1''');

/// URI 之后、分号之前允许的内容（字符串和注释已清空）：as / show / hide / 条件导入。
/// 出现下一条指令的关键字说明缺少分号；`dart.library.io` 中的 library 不算。
final _combinators =
    RegExp(r'^(?:(?!(?<![\w.])(?:import|export|library|part|class)\b)[\w\s$.,()=])*$');

/// 有无法识别的内容时返回 null；不需要调整时返回 [source] 本身。
String? _trySort(String source, String packageName) {
  if (source.startsWith('#!')) {
    final body = source.indexOf('\n') + 1;
    if (body == 0) return source;
    final sorted = _trySort(source.substring(body), packageName);
    return sorted == null ? null : source.substring(0, body) + sorted;
  }

  final masked = maskSource(source);
  final entries = <_Entry>[];
  var start = 0; // 第一条指令（含随它移动的注释）的位置
  var end = 0; // 已处理到的位置：上一条指令（含同一行的注释）之后
  var atFileStart = true;
  String slice(int from, int to) => source.substring(from, to).replaceAll('\r\n', '\n');
  bool hasBlankLine(int from, int to) => '\n'.allMatches(source.substring(from, to)).length > 1;

  while (true) {
    final comments = <_Comment>[];
    var code = _spaces.matchAsPrefix(source, end)!.end;
    for (_Comment? comment; (comment = _commentAt(source, code)) != null;) {
      comments.add(comment!);
      code = _spaces.matchAsPrefix(source, comment.end)!.end;
    }
    if (source.startsWith('/*', code)) return null; // 未闭合的注释

    var afterAnnotations = code;
    for (Match? annotation;
        (annotation = _annotation.matchAsPrefix(masked, afterAnnotations)) != null;) {
      afterAnnotations = annotation!.end;
      if (masked.startsWith('(', afterAnnotations)) {
        final close = matchBracket(masked, afterAnnotations);
        if (close == null) return null;
        afterAnnotations = _spaces.matchAsPrefix(masked, close + 1)!.end;
      }
    }

    if (entries.isEmpty) {
      if (_library.matchAsPrefix(masked, afterAnnotations) case final library?) {
        end = _endOfLineComments(source, library.end) ?? -1;
        if (end < 0) return null;
        atFileStart = false;
        continue;
      }
    }
    if (_importOrExport.matchAsPrefix(masked, afterAnnotations) == null) break;
    if (afterAnnotations != code) return null; // 指令上的注解可能修饰整个文件

    final uri = _uri.matchAsPrefix(source, code);
    final semicolon = uri == null ? -1 : masked.indexOf(';', uri.end);
    if (semicolon < 0 || !_combinators.hasMatch(masked.substring(uri!.end, semicolon))) return null;
    final directiveEnd = _endOfLineComments(source, semicolon + 1);
    if (directiveEnd == null) return null;

    // 紧挨在指令上方的注释：comments[attached] 及之后
    var attached = comments.length;
    while (attached > 0 &&
        !hasBlankLine(comments[attached - 1].end,
            attached == comments.length ? code : comments[attached].start)) {
      attached--;
    }
    var isBelowHeader = false;
    if (entries.isNotEmpty) {
      if (attached > 0) return null; // 单独成段的注释，不知道属于哪条指令
    } else {
      // 文件开头的注释即使紧挨第一条指令也视为文件头，留在原位（与 Dart 官方的整理规则一致）
      var header = atFileStart && attached == 0
          ? comments.length
          : comments.lastIndexWhere((c) => _fileComment.matchAsPrefix(c.text) != null) + 1;
      while (header > attached && _ignoreComment.matchAsPrefix(comments[header - 1].text) != null) {
        header--;
      }
      isBelowHeader = header > attached;
      if (isBelowHeader) attached = header;
    }

    var ownStart = comments.length;
    while (ownStart > attached &&
        _ignoreComment.matchAsPrefix(comments[ownStart - 1].text) != null) {
      ownStart--;
    }
    final entryStart = attached < comments.length ? comments[attached].start : code;
    if (entries.isEmpty) start = entryStart;
    final keyword = source.substring(code, code + 6);
    entries.add(_Entry(
      keyword: keyword,
      uri: uri[2]!,
      directive: slice(code, semicolon + 1),
      heading: ownStart > attached ? slice(entryStart, comments[ownStart - 1].end) : '',
      text: slice(ownStart < comments.length ? comments[ownStart].start : code, directiveEnd),
      fullText: slice(entryStart, directiveEnd),
      startsParagraph: entries.isEmpty ||
          entries.last.keyword != keyword ||
          hasBlankLine(end, entryStart),
      isBelowHeader: isBelowHeader,
    ));
    end = directiveEnd;
  }
  if (entries.isEmpty) return source;
  if (RegExp(r'[ \t]*[^\s]').matchAsPrefix(source, end) != null) return null; // 同一行还有代码

  final imports = entries.where((e) => e.keyword == 'import').toList();
  final exports = entries.where((e) => e.keyword == 'export').toList();
  // 有 import 时它们会排到第一条 export 之前，文件头的注释不再是 export 的分组说明
  final hasSections = exports.any((e) =>
      e.startsParagraph && (e.heading.isNotEmpty || e.isBelowHeader && imports.isEmpty));
  final sorted = [
    if (imports.isNotEmpty) _sortGroups(imports, packageName),
    if (exports.isNotEmpty)
      hasSections ? _sortSections(exports, packageName) : _sortGroups(exports, packageName),
  ].join('\n\n');
  if (sorted == slice(start, end)) return source;
  return source.replaceRange(
      start, end, source.contains('\r\n') ? sorted.replaceAll('\n', '\r\n') : sorted);
}

/// [offset]（分号之后）同一行的注释的结束位置；注释跨行时返回 null。
int? _endOfLineComments(String source, int offset) {
  var end = offset;
  while (true) {
    final next = RegExp(r'[ \t]*').matchAsPrefix(source, end)!.end;
    if (!source.startsWith('//', next) && !source.startsWith('/*', next)) return end;
    final comment = _commentAt(source, next);
    if (comment == null || comment.text.contains('\n')) return null;
    end = comment.end;
  }
}

int _groupOf(String uri, String packageName) {
  if (uri.startsWith('dart:')) return 0;
  if (uri.startsWith('package:$packageName/')) return 2;
  return uri.startsWith('package:') ? 1 : 3;
}

/// 分组排序，本项目的 package 导入和相对路径导入（第 2、3 组）之间不空行。
String _sortGroups(List<_Entry> entries, String packageName) {
  final out = StringBuffer();
  int? previous;
  for (final entry in _sorted(entries, packageName)) {
    final group = _groupOf(entry.uri, packageName).clamp(0, 2);
    if (previous != null) out.write(group == previous ? '\n' : '\n\n');
    out.write(entry.fullText);
    previous = group;
  }
  return '$out';
}

/// 只在各分组内排序：分组以空行或注释开始，分组的注释留在最前面。
String _sortSections(List<_Entry> entries, String packageName) {
  final sections = <List<_Entry>>[];
  for (final entry in entries) {
    if (entry.startsParagraph || entry.heading.isNotEmpty) sections.add([]);
    sections.last.add(entry);
  }
  final out = StringBuffer();
  for (final section in sections) {
    final first = section.first;
    if (out.isNotEmpty) out.write(first.startsParagraph ? '\n\n' : '\n');
    out.writeAll([
      if (first.heading.isNotEmpty) first.heading,
      for (final entry in _sorted(section, packageName)) entry.text,
    ], '\n');
  }
  return '$out';
}

/// 去掉重复指令并排序；重复指令中只有一条带注释时保留带注释的，都带注释且不同时都保留。
List<_Entry> _sorted(List<_Entry> entries, String packageName) {
  final unique = <_Entry>[];
  for (final entry in entries) {
    final same = unique.indexWhere((e) => e.directive == entry.directive);
    if (same < 0) {
      unique.add(entry);
    } else if (unique[same].fullText == entry.directive) {
      unique[same] = entry;
    } else if (entry.fullText != entry.directive && entry.fullText != unique[same].fullText) {
      unique.add(entry);
    }
  }
  final order = {for (final (index, entry) in unique.indexed) entry: index};
  return unique
    ..sort((a, b) {
      final byGroup = _groupOf(a.uri, packageName) - _groupOf(b.uri, packageName);
      if (byGroup != 0) return byGroup;
      final byUri = a.uri.compareTo(b.uri);
      return byUri != 0 ? byUri : order[a]! - order[b]!;
    });
}
