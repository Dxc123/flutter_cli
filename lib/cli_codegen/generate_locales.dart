import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import 'flutter_project.dart';
import 'change_set.dart';
import 'command_args.dart';

/// 一个 `<语言>.json` 的内容，[messages] 的键已转换为 ARB 的键。
typedef _LocaleFile = ({String name, Map<String, String> messages});

/// `cli generate locales [目录]`：把 get_cli 风格的 `<语言>.json`（键可嵌套）合并到
/// gen-l10n 使用的 ARB 文件。
///
/// 目录默认 `assets/locales`，先相对当前目录查找，再相对项目根目录查找。已有的 ARB 内容、顺序和
/// 元数据保留，新键加在末尾；会修改已有文案时先列出再经 [confirm] 确认。
/// 完成后执行 [runGenL10n]；没有提供时只提示命令。
Future<bool> runGenerateLocales(
  FlutterProject project,
  CommandArgs args, {
  Confirm confirm = askUser,
  Future<bool> Function()? runGenL10n,
}) async {
  final hasOthers =
      args.name != null || args.on != null || args.withFile != null || args.from != null;
  if (hasOthers || args.extra.length > 1) {
    throw const FormatException('用法: cli generate locales [目录]，目录默认 assets/locales');
  }
  final locales = _readLocales(project, args.extra.firstOrNull ?? 'assets/locales');
  final ArbConfig(:dir, :prefix, :template, :templateLocale) = arbConfig(project);
  String arbPath(String locale) => p.posix.join(dir, '$prefix$locale.arb');

  final targets = _targetLocales(
    locales.keys,
    templateLocale: templateLocale,
    hasArb: (locale) => project.exists(arbPath(locale)),
    sourceOf: (language) => readArb(project, arbPath(language))?[_sourceKey],
  );
  final changes = ChangeSet(project);
  final arbs = <String, Map<String, dynamic>>{};
  final modified = <String>[];
  for (final (target, locale) in [
    for (final locale in locales.keys)
      for (final target in targets[locale]!) (target, locale),
  ]) {
    final file = locales[locale]!;
    final path = arbPath(target);
    logInfo('${file.name} → $path');

    final existing = readArb(project, path);
    final arb = arbs[path] = existing ??
        {
          '@@locale': target,
          // 记下来源，再次执行时仍写入同样的文件；默认地区只写入这里时不需要
          if (target != locale &&
              (targets[locale]!.length > 1 ||
                  !(_defaultVariants[target]?.contains(locale) ?? false)))
            _sourceKey: locale,
        };
    final added = <String, String>{};
    final replaced = <String, String>{};
    for (final MapEntry(:key, :value) in file.messages.entries) {
      final old = arb[key];
      if (old == null) {
        added[key] = value;
      } else if (old != value) {
        modified.add('$path $key: "$old" → "$value"');
        replaced[key] = value;
      }
      arb[key] = value;
    }
    if (existing == null) {
      changes.create(path, '${const JsonEncoder.withIndent('  ').convert(arb)}\n');
      continue;
    }
    if (replaced.isNotEmpty) {
      changes.create(path, _replaceMessages(changes.read(path)!, replaced));
    }
    if (added.isNotEmpty) {
      changes.edit(path, (source) => appendArbMessages(source, added), manualStep: '');
    }
  }

  final templatePath = p.posix.join(dir, template);
  final templateArb = arbs[templatePath] ?? readArb(project, templatePath);
  if (templateArb == null) {
    throw CliException('模板 ARB $templatePath 不存在，请先创建，或在目录中提供对应语言的 JSON');
  }
  for (final file in locales.values) {
    final missing = file.messages.keys.where((key) => !templateArb.containsKey(key));
    if (missing.isEmpty) continue;
    logWarning('${file.name} 中的这些键不在模板 $template 中，gen-l10n 会忽略: ${missing.join('、')}');
  }
  if (modified.isNotEmpty) {
    logWarning('以下 ${modified.length} 条已有文案将被修改（其余内容保留）:');
    for (final line in modified) {
      logWarning('  - $line');
    }
  }

  if (!changes.apply(confirm: confirm)) return true;
  if (changes.contents.isEmpty) logInfo('ARB 文件已包含全部文案，无需修改');
  if (runGenL10n == null) {
    logInfo('请执行 flutter gen-l10n 生成国际化代码');
    return true;
  }
  if (await runGenL10n()) return true;
  logError('ARB 文件已更新，但生成国际化代码失败，请修复后执行 flutter gen-l10n');
  return false;
}

