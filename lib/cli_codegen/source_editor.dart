/// 对 Dart 源码做小范围追加（import、常量、路由、依赖注入）。
///
/// 所有函数都是纯文本处理：找不到可靠的插入位置时返回 null，由调用方提示用户手动修改，
/// 不猜测、不重排已有代码。输入的换行须为 LF。
library;

/// 返回与 [source] 等长的文本，注释和字符串的内容替换为空格（保留换行），
/// 便于查找代码和匹配括号而不受其中的字符干扰。
String maskSource(String source) {
  final out = source.split('');
  void blank(int start, int end) {
    for (var i = start; i < end && i < out.length; i++) {
      if (out[i] != '\n') out[i] = ' ';
    }
  }

  late int Function(int i, {required bool untilBrace}) scanCode;

  // i 指向开始的引号，返回字符串结束后的位置
  int scanString(int i, {required bool raw}) {
    final quote = source[i];
    final triple = source.startsWith(quote * 3, i);
    final end = triple ? quote * 3 : quote;
    i += end.length;
    while (i < source.length) {
      if (source.startsWith(end, i)) return i + end.length;
      if (!raw && source[i] == r'\') {
        i += 2;
      } else if (!raw && source.startsWith(r'${', i)) {
        i = scanCode(i + 2, untilBrace: true);
      } else if (!triple && source[i] == '\n') {
        return i; // 未闭合的单行字符串
      } else {
        i++;
      }
    }
    return source.length;
  }

  scanCode = (int i, {required bool untilBrace}) {
    var depth = 0;
    while (i < source.length) {
      final c = source[i];
      if (source.startsWith('//', i)) {
        var end = source.indexOf('\n', i);
        if (end < 0) end = source.length;
        blank(i, end);
        i = end;
      } else if (source.startsWith('/*', i)) {
        final start = i;
        var level = 0;
        do {
          if (source.startsWith('/*', i)) {
            level++;
            i += 2;
          } else if (source.startsWith('*/', i)) {
            level--;
            i += 2;
          } else {
            i++;
          }
        } while (level > 0 && i < source.length);
        blank(start, i);
      } else if (c == "'" || c == '"') {
        final raw = i > 0 && source[i - 1] == 'r' && (i < 2 || !_isWord(source[i - 2]));
        final end = scanString(i, raw: raw);
        blank(i, end);
        i = end;
      } else {
        if (untilBrace && c == '{') depth++;
        if (untilBrace && c == '}') {
          if (depth == 0) return i + 1;
          depth--;
        }
        i++;
      }
    }
    return i;
  };

  scanCode(0, untilBrace: false);
  return out.join();
}

bool _isWord(String c) => RegExp(r'[A-Za-z0-9_$]').hasMatch(c);

/// [masked] 中 [open] 处的括号对应的右括号位置，不匹配时返回 null。
int? matchBracket(String masked, int open) {
  const pairs = {'(': ')', '[': ']', '{': '}'};
  final stack = <String>[];
  for (var i = open; i < masked.length; i++) {
    final c = masked[i];
    if (pairs[c] case final close?) {
      stack.add(close);
    } else if (c == ')' || c == ']' || c == '}') {
      if (stack.isEmpty || stack.removeLast() != c) return null;
      if (stack.isEmpty) return i;
    }
  }
  return null;
}

/// 文件开头的一条 import / export / part 指令。
class Directive {
  const Directive(this.keyword, this.uri, this.start, this.end);

  final String keyword;
  final String uri;

  /// 指令在源码中的范围：[start] 为关键字位置，[end] 为分号之后。
  final int start;
  final int end;
}

final _directive = RegExp(r'''^(import|export|part)\s+(['"])([^'"\n]+)\2''', multiLine: true);

/// 解析 [source] 中的 import / export / part 指令（忽略注释和字符串里的内容）。
List<Directive> parseDirectives(String source) {
  final masked = maskSource(source);
  return [
    for (final m in _directive.allMatches(source))
      if (masked.startsWith(m[1]!, m.start))
        if (masked.indexOf(';', m.end) case final end when end >= 0)
          Directive(m[1]!, m[3]!, m.start, end + 1),
  ];
}

