/// 已有源码中的类：按成员拆开，重新生成时只替换生成的成员，保留手动添加的方法和注释。
library;

import '../cli_codegen/source_editor.dart';

/// 源码中的一个顶层类。
class SourceClass {
  const SourceClass._(this.name, this.start, this.end, this.header, this.members, this.code);

  final String name;

  /// 类在源码中的范围：[start] 为注解或修饰符的位置，不含上方的文档注释；[end] 在右大括号之后。
  final int start;
  final int end;

  /// 注解和 `class X {`。
  final String header;

  final List<ClassMember> members;

  final String code;
}

/// 类的一个成员。
class ClassMember {
  const ClassMember._(this.name, this.leading, this.code, this.trailing, this.spaced);

  /// 字段、方法名，构造函数为 `X` 或 `X.fromJson`；类末尾单独的注释没有名称。
  final String name;

  /// 上方的注释，每行不含缩进。
  final List<String> leading;

  /// 含注解。
  final String code;

  /// 同一行末尾的注释。
  final String trailing;

  /// 与前一个成员之间有空行。
  final bool spaced;
}

final _classStart = RegExp(
    r'^(?:@[\w.]+(?:\((?:[^()]|\([^()]*\))*\))?\s*)*'
    r'(?:(?:abstract|sealed|final|base|interface|mixin)\s+)*class\s+(\w+)\b[^{;]*\{',
    multiLine: true);

/// [source] 中的全部顶层类。
List<SourceClass> sourceClasses(String source) {
  final masked = maskSource(source);
  final classes = <SourceClass>[];
  for (final m in _classStart.allMatches(masked)) {
    final close = matchBracket(masked, m.end - 1);
    if (close == null) continue;
    classes.add(SourceClass._(m[1]!, m.start, close + 1, source.substring(m.start, m.end),
        _members(source, masked, m.end, close), source.substring(m.start, close + 1)));
  }
  return classes;
}

