/// 项目 `lib/core/models/` 下已有的类，以及在其中的文件里追加、替换类。
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import '../cli_codegen/change_set.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/json_model.dart';
import '../cli_codegen/source_editor.dart';
import 'conventions.dart';
import 'model_render.dart';
import 'model_source.dart';

const modelsDir = 'lib/core/models';

/// 已有模型的一个字段：[raw] 为解析 JSON 的类（实体或业务模型自己）中的类型，[model] 为业务模型中的类型。
typedef ExistingField = ({FieldType raw, FieldType model});

/// 已声明的一个类型；[file] 相对 [modelsDir]，[cls] 只有顶层类才有。
typedef Declaration = ({String file, SourceClass? cls});

final _declaration = RegExp(
    r'^(?:\w+ +)*?(?:class|enum|mixin|typedef|extension type(?: +const)?) +(\w+)',
    multiLine: true);

class ModelLibrary {
  ModelLibrary._(this.project, this.declarations, this._sources);

  /// 读取 [modelsDir] 下的全部类型，不含生成文件。
  factory ModelLibrary.read(FlutterProject project) {
    final root = Directory(project.file(modelsDir).path);
    final files = [
      if (root.existsSync())
        for (final f in root.listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
            p.posix.joinAll(p.split(p.relative(f.path, from: root.path))),
    ]..sort();
    final sources = {for (final file in files) file: project.read('$modelsDir/$file')!};
    return ModelLibrary._(
        project,
        {
          for (final MapEntry(key: file, value: source) in sources.entries) ...{
            for (final m in _declaration.allMatches(maskSource(source)))
              m[1]!: (file: file, cls: null),
            for (final cls in sourceClasses(source)) cls.name: (file: file, cls: cls),
          },
        },
        sources);
  }

  final FlutterProject project;

  /// 类型名 → 声明。
  final Map<String, Declaration> declarations;

  /// 文件（相对 [modelsDir]）→ 源码。
  final Map<String, String> _sources;

  /// 类名 → 代码，注释和字符串已清空。
  late final Map<String, String> _code = {
    for (final d in declarations.values)
      if (d.cls case final cls?) cls.name: maskSource(cls.code),
  };

  /// 代码中用到 [name] 的类，不含它自己。
  ///
  /// 只看类：extension 和函数不解析 JSON，用到时不妨碍重新生成。
  List<String> usersOf(String name) {
    final usage = RegExp('\\b${RegExp.escape(name)}\\b');
    return [
      for (final MapEntry(key: user, value: code) in _code.entries)
        if (user != name && usage.hasMatch(code)) user,
    ];
  }

  /// [names] 中只被 [users] 和彼此使用的类。
  Set<String> onlyUsedBy(Set<String> users, Iterable<String> names) {
    final result = names.toSet();
    // 去掉一个类后，它引用的类也可能要去掉
    for (var before = -1; before != result.length;) {
      before = result.length;
      result.removeWhere((name) =>
          usersOf(name).any((user) => !users.contains(user) && !result.contains(user)));
    }
    return result;
  }

  /// [files] 中由模型 [rootClass] 上次生成、且没有其他模型使用的嵌套类，可以重新生成。
  ///
  /// [rootClass] 原来是其他模型的嵌套类时，只有它使用的嵌套类也归它。
  Set<String> ownedBy(String rootClass, Set<String> files) {
    final roots = {rootClass, entityClassName(rootClass)};
    final notes = {for (final root in roots) nestedModelNote(root)};
    final previous = {for (final root in roots) _nestedNoteOf(root)};
    return onlyUsedBy(roots, [
      for (final MapEntry(key: name, value: d) in declarations.entries)
        if (files.contains(d.file) && !roots.contains(name))
          if (_nestedNoteOf(name) case final note?)
            if (notes.contains(note) || previous.contains(note) && usersOf(name).isNotEmpty) name,
    ]);
  }

  /// 类 [className] 上方的 [nestedModelNote]，没有时为 null。
  String? _nestedNoteOf(String className) => switch (declarations[className]) {
        (:final file, :final cls?) =>
          _docLines(_sources[file]!, cls).where(_nestedNote.hasMatch).firstOrNull,
        _ => null,
      };

  /// 已有的业务模型 [className] 对应的实体类，能用在新生成的模型和实体中；不能复用时为 null。
  String? entityOf(String className) {
    final code = _codeOf(className);
    final entity = code == null
        ? null
        : RegExp('\\b$className\\.fromEntity\\(\\s*(\\w+)\\?\\s+\\w+\\s*,?\\s*\\)')
            .firstMatch(code)?[1];
    final entityCode = entity == null ? null : _codeOf(entity);
    return entityCode != null &&
            entityCode.contains('$entity.fromJson(') &&
            entityCode.contains(RegExp(r'\btoJson\('))
        ? entity
        : null;
  }

  /// 已有的业务模型 [className] 能否直接从 JSON 解析。
  bool parsesJson(String className) =>
      _codeOf(className)
          ?.contains(RegExp('\\b$className\\.fromJson\\(\\s*Map<String, \\w+\\??>\\s+\\w+')) ??
      false;

  final _fields = <String, Map<String, ExistingField>>{};

  /// 已有的业务模型 [className] 的字段，键为 JSON 中的键。
  Map<String, ExistingField> _fieldsOf(String className) => _fields[className] ??= () {
        final cls = declarations[className]?.cls;
        final source = declarations[entityOf(className) ?? className]?.cls;
        if (cls == null || source == null) return const <String, ExistingField>{};
        final types = {for (final field in existingFields(cls)) field.name: field.type};
        return {
          for (final InferredField(:key, :name, :type) in existingFields(source))
            key: (raw: type, model: types[name] ?? type),
        };
      }();

  /// 已有的业务模型 [className] 中，键 [key] 对应的嵌套类名，没有时为 null。
  String? nestedClassOf(String className, String key) =>
      switch (_fieldsOf(className)[key]?.model) {
        // 手写的类名可能无法由小写蛇形名称得出
        FieldType(isModel: true, :final base) when pascalCase(snakeCase(base)) == base => base,
        _ => null,
      };

  /// [samples] 中不能用已有的业务模型 [className] 表示的键：没有对应的字段，或类型、转换方式不同。
  List<String> mismatches(String className, List<JsonObject> samples) {
    final fields = _fieldsOf(className);
    return [
      for (final key in {for (final sample in samples) ...sample.keys})
        if (!_holds(fields[key], key, samples.map((s) => s[key]).nonNulls.toList())) key,
    ];
  }

  /// 字段 [field] 能否表示键 [key] 的所有非空值 [values]。
  bool _holds(ExistingField? field, String key, List<Object> values) {
    if (field == null || values.isEmpty) return field != null;
    final (:raw, :model) = field;
    final wanted = inferConversion(key, values, {...Conversion.values});
    return switch (model.conversion ?? raw.conversion) {
      Conversion.id => values.every((v) => v is int || v is String),
      final conversion? => conversion == wanted,
      // 没有转换，或是手写的转换：业务模型中的类型也要一致
      null => (wanted == null ||
              wanted == Conversion.id ||
              const {'Object?', 'dynamic'}.contains(model.base) ||
              model.base == wanted.type) &&
          _accepts(model.isModel ? model : raw, values),
    };
  }

  /// 类型 [type] 能否原样保存 JSON 中的 [values]。
  bool _accepts(FieldType type, List<Object?> values) {
    if (type.depth > 0) {
      return values.every((v) => v is List) &&
          _accepts(FieldType(type.base, depth: type.depth - 1, isModel: type.isModel),
              [for (final list in values.cast<List<Object?>>()) ...list]);
    }
    return switch (type.base) {
      'Object?' || 'dynamic' => true,
      'String' => values.every((v) => v is String),
      'int' => values.every((v) => v is int),
      'double' || 'num' => values.every((v) => v is num),
      'bool' => values.every((v) => v is bool),
      'Map<String, dynamic>' => values.every((v) => v is Map),
      final className =>
        values.every((v) => v is JsonObject) && mismatches(className, values.cast()).isEmpty,
    };
  }

  /// 非泛型类 [className] 的代码，注释和字符串已清空。
  String? _codeOf(String className) {
    final code = _code[className];
    return code == null || code.contains(RegExp('\\bclass\\s+$className\\s*<')) ? null : code;
  }

  /// 在 [changes] 中把 [classes]（类名 → 源码）写入 [file]：替换同名的类，其余追加到末尾。
  ///
  /// [rootClass] 以外的类标明是它的嵌套模型（见 [nestedModelNote]）；[isEntity] 区分实体和业务模型。
  /// [imports] 相对 [modelsDir]；[generated] 表示需要 json_annotation 和 `part '*.g.dart'`。
  /// 替换会改动已有的类时，写入前要求确认；要在确认前告诉用户的变化写入 [warnings]。
  void write(
    ChangeSet changes,
    String file,
    Map<String, String> classes, {
    required String rootClass,
    required bool isEntity,
    required bool generated,
    required Set<String> imports,
    required Set<String> warnings,
  }) {
    final path = '$modelsDir/$file';
    final old = _sources[file] ?? '';
    var source = old;
    var replaced = false;
    for (final MapEntry(key: name, value: next) in classes.entries) {
      final cls = sourceClasses(source).where((cls) => cls.name == name).firstOrNull;
      if (cls == null) {
        final doc = name != rootClass
            ? '${nestedModelNote(rootClass)}\n'
            : source.isNotEmpty
                ? ''
                : isEntity
                    ? '/// 接口实体：结构与协议一一对应，字段全部可空\n'
                    : '/// 业务模型：非空字段、有默认值\n';
        source = '${source.isEmpty ? '' : '${source.trimRight()}\n\n'}$doc$next\n';
        continue;
      }
      final merged = _replace(path, source, cls, next,
          rootClass: rootClass, isEntity: isEntity, warnings: warnings);
      replaced |= merged != source;
      source = merged;
    }

    if (generated) {
      source = addImport(source, 'package:json_annotation/json_annotation.dart',
          packageName: project.packageName);
    }
    final conventions = RiverpodConventions(project);
    for (final file in imports.toList()..sort()) {
      source = conventions.addFileImport(source, from: path, file: '$modelsDir/$file');
    }
    if (generated) source = _addPart(source, '${p.posix.basenameWithoutExtension(file)}.g.dart');
    source = _dropUnused(old, source);

    if (replaced || !_sources.containsKey(file)) {
      changes.create(path, source);
    } else {
      changes.edit(path, (_) => source, manualStep: '');
    }
  }

  /// [source] 中的类 [cls] 换成 [next]，保留其中手动添加的方法和注释；会丢失手写的内容时抛出
  /// [CliException]。
  String _replace(String path, String source, SourceClass cls, String next,
      {required String rootClass, required bool isEntity, required Set<String> warnings}) {
    final bases = regenerate(cls, isEntity: isEntity);
    final base =
        bases.firstWhere((base) => editedMember(cls, base) == null, orElse: () => bases.first);
    final nextClass = sourceClasses(next).single;
    final note = _docLines(source, cls).where(_nestedNote.hasMatch).firstOrNull;
    if (editedMember(cls, base) ?? conflictingMember(cls, base, nextClass) case final member?) {
      throw CliException('$path 中的类 ${cls.name} 有手写的内容（$member），重新生成会丢失。'
          '请先把它移到 extension 或其他类中，或'
          '${cls.name == rootClass ? '换一个模型名' : '删除类上方的注释“$note”，保留并直接复用该类'}');
    }

    final types = {for (final field in declaredFields(nextClass)) field.name: field.type};
    final removed = {
      for (final field in declaredFields(cls))
        if (!types.containsKey(field.name)) field.name,
    };
    final handwritten = [
      for (final member in cls.members)
        if (removed.contains(member.name) && _isHandwritten(cls, member)) member.name,
    ];
    if (handwritten.isNotEmpty) {
      throw CliException('$path 中的类 ${cls.name} 的字段 ${handwritten.join('、')} 是手动添加的或有注释，'
          'JSON 中没有对应的键，重新生成会丢失。请先移到其他类中；不再需要时请先删除该字段或它的注释');
    }

    final merged = mergeClass(cls, base, nextClass);
    // 其余手动加的字段、改的类型与旧 JSON 生成的无法区分，确认覆盖前列出来
    final changed = [
      for (final (key: _, :name, :type, fromJson: _) in declaredFields(cls))
        if (types[name] != type)
          types[name] == null ? '去掉 $name（JSON 中没有）' : '$name 由 $type 改为 ${types[name]}',
    ];
    if (changed.isNotEmpty) warnings.add('${cls.name} 的字段变化: ${changed.join('，')}');
    final lost = commentsIn(cls.code)
        .toSet()
        .difference({...commentsIn(merged), ...commentsIn(base.code)});
    if (lost.isNotEmpty) {
      warnings.add('${cls.name} 中的这些注释会丢失，需要时请移到字段上方: ${lost.join(' ')}');
    }

    final docs = source.substring(docStart(source, cls), cls.start);
    return source.replaceRange(
      cls.start - docs.length,
      cls.end,
      // 单独生成过的类不再是其他模型的嵌套类
      '${[
        for (final line in docs.split('\n'))
          if (!_nestedNote.hasMatch(line))
            line
          else if (cls.name != rootClass)
            nestedModelNote(rootClass),
      ].join('\n')}$merged',
    );
  }

  /// JSON 中没有的字段 [member] 是否一定有手写的内容：有注释，或实体中有而对应的业务模型中没有。
  bool _isHandwritten(SourceClass cls, ClassMember member) {
    if ([...member.leading, member.trailing, ...commentsIn(member.code)].any((c) => c.isNotEmpty)) {
      return true;
    }
    final model = declarations.values
        .map((d) => d.cls)
        .nonNulls
        .where((model) => entityOf(model.name) == cls.name)
        .firstOrNull;
    return model != null && !declaredFields(model).any((field) => field.name == member.name);
  }

  /// 去掉只有 [old] 中被替换的代码才用到的 import 和 part，否则会提示未使用或找不到 `*.g.dart`。
  String _dropUnused(String old, String source) {
    final before = _withoutDirectives(old);
    final after = _withoutDirectives(source);
    var result = source;
    for (final directive in parseDirectives(source).reversed) {
      final names = switch (directive) {
        Directive(keyword: 'part', :final uri) when uri.endsWith('.g.dart') => r'_\$\w+',
        Directive(keyword: 'import', uri: 'package:json_annotation/json_annotation.dart') =>
          r'\b(?:Json[A-Z]\w*|FieldRename|CheckedFromJsonException)\b',
        Directive(keyword: 'import', :final uri) => _declaredIn(uri),
        _ => null,
      };
      if (names == null || !before.contains(RegExp(names)) || after.contains(RegExp(names))) {
        continue;
      }
      // 连同所在的行和多出来的空行一起删除
      final start = source.lastIndexOf('\n', directive.start) + 1;
      var end = source.indexOf('\n', directive.end) + 1;
      if (end == 0) end = source.length;
      if (start == 0 || source.substring(0, start).endsWith('\n\n')) {
        while (source.startsWith('\n', end)) {
          end++;
        }
      }
      result = result.replaceRange(start, end, '');
    }
    return result;
  }

  /// 匹配 [uri] 对应的文件中任一类型名的正则，不是 [modelsDir] 下的文件时为 null。
  String? _declaredIn(String uri) {
    final prefix = '${project.packageUri(modelsDir)}/';
    final file = p.posix.normalize(uri.startsWith(prefix) ? uri.substring(prefix.length) : uri);
    final names = [
      for (final MapEntry(key: name, value: d) in declarations.entries)
        if (d.file == file) name,
    ];
    return names.isEmpty ? null : '\\b(?:${names.join('|')})\\b';
  }
}

/// 任一模型的 [nestedModelNote]。
final _nestedNote = RegExp('^${nestedModelNote(r'\w+')}\$');

List<String> _docLines(String source, SourceClass cls) =>
    source.substring(docStart(source, cls), cls.start).trimRight().split('\n');

/// 添加 part，已有时原样返回；[source] 中至少已有一个 import。
String _addPart(String source, String uri) {
  final directives = parseDirectives(source);
  if (directives.any((d) => d.keyword == 'part' && d.uri == uri)) return source;
  var end = source.indexOf('\n', directives.last.end);
  if (end < 0) end = source.length;
  final gap = directives.last.keyword == 'part' ? '\n' : '\n\n';
  return source.replaceRange(end, end, "${gap}part '$uri';");
}

/// 去掉注释、字符串和文件开头指令后的代码。
String _withoutDirectives(String source) {
  var code = maskSource(source);
  for (final directive in parseDirectives(source).reversed) {
    code = code.replaceRange(directive.start, directive.end, '');
  }
  return code;
}
