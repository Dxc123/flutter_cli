import '../cli_codegen/change_set.dart';
import '../cli_codegen/command_args.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/json_model.dart';
import '../cli_codegen/json_source.dart';
import '../cli_codegen/library_names.dart';
import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import 'model_library.dart';
import 'model_render.dart';
import 'model_request.dart';
import 'request_models.dart';

/// `generate model[:<名称>] [on <模块>] with <文件.json> | from <网址>`：根据 JSON 生成模型。
///
/// 接口实体写入 `lib/core/models/api_<模块>_entity.dart`，业务模型写入 `<模块>_models.dart`，
/// 并在 index.dart 中导出；[entity] 为 false 时只生成业务模型，由它直接解析 JSON。
/// 名称以 _request 结尾时同 [runGenerateRequest]。
///
/// [fetch] 获取 `from` 网址的内容；[runBuildRunner] 在写入后执行，不传时只提示要执行的命令，
/// 没有改动时不执行。生成成功或用户取消覆盖时返回 true，[runBuildRunner] 失败时返回 false。
Future<bool> runRiverpodGenerateModel(
  FlutterProject project,
  CommandArgs args, {
  bool entity = true,
  Confirm confirm = askUser,
  FetchJson fetch = fetchJson,
  Future<bool> Function()? runBuildRunner,
}) async {
  args.rejectExtra();
  final source = JsonSource.parse(args);
  final name = args.name != null ? args.requireName('模型名') : source.defaultName();
  final changes = ChangeSet(project);
  if (isRequestModel(name)) {
    _addRequest(changes, await source.load(fetch), name: name);
  } else {
    final domain = args.on ?? name;
    if ('$modelsDir/${domain}_models.dart' == requestModelsPath) {
      throw const FormatException('$requestModelsPath 用于存放入参模型，请换一个模块名');
    }
    if (_entityName.hasMatch(checkModelClass(name))) {
      throw const FormatException('模型名用业务名称即可，如 user，对应的实体是 ApiUserEntity');
    }
    _addModels(changes, await source.load(fetch), name: name, domain: domain, entity: entity);
  }
  return _apply(changes, confirm: confirm, runBuildRunner: runBuildRunner);
}

/// `generate request with <文件.json> | from <网址>`：根据 JSON 生成入参模型。
///
/// 写入 `lib/core/models/api_request_models.dart`，类名由字段组合决定，已有时直接使用。
/// 参数和返回值同 [runRiverpodGenerateModel]。
Future<bool> runGenerateRequest(
  FlutterProject project,
  CommandArgs args, {
  Confirm confirm = askUser,
  FetchJson fetch = fetchJson,
  Future<bool> Function()? runBuildRunner,
}) async {
  args.rejectExtra();
  if (args.name != null || args.on != null) {
    throw const FormatException('入参模型的类名和文件是固定的，不需要写名称和 on，'
        '用法: generate request with <文件.json> | from <网址>');
  }
  final changes = ChangeSet(project);
  _addRequest(changes, await JsonSource.parse(args).load(fetch));
  return _apply(changes, confirm: confirm, runBuildRunner: runBuildRunner);
}

void _addRequest(ChangeSet changes, Object? json, {String? name}) {
  final [className, ...nested] = addRequestModels(changes, json);
  logInfo('${name == null ? '入参模型' : '$name 是入参模型，按字段组合命名'}: $className'
      '（$requestModelsPath）');
  if (nested.isNotEmpty) logInfo('嵌套的入参模型: ${nested.join('、')}');
}

/// 接口实体的类名，业务模型不能使用。
final _entityName = RegExp(r'^Api\w+Entity$');