/// 添加 import；已有 [uri] 或 [aliases]（同一文件的其他写法，如相对路径）时原样返回。
///
/// 插入到同一组（dart: / 三方包 / 本项目包 / 相对路径）内按字母序的位置，不调整已有顺序。
String addImport(
  String source,
  String uri, {
  required String packageName,
  List<String> aliases = const [],
}) {
  int groupOf(String uri) {
    if (uri.startsWith('dart:')) return 0;
    if (uri.startsWith('package:$packageName/')) return 2;
    return uri.startsWith('package:') ? 1 : 3;
  }

  final masked = maskSource(source);
  final imports = parseDirectives(source).where((d) => d.keyword == 'import').toList();
  // 带前缀或 show 的 import 不能保证生成的代码能直接使用其中的名称
  if (imports.any((d) =>
      (d.uri == uri || aliases.contains(d.uri)) &&
      !RegExp(r'\b(?:as|show)\s').hasMatch(masked.substring(d.start, d.end)))) {
    return source;
  }

  final line = "import '$uri';";
  if (imports.isEmpty) {
    final library = RegExp(r'^library\b[^;]*;', multiLine: true).firstMatch(masked);
    return library == null
        ? '$line\n\n${source.trimLeft()}'
        : source.replaceRange(library.end, library.end, '\n\n$line');
  }
  final group = groupOf(uri);
  final sameGroup = imports.where((d) => groupOf(d.uri) == group).toList();
  for (final d in sameGroup) {
    if (d.uri.compareTo(uri) > 0) {
      final start = _commentsAbove(source, d.start);
      return source.replaceRange(start, start, '$line\n');
    }
  }
  if (sameGroup.isNotEmpty) {
    final end = _afterTrailingComment(source, masked, sameGroup.last.end);
    return source.replaceRange(end, end, '\n$line');
  }
  final before = imports.where((d) => groupOf(d.uri) < group);
  if (before.isEmpty) {
    final start = _commentsAbove(source, imports.first.start);
    return source.replaceRange(start, start, '$line\n\n');
  }
  final end = _afterTrailingComment(source, masked, before.last.end);
  return source.replaceRange(end, end, '\n\n$line');
}

/// [end] 之后只有注释时返回行尾，使注释留在它所说明的那一行。
int _afterTrailingComment(String source, String masked, int end) {
  var lineEnd = source.indexOf('\n', end);
  if (lineEnd < 0) lineEnd = source.length;
  return masked.substring(end, lineEnd).trim().isEmpty ? lineEnd : end;
}

/// 紧挨在 [start] 所在行上方的 `//` 注释的开始位置；文件开头的注释视为文件头，只算其中的 ignore。
int _commentsAbove(String source, int start) {
  int previousLine(int i) => i < 2 ? 0 : source.lastIndexOf('\n', i - 2) + 1;
  int walk(bool Function(String line) test) {
    var i = start;
    while (i > 0 && test(source.substring(previousLine(i), i).trim())) {
      i = previousLine(i);
    }
    return i;
  }

  final all = walk((line) => line.startsWith('//'));
  return all > 0 ? all : walk((line) => RegExp(r'^//\s*ignore:').hasMatch(line));
}

/// 名为 [className] 的类的大括号位置 (左, 右)，找不到时返回 null。
(int, int)? classBody(String source, String className) {
  final masked = maskSource(source);
  final match =
      RegExp(r'\bclass\s+' + RegExp.escape(className) + r'\b[^{;]*\{').firstMatch(masked);
  if (match == null) return null;
  final open = match.end - 1;
  final close = matchBracket(masked, open);
  return close == null ? null : (open, close);
}

/// 类 [className] 中是否已声明名为 [member] 的常量、字段或方法。
bool classHasMember(String source, String className, String member) =>
    memberDeclaration(source, className, member) != null;

/// 类 [className] 中成员 [member] 的声明，不含注释、初始值和函数体，连续空白合并为一个空格，
/// 如 `static const home`、`Future<void> load({int page})`。没有该成员时返回 null。
String? memberDeclaration(String source, String className, String member) {
  final range = _memberRange(source, className, member);
  return range == null
      ? null
      : _withoutBody(
          maskSource(source).substring(range.$1, range.$2).replaceAll(RegExp(r'\s+'), ' '));
}

