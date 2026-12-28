import 'flutter_project.dart';

/// get_cli 风格的参数：`<kind>[:<name>] [on <模块>] [with <文件>] [from <网址>]`。
class CommandArgs {
  const CommandArgs({
    required this.kind,
    this.name,
    this.on,
    this.withFile,
    this.from,
    this.extra = const [],
  });

  /// 如 page、cubit、model。
  final String kind;

  /// `kind:` 后面的名称；没写冒号时为 null。
  final String? name;

  /// `on` 指定的业务模块（features/、models/ 下的目录名）。
  final String? on;

  /// `with` 指定的本地文件。
  final String? withFile;

  /// `from` 指定的网址。
  final String? from;

  /// 其余未带关键字的参数，如 `generate locales <目录>`。
  final List<String> extra;

  /// 解析 [rest]；关键字缺少值、重复出现或模块名不合法时抛出 [FormatException]。
  static CommandArgs parse(List<String> rest) {
    if (rest.isEmpty) throw const FormatException('缺少要执行的内容');
    final colon = rest.first.indexOf(':');
    final kind = colon < 0 ? rest.first : rest.first.substring(0, colon);
    final name = colon < 0 ? null : rest.first.substring(colon + 1);

    final values = <String, String>{};
    final extra = <String>[];
    for (var i = 1; i < rest.length; i++) {
      final word = rest[i];
      if (word != 'on' && word != 'with' && word != 'from') {
        extra.add(word);
        continue;
      }
      if (values.containsKey(word)) throw FormatException('$word 只能写一次');
      if (i + 1 >= rest.length) throw FormatException('$word 后面缺少内容');
      values[word] = rest[++i];
    }
    final on = values['on'];
    if (on != null) checkSnakeName('模块名', on);
    return CommandArgs(
      kind: kind,
      name: name,
      on: on,
      withFile: values['with'],
      from: values['from'],
      extra: extra,
    );
  }

  /// [extra] 不为空时抛出 [FormatException]，用于不接受多余参数的命令。
  void rejectExtra() {
    if (extra.isNotEmpty) throw FormatException('无法识别的参数: ${extra.join(' ')}');
  }

  /// 小写蛇形的 [name]；没写或不合法时抛出 [FormatException]。
  String requireName(String label) {
    final value = name;
    if (value == null || value.isEmpty) {
      throw FormatException('缺少$label，用法: $kind:<名称>');
    }
    checkSnakeName(label, value);
    return value;
  }
}