void _addModels(
  ChangeSet changes,
  Object? json, {
  required String name,
  required String domain,
  required bool entity,
}) {
  final project = changes.project;
  final library = ModelLibrary.read(project);
  final rootClass = pascalCase(name);
  final entityFile = 'api_${domain}_entity.dart';
  final modelFile = '${domain}_models.dart';
  for (final (className, file) in [
    (rootClass, modelFile),
    if (entity) (entityClassName(rootClass), entityFile),
  ]) {
    final existing = library.declarations[className];
    if (existing != null && (existing.file != file || existing.cls == null)) {
      throw CliException('类 $className 已在 $modelsDir/${existing.file} 中声明，请换一个模型名');
    }
  }

  final (samples, wrappers) = unwrapSamples(json, isRequest: false);
  final notes = {
    for (final wrapper in wrappers)
      switch (wrapper) {
        Wrapper.envelope => '外层是统一响应（ApiResponse），已按其中的 data 生成模型',
        Wrapper.page => '外层是分页结构，已按 list 的元素生成模型；total 等分页字段请在 DataSource 中解析',
        Wrapper.notPage => '有 list 和 total，但还有其他业务字段，未按分页结构拆开',
      },
  };
  final owned = library.ownedBy(rootClass, {entityFile, modelFile});
  final reused = <String, String?>{}; // 复用的业务模型 → 对应的实体
  final models = inferModels(
    name,
    samples,
    isRequest: false,
    reserved: riverpodLibraryNames,
    // 其他模型变化后，这个模型的字段类型保持不变
    currentClass: library.nestedClassOf,
    resolve: (className, snake, _, samples) {
      if (_entityName.hasMatch(className)) return null;
      bool isFree(String name) => !library.declarations.containsKey(name) || owned.contains(name);
      // 不生成实体时也避开已有的实体，两种方式得到的类名相同
      if (isFree(className) && isFree(entityClassName(className))) {
        return (reuse: false, snake: snake);
      }
      final entityClass = library.entityOf(className);
      if (entity ? entityClass == null : !library.parsesJson(className)) return null;
      final existing = '已有的类 $className（${library.declarations[className]!.file}）';
      final mismatches = library.mismatches(className, samples);
      if (mismatches.isNotEmpty) {
        notes.add('没有复用$existing，与 JSON 不一致的字段: ${mismatches.join('、')}');
        return null;
      }
      reused[className] = entityClass;
      notes.add('复用$existing');
      return (reuse: true, snake: snake);
    },
  );
  if (libraryNameWarning(rootClass, reserved: riverpodLibraryNames) case final warning?) {
    notes.add(warning);
  }
  if (!entity) _checkFromEntity(library, models.keys);

  // 复用的类与新生成的类不在同一个文件时需要导入
  Set<String> importsOf(Iterable<String> classNames, String file) =>
      {for (final className in classNames) library.declarations[className]!.file}..remove(file);

  final explicitNames = usesFieldRename(project);
  final warnings = <String>{};
  if (entity) {
    library.write(
      changes,
      entityFile,
      {
        for (final InferredModel(:className, :fields) in models.values)
          entityClassName(className): renderEntity(entityClassName(className), fields,
              explicitNames: explicitNames,
              entityOf: (className) => reused[className] ?? entityClassName(className)),
      },
      rootClass: entityClassName(rootClass),
      isEntity: true,
      generated: true,
      imports: importsOf(reused.values.nonNulls, entityFile),
      warnings: warnings,
    );
    exportFromIndex(changes, modelsIndexPath, entityFile);
  }
  library.write(
    changes,
    modelFile,
    {
      for (final InferredModel(:className, :fields) in models.values)
        className: entity
            ? renderModel(className, fields)
            : renderFlatModel(className, fields, explicitNames: explicitNames),
    },
    rootClass: rootClass,
    isEntity: false,
    generated: !entity,
    imports: {...importsOf(reused.keys, modelFile), if (entity) entityFile},
    warnings: warnings,
  );
  exportFromIndex(changes, modelsIndexPath, modelFile);

  final entityRoot = entityClassName(rootClass);
  final generated = {
    for (final className in models.keys) ...[className, if (entity) entityClassName(className)],
  };
  final unused = library.onlyUsedBy(
      generated,
      {
        if (library.declarations[entityRoot]?.file == entityFile) entityRoot,
        ...owned,
      }.difference({...generated, ...reused.keys, ...reused.values}));
  if (unused.isNotEmpty) {
    notes.add('以前生成的 ${unused.join('、')} 这次没有用到，已保留；不再需要时请手动删除');
  }
  notes.forEach(logInfo);
  warnings.forEach(logWarning);
}

/// 业务模型 [classNames] 改为直接解析 JSON 后没有 fromEntity；还有其他类使用时抛出 [CliException]。
void _checkFromEntity(ModelLibrary library, Iterable<String> classNames) {
  for (final className in classNames) {
    final users = [
      for (final user in library.usersOf('$className.fromEntity'))
        if (!classNames.contains(user)) '$user（${library.declarations[user]!.file}）',
    ];
    if (users.isNotEmpty) {
      throw CliException('${users.join('、')}使用了 $className.fromEntity，--no-entity 会去掉它。'
          '请先用 --no-entity 重新生成这些模型，或删除不再需要的类');
    }
  }
}

/// 写入 [changes]，有 `*.g.dart` 需要更新时执行 [runBuildRunner]。
Future<bool> _apply(
  ChangeSet changes, {
  required Confirm confirm,
  required Future<bool> Function()? runBuildRunner,
}) async {
  final project = changes.project;
  if (changes.contents.isEmpty) {
    logInfo('没有需要修改的内容');
    return true;
  }
  final part = RegExp(r'''^part\s+['"].+\.g\.dart['"]''', multiLine: true);
  final needsBuild = [
    for (final MapEntry(key: path, value: content) in changes.contents.entries) ...[
      content,
      project.read(path) ?? '', // 去掉了 part 时，也要由 build_runner 删除旧的 *.g.dart
    ],
  ].any(part.hasMatch);
  if (!changes.apply(confirm: confirm) || !needsBuild) return true;

  warnMissingModelDependencies(project);
  if (runBuildRunner != null) return runBuildRunner();
  logInfo('请执行以下命令生成 *.g.dart：');
  logInfo('  ${project.exists('.fvmrc') ? 'fvm ' : ''}'
      'dart run build_runner build --delete-conflicting-outputs');
  return true;
}