/// 声明 [code] 去掉末尾的 async。
String _withoutBody(String code) => code.replaceFirst(RegExp(r' async\*? ?$'), '').trim();

/// [memberDeclaration] 在源码中的范围 (开始, 结束)，开始位置可能包含上方的注释。
(int, int)? _memberRange(String source, String className, String member) {
  final body = classBody(source, className);
  if (body == null) return null;
  final masked = maskSource(source);
  final name = RegExp(RegExp.escape(member) + r'\b(?=\s*(?:[=;({<]|async\b))');
  final operatorName = RegExp(r'\boperator\s*[=<>]*$');
  bool isOpen(String c) => c == '(' || c == '[' || c == '{';

  var start = body.$1 + 1; // 当前成员的开始位置
  var inValue = false; // 在初始值或 => 之后的表达式中
  for (var i = start; i < body.$2; i++) {
    final c = masked[i];
    if (isOpen(c)) {
      final before = masked.substring(start, i).trimRight();
      final end = matchBracket(masked, i);
      if (end == null) return null;
      i = end;
      // 函数体结束；初始值中的 map / set 字面量不算
      if (c == '{' &&
          (!inValue || RegExp(r'[\w)\]}]$').hasMatch(before) && !before.endsWith('const'))) {
        start = end + 1;
        inValue = false;
      }
    } else if (c == ';') {
      start = i + 1;
      inValue = false;
    } else if (c == ',') {
      inValue = false; // static const a = 1, b = 2;
    } else if (c == '=' && !operatorName.hasMatch(masked.substring(start, i))) {
      inValue = true;
    } else if (!inValue && _isWord(c) && !_isWord(masked[i - 1])) {
      final match = name.matchAsPrefix(masked, i);
      if (match == null || masked.substring(start, i).trim().isEmpty) continue;
      var end = match.end;
      while (end < body.$2 && !'=;{'.contains(masked[end])) {
        end = isOpen(masked[end]) ? (matchBracket(masked, end) ?? body.$2) + 1 : end + 1;
      }
      return (start, end);
    }
  }
  return null;
}

/// 字符串，或连续的空白和注释。
final _stringOrBlank = RegExp(
    r'''('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")|(?:\s|//[^\n]*|/\*[\s\S]*?\*/)+''');

/// 类 [className] 的公开异步方法：方法名 → 声明（写法同 [memberDeclaration]，但保留默认值中的字符串），
/// 不含 static 方法和泛型方法。
Map<String, String> futureMethods(String source, String className) {
  final body = classBody(source, className);
  if (body == null) return const {};
  final masked = maskSource(source);
  final names = {
    for (final m in RegExp(r'\b([a-z]\w*)\s*\(').allMatches(masked.substring(body.$1, body.$2)))
      m[1]!,
  };
  final result = <String, String>{};
  for (final name in names) {
    final range = _memberRange(source, className, name);
    if (range == null) continue;
    final code = masked.substring(range.$1, range.$2);
    final start = RegExp(r'^\s*(?:@[\w.]+\s+)*(?=Future\s*<)').firstMatch(code)?.end;
    if (start == null || !RegExp('\\b$name\\s*\\(').hasMatch(code)) continue;
    final original = source.substring(range.$1 + start, range.$2);
    result[name] = _withoutBody(original.replaceAllMapped(_stringOrBlank, (m) => m[1] ?? ' '));
  }
  return result;
}

/// 类 [className] 默认构造函数的命名参数：参数名 → 是否必填。没有默认构造函数、它不是 const 或有
/// 位置参数时返回 null。
Map<String, bool>? constructorParameters(String source, String className) {
  final list = _constructorParameters(source, 'const\\s+$className', className);
  if (list == null) return null;
  if (list.isEmpty) return const {};
  if (!list.first.startsWith('{')) return null;
  return {
    for (final parameter in splitTopLevel(list.first.substring(1, list.first.lastIndexOf('}'))))
      if (RegExp(r'(\w+)\s*(?:=|$)').firstMatch(parameter)?[1] case final name?)
        name: parameter.startsWith('required '),
  };
}

