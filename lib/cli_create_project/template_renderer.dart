/// 模板源码中使用的占位包名，生成时替换为实际项目名。
const templatePackageName = 'app_template';

/// 打包时的公共模板目录名：其中的文件会合并到每种项目类型中（同名时类型目录优先）。
const commonTemplateDir = '_common';

final _markerLine = RegExp(r'^\s*(?://|#|<!--)\s*#(nodb|db)-(begin|end)\b.*$');
final _dbOnlyLine = RegExp(r'^\s*(?://|#|<!--)\s*#db-only\b.*$');

/// 渲染单个模板，返回 null 表示该文件在当前选项下不生成。
///
/// 支持的标记（每个标记独占一行，标记行本身不会输出）：
/// - 首行 `// #db-only`：整个文件只在启用数据库时生成；
/// - `// #db-begin` … `// #db-end`：只在启用数据库时保留；
/// - `// #nodb-begin` … `// #nodb-end`：只在不启用数据库时保留。
/// 注释前缀可以是 `//`、`#` 或 `<!--`，块不能嵌套。
String? renderTemplate(
  String content, {
  required String projectName,
  required bool db,
}) {
  // 兼容以 CRLF 检出的模板，否则标记行末尾的 \r 会让标记识别失败
  final lines = content.replaceAll('\r\n', '\n').split('\n');
  if (lines.isNotEmpty && _dbOnlyLine.hasMatch(lines.first)) {
    if (!db) return null;
    lines.removeAt(0);
  }

  final out = <String>[];
  String? block; // 'db' 或 'nodb'
  for (var i = 0; i < lines.length; i++) {
    final match = _markerLine.firstMatch(lines[i]);
    if (match == null) {
      final keep = switch (block) {
        null => true,
        'db' => db,
        _ => !db,
      };
      if (keep) out.add(lines[i]);
      continue;
    }
    final kind = match.group(1)!;
    final isBegin = match.group(2) == 'begin';
    if (isBegin) {
      if (block != null) {
        throw FormatException('模板标记不能嵌套（第 ${i + 1} 行）');
      }
      block = kind;
    } else {
      if (block != kind) {
        throw FormatException('模板标记 #$kind-end 没有对应的开始（第 ${i + 1} 行）');
      }
      block = null;
    }
  }
  if (block != null) {
    throw FormatException('模板标记 #$block-begin 没有结束');
  }
  return out.join('\n').replaceAll(templatePackageName, projectName);
}

/// 渲染一种项目类型的全部模板：相对路径 → 内容（已排除不生成的文件）。
Map<String, String> renderTemplates(
  Map<String, String> templates, {
  required String projectName,
  required bool db,
}) {
  return {
    for (final MapEntry(key: path, value: content) in templates.entries)
      if (renderTemplate(content, projectName: projectName, db: db)
          case final rendered?)
        path: rendered,
  };
}