List<ClassMember> _members(String source, String masked, int start, int close) {
  final members = <ClassMember>[];
  void add(int end) {
    final head = source.substring(start, end);
    final code = masked.substring(start, end).trimLeft();
    final codeStart = end - code.length;
    // 代码之后只有注释时，注释属于这个成员
    var lineEnd = source.indexOf('\n', end);
    if (lineEnd < 0 || lineEnd > close) lineEnd = close;
    final sameLine = masked.substring(end, lineEnd).trim().isEmpty;
    members.add(ClassMember._(
      _memberName(code),
      [
        for (final line in source.substring(start, codeStart).split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ],
      source.substring(codeStart, end),
      sameLine ? source.substring(end, lineEnd).trim() : '',
      RegExp(r'^\s*\n[ \t]*\n').hasMatch(head),
    ));
    start = sameLine ? lineEnd : end;
  }

  final operatorName = RegExp(r'\boperator\s*[\[\]=<>]*$');
  var inValue = false; // 在初始值或 => 之后的表达式中，其中的大括号不是函数体
  for (var i = start; i < close; i++) {
    final c = masked[i];
    if ('([{'.contains(c)) {
      i = matchBracket(masked, i) ?? close;
      if (c != '{' || inValue) continue;
    } else if (c == '=' && !operatorName.hasMatch(masked.substring(start, i))) {
      inValue = true;
      continue;
    } else if (c != ';') {
      continue;
    }
    add(i + 1);
    i = start - 1;
    inValue = false;
  }
  if (source.substring(start, close).trim().isNotEmpty) add(close);
  return members;
}

String _memberName(String masked) {
  final code = masked.replaceAll(RegExp(r'@[\w.]+(?:\((?:[^()]|\([^()]*\))*\))?\s*'), '');
  return RegExp(r'([\w.]+)\s*[(;={]').firstMatch(code)?[1] ?? '';
}

/// 类 [cls] 上方紧挨着的注释的开始位置，没有时为类的开始位置。
int docStart(String source, SourceClass cls) {
  var start = cls.start;
  while (start > 0) {
    final previous = start < 2 ? 0 : source.lastIndexOf('\n', start - 2) + 1;
    if (!source.substring(previous, start).trimLeft().startsWith('//')) break;
    start = previous;
  }
  return start;
}

/// [old] 中与 [base]（按 [old] 的字段重新生成的代码）不同的成员名，没有时为 null。
///
/// 手动添加的方法不算：[mergeClass] 会保留它们。
String? editedMember(SourceClass old, SourceClass base) {
  if (_tokens(old.header) != _tokens(base.header)) return 'class ${old.name}';
  final kept = {for (final member in old.members) _tokens(member.code)};
  final missing = [
    for (final member in base.members)
      if (!kept.contains(_tokens(member.code))) member.name,
  ];
  if (missing.isEmpty) return null;
  // 优先说出用户能在源码中找到的名称
  final names = {for (final member in old.members) member.name};
  return missing.firstWhere(names.contains, orElse: () => missing.first);
}

/// 用 [next] 替换 [old] 中生成的部分 [base]，保留手动添加的方法和各成员上方、行末的注释。
/// 没有变化时返回原来的源码，包括用户调整过的格式。
///
/// 字段变化时，它的注解和声明之间的注释移到上方；构造函数变化时，其中的注释无法保留。
///
/// 调用前需用 [editedMember] 确认 [old] 中生成的部分没有修改过。
String mergeClass(SourceClass old, SourceClass base, SourceClass next) {
  List<String> tokens(SourceClass cls) => [for (final m in cls.members) _tokens(m.code)];
  final generated = tokens(base);
  final result = tokens(next);
  if (_tokens(base.header) == _tokens(next.header) && generated.join('\n') == result.join('\n')) {
    return old.code;
  }

  final extras = [
    for (final member in old.members)
      if (!generated.contains(_tokens(member.code))) member,
  ];
  final previous = {
    for (final member in old.members)
      if (!extras.contains(member)) member.name: member,
  };
  final lines = [_tokens(old.header) == _tokens(next.header) ? old.header : next.header];
  void add(ClassMember member, {required bool spaced, ClassMember? comments}) {
    var ClassMember(:leading, :trailing) = comments ?? member;
    if (comments != null && comments.code != member.code && !_isConstructor(comments, old)) {
      leading = [...leading, ...commentsIn(comments.code)];
    }
    if (spaced) lines.add('');
    for (final line in leading) {
      lines.add('  $line');
    }
    final code = member.code.isEmpty ? trailing : '${member.code} $trailing'.trimRight();
    if (code.isNotEmpty) lines.add('  $code');
  }

  for (final member in next.members) {
    final old = previous[member.name];
    final same = old != null && _tokens(old.code) == _tokens(member.code);
    add(same ? old : member, spaced: member.spaced, comments: old);
  }
  for (final (i, member) in extras.indexed) {
    add(member, spaced: i == 0 || member.spaced);
  }
  return '${lines.join('\n')}\n}';
}

/// [mergeClass] 会保留的、名称与 [next] 的成员相同的成员，没有时为 null；这样的类无法编译。
String? conflictingMember(SourceClass old, SourceClass base, SourceClass next) {
  final generated = {for (final member in base.members) _tokens(member.code)};
  final names = {for (final member in next.members) member.name};
  for (final member in old.members) {
    if (names.contains(member.name) && !generated.contains(_tokens(member.code))) {
      return member.name;
    }
  }
  return null;
}

bool _isConstructor(ClassMember member, SourceClass cls) =>
    member.name == cls.name || member.name.startsWith('${cls.name}.');

final _token = RegExp(r'//[^\n]*|/\*[\s\S]*?\*/|'
    r"'(?:[^'\\\n]|\\.)*'|"
    r'"(?:[^"\\\n]|\\.)*"|[\w$]+|\S');

bool _isComment(String token) => token.startsWith('//') || token.startsWith('/*');

/// [code] 中的全部注释。
List<String> commentsIn(String code) => [
      for (final m in _token.allMatches(code))
        if (_isComment(m[0]!)) m[0]!.trim(),
    ];

String withoutComments(String code) =>
    code.replaceAllMapped(_token, (m) => _isComment(m[0]!) ? '' : m[0]!);

/// 去掉注释、空白和末尾逗号后的代码：格式不同但内容相同的代码结果相同。
String _tokens(String code) {
  final tokens = [
    for (final m in _token.allMatches(code))
      if (!_isComment(m[0]!)) m[0]!,
  ];
  return [
    for (final (i, token) in tokens.indexed)
      if (token != ',' || i + 1 == tokens.length || !')]}'.contains(tokens[i + 1])) token,
  ].join(' ');
}