/// 能否写成 `ClassName(value)`：默认构造函数有且只有一个必填参数，并且是位置参数。
bool takesOneArgument(String source, String className) {
  bool isOptional(String part) =>
      part.startsWith('[') || part.startsWith('{') && !RegExp(r'\brequired\b').hasMatch(part);
  final list = _constructorParameters(source, className, className) ?? const [];
  return list.isNotEmpty &&
      !RegExp(r'^[\[{]').hasMatch(list.first) &&
      list.skip(1).every(isOptional);
}

/// 类 [className] 中写法为 [constructor]（正则）的构造函数的参数，可选参数为一整项 `{...}` / `[...]`。
List<String>? _constructorParameters(String source, String constructor, String className) {
  final body = classBody(source, className);
  if (body == null) return null;
  final masked = maskSource(source);
  final match =
      RegExp('(?<![\\w.])$constructor\\s*\\(').firstMatch(masked.substring(body.$1, body.$2));
  if (match == null) return null;
  final open = body.$1 + match.end - 1;
  final close = matchBracket(masked, open);
  return close == null ? null : splitTopLevel(masked.substring(open + 1, close));
}

/// 按不在括号（含尖括号）内的逗号拆分参数列表，去掉空白和空项。[masked] 为 [maskSource] 的结果。
List<String> splitTopLevel(String masked) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < masked.length; i++) {
    final c = masked[i];
    if ('([{<'.contains(c)) depth++;
    if (')]}>'.contains(c) && !(c == '>' && i > 0 && masked[i - 1] == '=')) depth--;
    if (c == ',' && depth == 0) {
      parts.add(masked.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(masked.substring(start));
  return [
    for (final part in parts)
      if (part.trim() case final text when text.isNotEmpty) text,
  ];
}

/// 类 [className] 声明中 class 之前的修饰符，如 `abstract final`；没有修饰符或找不到类时为空。
Set<String> classModifiers(String source, String className) =>
    RegExp(r'\b((?:(?:abstract|sealed|final|base|interface|mixin)\s+)+)class\s+' +
            RegExp.escape(className) +
            r'\b')
        .firstMatch(maskSource(source))?[1]!
        .trim()
        .split(RegExp(r'\s+'))
        .toSet() ??
    const {};

/// 在类 [className] 末尾追加 [member]（已带缩进、不含首尾空行）。
///
/// [blankLine] 为 true 时与前一个成员之间空一行。找不到类时返回 null。
String? appendToClass(String source, String className, String member, {bool blankLine = false}) {
  final body = classBody(source, className);
  if (body == null) return null;
  final (open, close) = body;
  final before = source.substring(0, close).trimRight();
  final isEmpty = before.length == open + 1;
  final gap = blankLine && !isEmpty ? '\n\n' : '\n';
  return '$before$gap$member\n${_indentAt(source, open)}${source.substring(close)}';
}

/// [offset] 所在行的缩进。
String _indentAt(String source, int offset) {
  final lineStart = offset == 0 ? 0 : source.lastIndexOf('\n', offset - 1) + 1;
  return RegExp(r'[ \t]*').matchAsPrefix(source, lineStart)![0]!;
}

/// 在 `GoRouter(... routes: [ ... ])` 的顶层路由表末尾追加 [route]。
///
/// 路由表也可以是同一文件中的列表变量（`routes: appRoutes`）。[route] 每行按相对缩进书写，
/// 不含末尾逗号；找不到唯一的 GoRouter 路由表时返回 null。
String? appendGoRoute(String source, String route) {
  final masked = maskSource(source);
  final routers = RegExp(r'\bGoRouter\s*\(').allMatches(masked).toList();
  if (routers.length != 1) return null;
  final open = routers.single.end - 1;
  final close = matchBracket(masked, open);
  if (close == null) return null;

  // 只找 GoRouter 自己的 routes 参数，跳过更深层的（如嵌套 GoRoute 的 routes）
  final routesArg = RegExp(r'\broutes\s*:\s*(?:(?:const\s*)?(?:<\w+>\s*)?\[|(\w+)\s*[,)])');
  for (var i = open + 1; i < close; i++) {
    final c = masked[i];
    if (c == '(' || c == '[' || c == '{') {
      final end = matchBracket(masked, i);
      if (end == null) return null;
      i = end;
    } else if (routesArg.matchAsPrefix(masked, i) case final m?) {
      if (m[1] case final variable?) return appendToListVariable(source, variable, route);
      return _appendToList(source, masked, m.end - 1, route);
    }
  }
  return null;
}

/// 在顶层列表变量 `[variable] = [ ... ]`（或 `get [variable] => [ ... ]`）末尾追加 [item]，
/// 写法同 [appendGoRoute]。找不到唯一的声明时返回 null。
String? appendToListVariable(String source, String variable, String item) {
  final masked = maskSource(source);
  final declarations = RegExp('^\\w[\\w<>, ]*\\b${RegExp.escape(variable)}'
          r'\s*=>?\s*(?:const\s*)?(?:<\w+>\s*)?\[', multiLine: true)
      .allMatches(masked)
      .toList();
  if (declarations.length != 1) return null;
  return _appendToList(source, masked, declarations.single.end - 1, item);
}

/// 在 [open] 处的 `[` 开始的列表末尾追加 [item]。
String? _appendToList(String source, String masked, int open, String item) {
  final close = matchBracket(masked, open);
  if (close == null) return null;
  // 最后一个元素之后的位置（跳过其后的注释和空白）
  final codeEnd = masked.substring(0, close).trimRight().length;
  final needsComma = !'[,'.contains(masked[codeEnd - 1]);
  final baseIndent = _indentAt(source, open);
  final block = item.split('\n').map((l) => l.isEmpty ? l : '$baseIndent  $l').join('\n');
  final tail = source.substring(codeEnd, close).trimRight(); // 末尾的注释
  return '${source.substring(0, codeEnd)}${needsComma ? ',' : ''}$tail\n$block,\n'
      '$baseIndent${source.substring(close)}';
}

/// 在 get_it 注册代码中追加 `registerLazySingleton<[type]>`；已注册过时原样返回。
///
/// 插在最后一个同类（类名后缀 [suffix] 相同，如 Api、Repository）注册之后，没有同类时插在
/// 最后一个注册之后，写法（级联或单独语句）与其一致；条件分支和回调中的注册不作为插入位置。
/// [factory] 的参数是 get_it 实例的表达式，如 `getIt`、`GetIt.I`。找不到位置时返回 null。
String? addRegistration(
  String source, {
  required String type,
  required String suffix,
  required String Function(String locator) factory,
}) {
  final masked = maskSource(source);
  final all = _registrations(masked);
  if (all.any((r) => r.type == type)) return source;
  // 可能已经用认不出的写法注册过，如 registerSingleton(repository)
  if (RegExp('\\b${RegExp.escape(type)}\\b').hasMatch(masked)) return null;

  // 同一类型注册了多次时，取创建它自身的那次（其余是 Mock 等替代实现），都一样时取第一次（其余用于
  // 运行中重置）；分不清时都不作为插入位置
  bool isMain(_Registration r) {
    final same = all.where((o) => o.type == r.type).toList();
    if (r.type == null || same.length == 1) return true;
    final own = same.where((o) => o.creates == o.type);
    if (own.isNotEmpty) return own.first == r;
    return same.first == r && same.every((o) => o.creates == r.creates);
  }

  var anchors = [
    for (final r in all)
      // 调用了 unregister、pushNewScope 的函数不是启动时的注册
      if (isMain(r) && !_functionCalls(masked, r, 'unregister|pushNewScope'))
        if (_locatorOf(masked, r) case final locator?) (r, locator),
  ];
  // 先 reset 再注册的函数可能是重置用的，也可能是唯一的注册函数
  final startup = anchors.where((a) => !_functionCalls(masked, a.$1, 'reset')).toList();
  if (startup.isNotEmpty) anchors = startup;
  if (anchors.isEmpty) return null;
  final sameKind = anchors.where((a) => a.$1.type?.endsWith(suffix) ?? false);
  final (anchor, locator) = sameKind.isNotEmpty ? sameKind.last : anchors.last;
  final indent = _indentAt(source, anchor.start);
  final end = anchor.close + 1;

  if (!anchor.cascade) {
    // 单独语句：getIt.registerXxx<T>(...);
    if (!masked.startsWith(';', end)) return null;
    final offset = _afterTrailingComment(source, masked, end + 1);
    return source.replaceRange(offset, offset,
        '\n$indent$locator.registerLazySingleton<$type>(() => ${factory(locator)});');
  }
  // `getIt..registerXxx()` 写在同一行时，后续级联缩进一级
  final onOwnLine = source.substring(0, anchor.start).split('\n').last.trim().isEmpty;
  final offset = _afterTrailingComment(source, masked, end);
  return source.replaceRange(offset, offset,
      '\n$indent${onOwnLine ? '' : '  '}..registerLazySingleton<$type>(() => ${factory(locator)})');
}

/// 把已有注册中的 `Type()` 换成 [factory] 的结果（构造函数新增了参数时使用）。
/// 已经传了参数时原样返回；无法识别写法时返回 null。
String? injectRegistration(
  String source, {
  required String type,
  required String Function(String locator) factory,
}) {
  final masked = maskSource(source);
  final constructor = RegExp('\\b${RegExp.escape(type)}\\s*\\(');
  var result = source;
  for (final r in _registrations(masked).reversed.where((r) => r.type == type)) {
    final call = constructor.firstMatch(masked.substring(r.open, r.close + 1));
    if (call == null) return null;
    final open = r.open + call.end - 1;
    final close = matchBracket(masked, open);
    if (close == null) return null;
    if (masked.substring(open + 1, close).trim().isNotEmpty) continue;
    final locator = _locatorOf(masked, r, nested: true);
    if (locator == null) return null;
    result = result.replaceRange(r.open + call.start, close + 1, factory(locator));
  }
  return result;
}

/// 一次 `registerXxx<Type>(...)` 调用：[start] 为接收者或 `..` 的位置，[open]、[close] 为参数的括号，
/// [creates] 为其中创建的类。
typedef _Registration = ({
  int start,
  int open,
  int close,
  String? type,
  String? creates,
  bool cascade,
});

/// 只匹配 get_it 的方法，不包括 Hive.registerAdapter 等。
final _registerCall = RegExp(r'(\.\.\s*|(?<![\w.])(?:\w+\s*\.\s*)+)'
    r'register(?:Factory|CachedFactory|Singleton|LazySingleton)\w*\s*(?:<([^()]*)>\s*)?\(');

List<_Registration> _registrations(String masked) {
  // 如 (() => UserApi(getIt()))、(UserApi.new)
  final creation = RegExp(r'(?:=>|\breturn\b|^\()\s*(?:const\s+)?([A-Z]\w*)\s*[(.]');
  final result = <_Registration>[];
  for (final m in _registerCall.allMatches(masked)) {
    final open = m.end - 1;
    final close = matchBracket(masked, open);
    if (close == null) continue;
    final creates = creation.firstMatch(masked.substring(open, close))?[1];
    result.add((
      start: m.start,
      open: open,
      close: close,
      type: m[2]?.trim() ?? creates, // 没写类型参数时由创建的类推断
      creates: creates,
      cascade: m[1]!.startsWith('..'),
    ));
  }
  return result;
}

/// [source] 中是否有代码把 [type] 注册到 get_it（含 injectable 生成的代码）。
bool registersType(String source, String type) {
  final masked = maskSource(source);
  return _registrations(masked).any((r) => r.type == type) ||
      RegExp('\\b(?:lazySingleton|singleton|factory)\\w*\\s*<[^<>()]*\\b${RegExp.escape(type)}\\s*>')
          .hasMatch(masked);
}

/// 包住 [offset] 的各层括号的位置，由外到内。
List<int> _enclosing(String masked, int offset) {
  final open = <int>[];
  for (var i = 0; i < offset; i++) {
    if ('([{'.contains(masked[i])) {
      open.add(i);
    } else if (')]}'.contains(masked[i]) && open.isNotEmpty) {
      open.removeLast();
    }
  }
  return open;
}

/// 注册 [r] 所在的函数是否调用了 `.method()`，[methods] 用 `|` 分隔。
bool _functionCalls(String masked, _Registration r, String methods) {
  final open = _enclosing(masked, r.start).where((i) => masked[i] == '{').lastOrNull;
  final close = open == null ? null : matchBracket(masked, open);
  return close != null &&
      RegExp('\\.\\s*(?:$methods)\\s*[<(]').hasMatch(masked.substring(open!, close));
}

/// 注册 [r] 使用的 get_it 实例表达式；不能在它后面追加注册（位于条件分支、回调中等）时返回 null。
///
/// [nested] 为 true 时不检查所在位置。
String? _locatorOf(String masked, _Registration r, {bool nested = false}) {
  final open = _enclosing(masked, r.start);
  if (!nested && !open.every((i) => _isFunctionBody(masked, i))) return null;

  var start = open.isEmpty ? 0 : open.last + 1; // 所在语句的开始位置
  for (var i = start; i < r.start; i++) {
    final c = masked[i];
    if (c == ';') {
      start = i + 1;
    } else if ('([{'.contains(c)) {
      i = matchBracket(masked, i) ?? r.start;
      if (c == '{') start = i + 1;
    }
  }
  final statement = start > r.start ? '' : masked.substring(start, r.start).trim();
  String clean(String expression) => expression.replaceAll(RegExp(r'\s'), '');

  if (!r.cascade) {
    if (!nested && statement.isNotEmpty) return null;
    final receiver = clean(masked.substring(r.start, r.open).split('register').first);
    return receiver.substring(0, receiver.length - 1);
  }
  if (!nested && RegExp(r'^(?:if|else|for|while|do|switch|case|default)\b').hasMatch(statement)) {
    return null;
  }
  final receiver = RegExp(r'(?<![\w.])(?:\w+\s*\.\s*)*\w+\s*$').firstMatch(statement.split('..').first);
  return receiver == null ? null : clean(receiver[0]!);
}

/// [open] 处的 `{` 是函数体或类的开始，而不是条件分支、循环、try 等。
bool _isFunctionBody(String masked, int open) {
  if (masked[open] != '{') return false;
  final before = masked.substring(0, open).trimRight();
  if (RegExp(r'\b(?:else|try|finally|do|on\s+\w+)$').hasMatch(before)) return false;
  if (!before.endsWith(')')) return true;
  var depth = 0;
  for (var i = before.length - 1; i >= 0; i--) {
    if (before[i] == ')') depth++;
    if (before[i] == '(' && --depth == 0) {
      return !RegExp(r'\b(?:if|for|while|switch|catch)\s*$').hasMatch(before.substring(0, i));
    }
  }
  return false;
}

/// 在没有分组的统一导出文件中按字母序追加 export；已有时原样返回。
String addSortedExport(String source, String uri) {
  final exports = parseDirectives(source).where((d) => d.keyword == 'export').toList();
  if (exports.any((d) => d.uri == uri)) return source;
  final line = "export '$uri';";
  for (final d in exports) {
    if (d.uri.compareTo(uri) > 0) return source.replaceRange(d.start, d.start, '$line\n');
  }
  final masked = maskSource(source);
  if (exports.isNotEmpty) {
    final end = _afterTrailingComment(source, masked, exports.last.end);
    return source.replaceRange(end, end, '\n$line');
  }
  final head = source.trimRight();
  return '${head.isEmpty ? '' : '$head\n\n'}$line\n';
}

/// 在 barrel 文件（models.dart）的 `// [section]` 分组下追加 export；已有时原样返回。
/// 没有该分组时在文件末尾新建。
String addExport(String source, String uri, {required String section}) {
  final directives = parseDirectives(source);
  if (directives.any((d) => d.keyword == 'export' && d.uri == uri)) return source;
  final line = "export '$uri';";
  final header = RegExp('^// ${RegExp.escape(section)}[ \\t]*\$', multiLine: true);
  final match = header.firstMatch(source);
  if (match == null) {
    final head = source.trimRight();
    return '${head.isEmpty ? '' : '$head\n\n'}// $section\n$line\n';
  }
  // 分组到空行或文件结束为止；组内按字母序插入
  var end = source.indexOf(RegExp(r'\n[ \t]*(\n|$)'), match.end);
  if (end < 0) end = source.length;
  for (final d in directives) {
    if (d.start > match.end && d.end <= end && d.uri.compareTo(uri) > 0) {
      return source.replaceRange(d.start, d.start, '$line\n');
    }
  }
  return source.replaceRange(end, end, '\n$line${end == source.length ? '\n' : ''}');
}

/// 单引号字符串字面量。
String dartString(String value) {
  final escaped = value
      .replaceAllMapped(RegExp(r"[\\'$]"), (m) => '\\${m[0]}')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}