/// 替换 ARB 中已有的文案，不改动其余内容的格式。[source] 须为有效的 JSON 对象。
String _replaceMessages(String source, Map<String, String> messages) {
  // 依次匹配字符串和括号；第一层的字符串后面是冒号时为键
  final token = RegExp(r'"(?:[^"\\]|\\.)*"|[{}\[\]]');
  final value = RegExp(r'\s*:\s*("(?:[^"\\]|\\.)*"|[^\s,{}\[\]"]+)');
  final result = StringBuffer();
  var depth = 0;
  var copied = 0;
  for (var i = 0; i < source.length;) {
    final match = token.matchAsPrefix(source, i);
    if (match == null) {
      i++;
      continue;
    }
    i = match.end;
    final text = match[0]!;
    if (text == '{' || text == '[') depth++;
    if (text == '}' || text == ']') depth--;
    if (depth != 1 || !text.startsWith('"')) continue;
    final old = value.matchAsPrefix(source, i);
    if (old == null) continue; // 值是对象
    if (messages[jsonDecode(text)] case final message?) {
      result.write(source.substring(copied, old.end - old[1]!.length));
      result.write(jsonEncode(message));
      copied = old.end;
    }
    i = old.end;
  }
  return '$result${source.substring(copied)}';
}

/// 在 ARB 末尾追加文案，不改动已有内容的格式。[source] 须为有效的 JSON 对象。
String appendArbMessages(String source, Map<String, String> messages) {
  final close = source.lastIndexOf('}');
  final before = source.substring(0, close).trimRight();
  final indent = RegExp(r'\n([ \t]+)"').firstMatch(source)?[1] ?? '  ';
  final lines = [
    for (final MapEntry(:key, :value) in messages.entries)
      '$indent${jsonEncode(key)}: ${jsonEncode(value)}',
  ];
  return '$before${before.endsWith('{') ? '' : ','}\n${lines.join(',\n')}\n${source.substring(close)}';
}

/// gen-l10n 支持的语言写法：en、en_US、es_419、zh_Hant、zh_Hant_TW。
final _localeName = RegExp(r'^[a-z]{2,3}(_[A-Z][a-z]{3})?(_([A-Z]{2}|\d{3}))?$');

/// l10n.yaml 的配置：ARB 目录、模板文件名、文件名中语言之前的前缀（app_en.arb → app_），以及生成的
/// 国际化类（[output] 为文件路径，使用 flutter_gen 合成包的旧配置为 null）。
typedef ArbConfig = ({
  String dir,
  String prefix,
  String template,
  String templateLocale,
  String? output,
  String className,
  bool nullableGetter,
});

ArbConfig arbConfig(FlutterProject project) {
  final Object? yaml;
  try {
    yaml = loadYaml(project.read('l10n.yaml') ?? '');
  } on YamlException catch (e) {
    throw CliException('l10n.yaml 解析失败: ${e.message}');
  }
  T option<T>(String key, T fallback) {
    final value = yaml is Map ? yaml[key] : null;
    return value is T ? value : fallback;
  }

  final template = option('template-arb-file', 'app_en.arb');
  final name = p.posix.withoutExtension(template);
  for (var i = 0; i < name.length; i++) {
    if ((i == 0 || name[i - 1] == '_') && _localeName.hasMatch(name.substring(i))) {
      final dir = p.posix.normalize(option('arb-dir', 'lib/l10n'));
      return (
        dir: dir,
        prefix: name.substring(0, i),
        template: template,
        templateLocale: name.substring(i),
        output: option('synthetic-package', false)
            ? null
            : p.posix.join(p.posix.normalize(option('output-dir', dir)),
                option('output-localization-file', 'app_localizations.dart')),
        className: option('output-class', 'AppLocalizations'),
        nullableGetter: option('nullable-getter', true),
      );
    }
  }
  throw CliException('l10n.yaml 的 template-arb-file 文件名中没有语言: $template，应如 app_en.arb');
}

/// 不带地区的 ARB 中记录它来自哪个地区的全局属性；gen-l10n 忽略 `@@x-` 开头的属性。
const _sourceKey = '@@x-source';

/// 各输入语言要写入哪些语言的 ARB。
///
/// gen-l10n 要求每种语言都有不带地区的 ARB（如 app_zh.arb）。目录中没有 `zh` 时，由默认地区
/// （zh_Hans、zh_CN）写入它，其余地区写入各自的 ARB；没有默认地区、它又不存在时，由第一个地区同时
/// 写入两者，并用 [sourceOf] 记住。已有自己的 ARB 的地区、模板的地区 [templateLocale] 总是写入自己的 ARB。
Map<String, List<String>> _targetLocales(
  Iterable<String> locales, {
  required String templateLocale,
  required bool Function(String locale) hasArb,
  required Object? Function(String language) sourceOf,
}) {
  final targets = {for (final locale in locales) locale: [locale]};
  for (final language in {for (final locale in locales) locale.split('_').first}) {
    if (targets.containsKey(language)) continue;
    final variants = [
      for (final locale in locales.toList()..sort())
        if (locale.startsWith('${language}_')) locale,
    ];
    final source = sourceOf(language);
    final defaults = _defaultVariants[language];
    final variant = [
      ...?defaults,
      source,
      // 通常只有一个地区的语言，如 ja_JP、km_KH
      if (defaults == null) ...['${language}_${language.toUpperCase()}', variants.first],
    ].where(variants.contains).firstOrNull as String?;

    final isDefault = variant != null && (defaults == null || defaults.contains(variant));
    if (isDefault && variant != templateLocale && !hasArb(variant)) {
      targets[variant] = [language];
    } else if (!hasArb(language) || variant != null && variant == source) {
      targets[variant ?? variants.first] = [language, variant ?? variants.first];
    }
  }
  return targets;
}

/// 常有多个地区的语言，不写地区时通常指的地区。
const _defaultVariants = {
  'de': ['de_DE'],
  'en': ['en_US'],
  'es': ['es_ES'],
  'fr': ['fr_FR'],
  'it': ['it_IT'],
  'nl': ['nl_NL'],
  'pt': ['pt_BR'],
  'zh': ['zh_Hans', 'zh_CN', 'zh_Hans_CN'],
};

/// 读取 ARB；不存在或为空时返回 null。
Map<String, dynamic>? readArb(FlutterProject project, String path) {
  final source = project.read(path);
  return source == null || source.trim().isEmpty ? null : _parseJson(path, source);
}

Map<String, dynamic> _parseJson(String name, String source) {
  final Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException catch (e) {
    throw CliException('$name 不是有效的 JSON: ${e.message}');
  }
  if (json is! Map<String, dynamic>) throw CliException('$name 的内容应为 JSON 对象');
  return json;
}

/// 读取 [path] 目录下的 `<语言>.json`，按文件名排序。
Map<String, _LocaleFile> _readLocales(FlutterProject project, String path) {
  final dir = [Directory(path), Directory(p.join(project.root.path, path))]
      .where((d) => d.existsSync())
      .firstOrNull;
  if (dir == null) throw CliException('目录不存在: $path');
  final files = dir.listSync().whereType<File>().where((f) => p.extension(f.path) == '.json');
  if (files.isEmpty) throw CliException('目录中没有 <语言>.json 文件: ${dir.path}');

  final result = <String, _LocaleFile>{};
  for (final file in files.toList()..sort((a, b) => a.path.compareTo(b.path))) {
    final name = p.basename(file.path);
    final locale = p.withoutExtension(name).replaceAll('-', '_');
    if (!_localeName.hasMatch(locale)) {
      throw CliException('$name 的文件名不是有效的语言，应如 en.json、en_US.json、zh_Hant.json');
    }
    if (result[locale] case final other?) {
      throw CliException('${other.name} 和 $name 是同一种语言，请合并为一个文件');
    }
    final String source;
    try {
      source = file.readAsStringSync();
    } on FileSystemException catch (e) {
      throw CliException('$name 读取失败（需为 UTF-8 编码）: ${e.message}');
    }
    result[locale] = (name: name, messages: _flatten(name, _parseJson(name, source)));
  }
  return result;
}

/// gen-l10n 生成的类已有的成员，以及其中的代码用到、不能被同名 getter 遮住的名称。
const _localizationsMembers = {
  'of', 'delegate', 'localeName', 'supportedLocales', 'localizationsDelegates', //
  'toString', 'hashCode', 'runtimeType', 'noSuchMethod', 'intl', 'override', 'num', 'int', 'double',
};

final _arbKey = RegExp(r'^[a-z][A-Za-z0-9]*$');

/// 展开嵌套的键并转为小驼峰：`{"buttons": {"sign_in": "x"}}` → `{buttonsSignIn: x}`。
Map<String, String> _flatten(String file, Map<String, dynamic> json) {
  final result = <String, String>{};
  final origins = <String, String>{};
  void visit(Map<String, dynamic> node, String prefix, String parentPath) {
    for (final MapEntry(:key, :value) in node.entries) {
      final path = parentPath.isEmpty ? key : '$parentPath.$key';
      Never fail(String reason) => throw CliException('$file 的键 "$path" $reason');

      final word = _camelKey(key);
      if (word.isEmpty) fail('不能转换为 Dart 名称，请使用字母、数字和下划线');
      final name = prefix.isEmpty ? word : '$prefix${word[0].toUpperCase()}${word.substring(1)}';
      if (value is Map<String, dynamic>) {
        visit(value, name, path);
        continue;
      }
      if (value is! String && value is! num && value is! bool) fail('的值应为文字，不支持列表和 null');
      if (!_arbKey.hasMatch(name) || dartKeywords.contains(name)) {
        fail('转换后为 $name，不能用作 Dart 名称（数字开头或关键字），请改名');
      }
      if (_localizationsMembers.contains(name)) {
        fail('转换后为 $name，会与 gen-l10n 生成的代码冲突，请改名');
      }
      if (origins[name] case final other?) fail('与 "$other" 转换后都是 $name，请改名');
      origins[name] = path;
      result[name] = '$value';
    }
  }

  visit(json, '', '');
  return result;
}

/// sign_in、SIGN_IN、sign-in → signIn；已是小驼峰的原样保留，不能转换时返回空串。
String _camelKey(String key) {
  if (_arbKey.hasMatch(key)) return key;
  // `@` 开头的是 ARB 元数据；非 ASCII 字符转换时会丢失
  if (key.startsWith('@') || RegExp(r'[^\x20-\x7E]').hasMatch(key)) return '';
  return camelCase(snakeCase(key));
}
