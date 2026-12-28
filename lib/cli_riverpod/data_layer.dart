/// `core/api` → DataSource →（可选）Repository → 依赖 Provider（规范第 6 – 9 节）。
library;

import '../cli_codegen/change_set.dart';
import '../cli_codegen/feature_support.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/source_editor.dart';
import '../scaffold_templates.g.dart';
import 'conventions.dart';
import 'request_models.dart';

const jsonMap = 'Map<String, dynamic>';
const _storageKeysPath = 'lib/core/storage/storage_keys.dart';

/// 常见的 SDK 类型所在的库。
const _sdkTypes = {
  'File': 'dart:io',
  'Directory': 'dart:io',
  'Uint8List': 'dart:typed_data',
  'ByteData': 'dart:typed_data',
};

/// 不需要导入的类型。
const _coreTypes = {
  'Future', 'Stream', 'List', 'Map', 'Set', 'Iterable', 'String', 'Object', 'Null', 'Never', //
  'DateTime', 'Duration', 'Uri', 'BigInt', 'Function', 'Exception', 'Error', 'Type', 'Record',
};

/// 渲染 `scaffold_templates/riverpod/` 中的模板；值为空的占位符独占一行时去掉该行。
String renderRiverpod(String template, Map<String, String> values) {
  var content = scaffoldTemplates['riverpod']!['$template.template']!;
  for (final MapEntry(:key, :value) in values.entries) {
    if (value.isEmpty) content = content.replaceAll('{{$key}}\n', '');
    content = content.replaceAll('{{$key}}', value);
  }
  return content.trimLeft();
}

/// 数据源中的一个请求方法：分页列表，或按 [param] 查询的单个对象。
class DataMethod {
  const DataMethod._(this.prefix, this.param, this.models);

  /// [prefix] 为接口在模块内的名称（小写蛇形），与模块同名时为空；[models] 为可能的业务模型类名。
  const DataMethod.list(String prefix, List<String> models) : this._(prefix, null, models);

  const DataMethod.detail(String prefix, List<String> models, {String param = 'id'})
      : this._(prefix, param, models);

  final String prefix;
  final String? param;
  final List<String> models;

  bool get isList => param == null;

  /// coupon → fetchCouponList / fetchCouponDetail
  String get name => 'fetch${pascalCase(prefix)}$_suffix';

  /// core/api 中的常量名：couponList / couponDetail。
  String get api => camelCase('${prefix}_${_suffix.toLowerCase()}');

  /// 接口路径中模块之后的部分：coupon/list。
  String get path => [if (prefix.isNotEmpty) kebabCase(prefix), _suffix.toLowerCase()].join('/');

  String get _suffix => isList ? 'List' : 'Detail';

  /// 接口的入参和对应的值。
  Map<RequestField, String> get request => isList
      ? const {RequestField('page', 'int'): 'page', RequestField('pageSize', 'int'): '20'}
      : {RequestField(param!, 'String'): param!};

  String signature(String type) => isList
      ? 'Future<List<$type>> $name({required int page})'
      : 'Future<$type> $name(String $param)';

  /// 已有的 [declaration] 能按生成的方式调用时，返回其中的数据类型，否则返回 null。
  String? typeOf(String declaration) {
    final parameters = isList
        // 除 page 外没有其他必填参数
        ? r'\(\{(?!.*\brequired\b(?! int page\b)).*\bint page\b.*\}\)'
        : r'\(String \w+(?:, ?[\[{](?!.*\brequired\b).*[\]}])?,? ?\)';
    final match = RegExp('^${isList ? 'Future<List<(.+)>>' : 'Future<(.+)>'} $name$parameters\$')
        .firstMatch(declaration);
    return match?[1];
  }
}

/// 页面从哪里取数据：[provider] 为依赖 Provider 的变量名，[type] 为它提供的类。
typedef DataAccess = ({String provider, String providerPath, String type, String typePath});

/// 一个模块（[module]）中名为 [name] 的数据层文件。
class DataLayer {
  DataLayer(this.changes, this.conventions, {required this.module, required this.name});

  final ChangeSet changes;
  final RiverpodConventions conventions;
  final String module;
  final String name;

  FlutterProject get _project => changes.project;
  String get _pascal => pascalCase(name);
  String get _providers => 'lib/features/$module/providers';

  String get apiPath => 'lib/core/api/${name}_api.dart';
  String get remotePath => '$_providers/datasources/${name}_remote_data_source.dart';
  String get localPath => '$_providers/datasources/${name}_local_data_source.dart';
  String get repositoryPath => '$_providers/repositories/${name}_repository.dart';

  /// 组装 DataSource / Repository 的 Provider 所在的文件，整个模块共用一个。
  String get dependencyPath => '$_providers/${module}_repository_provider.dart';

  String get remoteType => '${_pascal}RemoteDataSource';
  String get repositoryType => '${_pascal}Repository';

  /// 准备好接口路径类和其中的 [methods]。
  void ensureApi(List<DataMethod> methods) {
    final type = '${_pascal}Api';
    final other = visibleDeclaration(_project, apiIndexPath, type,
        keyword: 'export', except: {apiPath});
    if (other != null) throw CliException('$other 中已有同名的 $type，请换一个名称');

    if (!changes.exists(apiPath)) {
      changes.create(apiPath, renderRiverpod('api', {'name': name, 'Name': _pascal}));
    }
    final source = changes.read(apiPath)!;
    final constants = <String, String>{};
    for (final method in methods) {
      final existing = memberDeclaration(source, type, method.api);
      if (existing == null) {
        final subject = method.prefix.isEmpty ? name : method.prefix;
        constants[method.api] = '  /// $subject ${method.isList ? '列表（分页）' : '详情'}，POST\n'
            "  static const String ${method.api} = '/${kebabCase(name)}/${method.path}';";
      } else if (!existing.startsWith('static') || existing.contains('(')) {
        throw CliException('$apiPath 中已有 $existing，不能作为接口路径常量使用。请先改名，或换一个名称');
      }
    }
    if (constants.isNotEmpty) {
      final code = constants.values.join('\n\n');
      changes.edit(apiPath, (source) => appendToClass(source, type, code, blankLine: true),
          manualStep: '在 class $type 中添加:\n$code');
    }
    exportFromIndex(changes, apiIndexPath, '${name}_api.dart');
  }

  /// 准备好远端数据源、它的 Provider 和 [methods]，返回各方法的数据类型。
  Map<DataMethod, String> ensureRemote(List<DataMethod> methods) {
    final apiClientPath = conventions.apiClientPath;
    if (!changes.exists(remotePath)) {
      changes.create(
          remotePath,
          renderRiverpod('remote_data_source', {
            'imports': conventions.imports(remotePath, files: [apiClientPath]),
            'name': name,
            'Name': _pascal,
          }));
    }
    final source = changes.read(remotePath)!;
    final types = <DataMethod, String>{};
    final missing = <DataMethod>[];
    for (final method in methods) {
      final existing = memberDeclaration(source, remoteType, method.name);
      final model = conventions.model(method.models);
      if (existing == null) {
        types[method] = model ?? jsonMap;
        missing.add(method);
        if (model == null) _suggestModel(method.models.first);
        continue;
      }
      final type = _typeOf(method, existing, remotePath);
      types[method] = type == jsonMap && model != null && _useModel(method, model) ? model : type;
    }
    if (missing.isNotEmpty) {
      ensureApi(missing);
      for (final method in missing) {
        ensureRequestModel(changes, method.request.keys.toList(), parseInt: true);
      }
      final code = [for (final method in missing) _method(method, types[method]!)];
      changes.edit(remotePath, (source) => _addRemoteMethods(source, missing, code),
          manualStep: '在 class $remoteType 中用 ApiClient 添加:\n${code.map((c) => c('_client')).join('\n\n')}');
    }
    _updateImplementers(
      remoteType,
      remotePath,
      {for (final method in methods) method.name: method.signature(types[method]!)},
      added: missing.map((method) => method.name),
    );
    _ensureRemoteProvider();
    return types;
  }

  void _ensureRemoteProvider() => _ensureProvider(
        type: remoteType,
        typePath: remotePath,
        argument: 'apiClientProvider',
        argumentPath: conventions.apiClientProviderPath,
      );

  /// 准备好远端数据源和其中的列表、详情方法。
  void ensureRemoteDefaults() => ensureRemote([
        DataMethod.list('', [_pascal]),
        DataMethod.detail('', ['${_pascal}Detail', _pascal]),
      ]);

  /// 已有方法 [declaration] 的数据类型；不能按生成的方式调用时抛出 [CliException]。
  String _typeOf(DataMethod method, String declaration, String path) =>
      method.typeOf(declaration) ??
      (throw CliException('$path 中已有 $declaration，与要生成的 '
          '${method.signature(jsonMap)} 不同。请换一个名称'));

  void _suggestModel(String className) {
    final model = snakeCase(className);
    changes.note('没有找到业务模型 $className，暂用 $jsonMap。用 cli generate model:$model'
        '${model == module ? '' : ' on $module'} 生成后，重新执行本命令会换成该模型');
  }

  /// 没有模型时生成的 [method] 用 Map 表示数据；没有改过时换成 [model]，返回是否已替换。
  bool _useModel(DataMethod method, String model) {
    if (!isGenerated(method, jsonMap)) {
      changes.note('已有模型 $model，但 $remotePath 中的 ${method.name} 改动过，仍使用 $jsonMap');
      return false;
    }
    String import(String source, String from) =>
        conventions.addModelImports(source, from: from, names: [model]);
    changes.edit(remotePath, (source) {
      final client = _clientField(source)!;
      return import(
          source.replaceFirst(_method(method, jsonMap)(client), _method(method, model)(client)),
          remotePath);
    }, manualStep: '');
    final signature = method.signature(jsonMap);
    if (changes.read(repositoryPath)?.contains(signature) ?? false) {
      changes.edit(
          repositoryPath,
          (source) =>
              import(source.replaceAll(signature, method.signature(model)), repositoryPath),
          manualStep: '');
    }
    changes.note('${method.name} 的数据类型换成了 $model，使用它的其他页面请一并修改');
    return true;
  }

  /// 远端数据源中的 [method] 与生成的写法相同，没有改过。
  bool isGenerated(DataMethod method, String type) {
    final source = changes.read(remotePath)!;
    final client = _clientField(source);
    return client != null && source.contains(_method(method, type)(client));
  }

  /// 远端数据源的 Provider 只依赖 apiClientProvider，测试中替换 Dio 即可。
  bool get remoteDependsOnClientOnly {
    final (:name, :path) = _provider(remoteType);
    return RegExp('\\b$name\\s*=\\s*Provider[^(]*\\(\\s*\\(\\w+\\)\\s*=>\\s*'
            '$remoteType\\(\\s*\\w+\\.watch\\(\\s*apiClientProvider\\s*\\)\\s*,?\\s*\\)')
        .hasMatch(maskSource(changes.read(path)!));
  }

  /// 远端数据源中保存 ApiClient 的字段名。
  String? _clientField(String source) {
    final body = classBody(source, remoteType);
    return body == null
        ? null
        : RegExp(r'\bApiClient\s+(\w+)\s*;')
            .firstMatch(maskSource(source).substring(body.$1, body.$2))?[1];
  }

  String? _addRemoteMethods(
      String source, List<DataMethod> methods, List<String Function(String client)> code) {
    final client = _clientField(source);
    if (client == null) return null;
    final members = code.map((method) => method(client)).join('\n\n');
    // core/api/index.dart 也导出入参模型时，不必为它再导入 core/models
    final names = {
      for (final m in RegExp(r'\b(?:parseList|asJsonMap|\w+(?=\.fromJson\b)|ApiRequest\w+)\b')
          .allMatches(members))
        if (!m[0]!.startsWith('ApiRequest') || !apiExportsRequestModels(changes)) m[0]!,
    };
    final files = [apiIndexPath, if (methods.any((m) => !m.isList)) conventions.errorPath];
    return conventions.addModelImports(
        files.fold<String>(appendToClass(source, remoteType, members, blankLine: true)!,
            (s, file) => conventions.addFileImport(s, from: remotePath, file: file)),
        from: remotePath,
        names: names);
  }

  /// 构造入参模型的代码，如 `ApiRequestIdModel(id: id)`。
  String _request(DataMethod method) {
    final model = requestClassName(method.request.keys.map((field) => field.name));
    final source = changes.read(requestModelsPath) ?? '';
    final arguments = [
      for (final MapEntry(key: field, :value) in method.request.entries)
        requestArgument(source, model, field, value),
    ];
    return '$model(${arguments.join(', ')})';
  }

  /// 接口中 [method] 的参数是 int，页面传入的字符串要先转换。
  bool sendsInt(DataMethod method) => _request(method).contains('int.parse(');

  /// 数据源方法的源码，参数为 ApiClient 字段名。
  String Function(String client) _method(DataMethod method, String type) {
    final request = '${_request(method)}.toJson()';
    final api = '${_pascal}Api.${method.api}';
    final fromJson = type == jsonMap ? null : '$type.fromJson';
    if (method.isList) {
      final parser = conventions.hasParser('parseList', 2)
          ? 'parseList(raw, ${fromJson ?? '(json) => json'})'
          : fromJson == null
              ? '(raw as List).cast<$jsonMap>()'
              : '[for (final json in raw as List) $fromJson(json as $jsonMap)]';
      return (client) => '''
  /// 分页列表，[page] 从 1 开始
  ${method.signature(type)} async {
    final response = await $client.request<List<$type>>(
      $api,
      data: $request,
      parser: (raw) => $parser,
    );
    return response.data ?? const [];
  }''';
    }
    final json = conventions.hasParser('asJsonMap', 1) ? 'asJsonMap(raw)' : 'raw as $jsonMap';
    final kind = conventions.errorKind(const ['server', 'parsing', 'unknown']) ??
        (throw CliException('${conventions.errorPath} 的 AppErrorKind 中没有 server、parsing 或 unknown，'
            '生成的代码用它表示接口没有返回数据'));
    return (client) => '''
  ${method.signature(type)} async {
    final response = await $client.request<$type>(
      $api,
      data: $request,
      parser: (raw) => ${fromJson == null ? json : '$fromJson($json)'},
    );
    final data = response.data;
    if (data == null) throw const AppError(AppErrorKind.$kind);
    return data;
  }''';
  }

  /// 本地数据源：通过 SettingsStore 读写一个字符串。
  void createLocal() {
    const storePath = 'lib/core/storage/settings_store.dart';
    final store = _project.read(storePath) ?? '';
    final provider = conventions.findProvider('lib/core/storage', 'preferencesProvider');
    if (provider == null || !['read', 'write', 'remove'].every((m) => classHasMember(store, 'SettingsStore', m))) {
      throw const CliException('$storePath 中需要有 SettingsStore（read / write / remove）和 '
          'preferencesProvider，本地数据源通过它们读写。可参考 cli create project:<名称> -t riverpod 生成的项目');
    }
    final key = camelCase(name);
    if (dartKeywords.contains(key)) throw FormatException('名称不能是 Dart 关键字: "$name"');
    changes.create(
        localPath,
        renderRiverpod('local_data_source', {
          'imports': conventions.imports(localPath, files: [storePath, _storageKeysPath]),
          'name': name,
          'Name': _pascal,
          'field': key,
        }));
    final keys = changes.read(_storageKeysPath) ?? '';
    if (!classHasMember(keys, 'StorageKeys', key)) {
      final used = stringConstants(keys, 'StorageKeys').values;
      // 与其他数据的 key 相同会互相覆盖
      final value = used.contains(name) ? '${name}_cache' : name;
      final constant = stringConstant(keys, key, value);
      changes.edit(_storageKeysPath, (source) => appendToClass(source, 'StorageKeys', constant),
          manualStep: '在 class StorageKeys 中添加:\n$constant');
    } else if (!_project.exists(localPath)) {
      throw CliException('StorageKeys.$key 已被其他数据使用，请换一个名称');
    }
    _ensureProvider(
      type: '${_pascal}LocalDataSource',
      typePath: localPath,
      argument: 'preferencesProvider',
      argumentPath: provider,
    );
  }

  /// 仓库接口、`Api…Repository` 实现和 Provider；数据源不存在时一并创建。
  ///
  /// 已有的仓库补上数据源中新增的方法；[only] 不为空时只补这一个方法。
  void ensureRepository({String? only}) {
    final local = '${_pascal}LocalDataSource';
    if (!changes.exists(remotePath)) {
      if (changes.exists(localPath)) {
        throw CliException('$name 只有本地数据源 $local，仓库转发的是远端数据源的方法。'
            '请先执行 cli create datasource:$name${name == module ? '' : ' on $module'}，'
            '或直接使用 ${_provider(local).name}');
      }
      ensureRemoteDefaults();
    }
    _ensureRemoteProvider();
    final methods = futureMethods(changes.read(remotePath)!, remoteType);
    if (!changes.exists(repositoryPath)) {
      if (methods.isEmpty) {
        throw CliException('$remotePath 中没有返回 Future 的公开方法，仓库没有内容可以转发');
      }
      changes.create(
          repositoryPath,
          renderRiverpod('repository', {
            'imports': conventions.imports(repositoryPath, files: [remotePath]),
            'name': name,
            'Name': _pascal,
          }));
      _suggestRepository(hasLocal: changes.exists(localPath));
    }
    _forwardMethods({
      for (final MapEntry(key: name, value: declaration) in methods.entries)
        if (only == null || name == only) name: declaration,
    });
    if (classBody(changes.read(repositoryPath)!, 'Api$repositoryType') == null) {
      // 用户自己的仓库，不知道怎么创建
      if (_findProvider(repositoryType) == null) {
        changes.note('⚠️ 请在 $dependencyPath 中添加 ${_provider(repositoryType).name}，'
            '用 $repositoryType 的实现类创建');
      }
      return;
    }
    final remote = _provider(remoteType);
    _ensureProvider(
      type: repositoryType,
      typePath: repositoryPath,
      creates: 'Api$repositoryType',
      argument: remote.name,
      argumentPath: remote.path,
    );
  }

  /// 新建仓库后需要用户决定的事：已有页面改用仓库，接入本地数据源。
  void _suggestRepository({required bool hasLocal}) {
    final remote = _provider(remoteType);
    // 声明它的文件也可能在使用它
    final uses = RegExp('\\b${remote.name}\\b');
    final direct = [
      for (final path in filesMentioning(changes, remote.name))
        if (path.startsWith('lib/') &&
            path != dependencyPath &&
            (path != remote.path || uses.allMatches(maskSource(changes.read(path)!)).length > 1))
          path,
    ];
    if (direct.isNotEmpty) {
      changes.note('以下文件仍直接使用 ${remote.name}，需要经过仓库时请改用 '
          '${_provider(repositoryType).name}:\n${direct.map((path) => '  - $path').join('\n')}');
    }
    if (hasLocal) {
      changes.note('Api$repositoryType 没有使用 ${_pascal}LocalDataSource，需要缓存时请自行接入');
    }
  }

  /// 在仓库的接口和实现中补上转发 [methods]（方法名 → 声明）的方法。
  void _forwardMethods(Map<String, String> methods) {
    final source = changes.read(repositoryPath)!;
    final missing = {
      for (final MapEntry(key: name, value: declaration) in methods.entries)
        if (!classHasMember(source, repositoryType, name)) name: declaration,
    };
    if (missing.isNotEmpty) _forwardMissing(missing);
    if (missing.isEmpty || changes.read(repositoryPath) != source) {
      _updateImplementers(repositoryType, repositoryPath, methods, added: missing.keys);
    }
  }

  void _forwardMissing(Map<String, String> missing) {
    final field = _remoteField(changes.read(repositoryPath)!);
    String forward(String name, String declaration) {
      final parameters = declaration.substring(declaration.indexOf(' $name(') + name.length + 1);
      final call = '${field ?? '_remote'}.$name(${_arguments(parameters)});';
      final line = '  $declaration => $call';
      return '  @override\n${line.length <= 100 ? line : '  $declaration =>\n      $call'}';
    }

    final declarations = missing.values.map((d) => '  $d;').join('\n\n');
    final forwards = missing.entries.map((e) => forward(e.key, e.value)).join('\n\n');
    changes.edit(repositoryPath, (source) {
      if (field == null || !isAbstractClass(source, repositoryType)) return null;
      final contract = appendToClass(source, repositoryType, declarations, blankLine: true)!;
      final result = appendToClass(contract, 'Api$repositoryType', forwards, blankLine: true)!;
      return _importTypes(
          _externalImports(missing.values).fold(result,
              (s, uri) => addImport(s, uri, packageName: _project.packageName)),
          from: repositoryPath,
          signatures: missing.values);
    },
        manualStep: '在 $repositoryType 中添加:\n$declarations\n'
            '并在它的实现类中添加:\n$forwards');
  }

  /// 沿用已有的 Provider、不改数据源和仓库时，检查其他实现它们的类是否还缺少 [method]。
  void checkImplementers(DataMethod method) {
    for (final (type, path) in [(remoteType, remotePath), (repositoryType, repositoryPath)]) {
      final source = changes.read(path);
      if (source == null) continue;
      if (futureMethods(source, type)[method.name] case final declaration?) {
        _updateImplementers(type, path, {method.name: declaration}, added: const []);
      }
    }
  }

  /// 其他实现 [type] 的类（如测试中手写的 Fake）缺少 [methods]（方法名 → 声明）时也要补上，包括上次执行时
  /// 提示过、还没有处理的。[added] 为这次新增的方法。
  void _updateImplementers(String type, String typePath, Map<String, String> methods,
      {required Iterable<String> added}) {
    if (!_project.exists(typePath)) return;
    // 原有的方法可能改动过，以源码中的声明为准
    final declarations = futureMethods(changes.read(typePath)!, type);
    methods = methods.map((name, value) => MapEntry(name, declarations[name] ?? value));
    addToImplementers(
      changes,
      type,
      {
        for (final MapEntry(key: name, value: declaration) in methods.entries)
          name: '  @override\n  $declaration async => throw UnimplementedError();',
      },
      except: {'Api$repositoryType'},
      declared: methods.keys.toSet().difference(added.toSet()),
      addImports: (source, path, code) => _importTypes(source, from: path, signatures: [code]),
    );
  }

  /// 在 [from] 的源码中导入数据源方法的 [signatures] 用到的项目内的类。
  String _importTypes(String source,
      {required String from, required Iterable<String> signatures}) {
    final paths = {for (final name in _typeNames(signatures)) name: _typePath(remotePath, name)};
    return conventions.addModelImports(
        paths.values.nonNulls.where((path) => path != modelsIndexPath).fold(
            source, (s, file) => conventions.addFileImport(s, from: from, file: file)),
        from: from,
        names: paths.keys.where((name) => paths[name] == modelsIndexPath));
  }

  /// 数据源方法的 [signatures] 用到 SDK 或三方包中的类型时，仓库需要的 import。
  Set<String> _externalImports(Iterable<String> signatures) {
    final types = [
      for (final type in _typeNames(signatures))
        if (!_coreTypes.contains(type) && _typePath(remotePath, type) == null) type,
    ];
    return {
      for (final type in types)
        if (_sdkTypes[type] case final library?)
          library
        else
          // 不解析三方包，照搬数据源中的 import
          for (final d in parseDirectives(changes.read(remotePath)!))
            if (d.keyword == 'import' &&
                d.uri.startsWith('package:') &&
                !d.uri.startsWith('package:${_project.packageName}/'))
              d.uri,
    };
  }

  /// `Api…Repository` 中保存远端数据源的字段名；仓库不是这种写法时返回 null。
  String? _remoteField(String source) {
    final body = classBody(source, 'Api$repositoryType');
    return body == null
        ? null
        : RegExp('\\b$remoteType\\s+(\\w+)\\s*;')
            .firstMatch(maskSource(source).substring(body.$1, body.$2))?[1];
  }

  /// 准备好 [method]，返回页面取数据的入口和数据类型：模块有仓库时用仓库，否则直接用数据源。
  (DataAccess, String) ensureMethod(DataMethod method) {
    final type = ensureRemote([method])[method]!;
    final repository = changes.read(repositoryPath);
    if (repository != null &&
        isAbstractClass(repository, repositoryType) &&
        _remoteField(repository) != null) {
      ensureRepository(only: method.name);
      final declaration =
          memberDeclaration(changes.read(repositoryPath)!, repositoryType, method.name)!;
      return (
        _access(repositoryType, repositoryPath),
        _typeOf(method, declaration, repositoryPath),
      );
    }
    return (_access(remoteType, remotePath), type);
  }

  DataAccess _access(String type, String typePath) {
    final (:name, :path) = _provider(type);
    return (provider: name, providerPath: path, type: type, typePath: typePath);
  }

  /// 模块中已有的、提供 [type] 的 Provider。
  ({String name, String path})? _findProvider(String type) => conventions.findProviderOf(
      _providers, type,
      name: '${type[0].toLowerCase()}${type.substring(1)}Provider');

  /// 提供 [type] 的 Provider；还没有时为 [_ensureProvider] 要添加的。
  ({String name, String path}) _provider(String type) =>
      _findProvider(type) ??
      (name: '${type[0].toLowerCase()}${type.substring(1)}Provider', path: dependencyPath);

  /// [signatures] 中的类型所在的文件：[from]（声明这些方法的文件）能用到的项目内的类。
  Set<String> typePaths(String from, Iterable<String> signatures) =>
      _typeNames(signatures).map((name) => _typePath(from, name)).nonNulls.toSet();

  static Set<String> _typeNames(Iterable<String> signatures) => {
        for (final signature in signatures)
          for (final m in RegExp(r'\b[A-Z]\w*').allMatches(maskSource(signature))) m[0]!,
      };

  String? _typePath(String from, String name) => classBody(changes.read(from)!, name) != null
      ? from
      : conventions.modelsExport(name) != null
          ? modelsIndexPath
          : visibleDeclaration(_project, from, name);

  /// 在 [dependencyPath] 中添加 `<type>Provider`；模块中已有提供 [type] 的 Provider 时不处理。
  void _ensureProvider({
    required String type,
    required String typePath,
    required String argument,
    required String argumentPath,
    String? creates,
  }) {
    if (_findProvider(type) != null) return;
    final variable = _provider(type).name;
    if (!takesOneArgument(changes.read(typePath)!, creates ?? type)) {
      throw CliException('$typePath 中 ${creates ?? type} 的构造参数改动过，不知道怎么创建。'
          '请先在 $dependencyPath 中添加 $variable，再重新执行');
    }
    if (!changes.exists(dependencyPath)) {
      changes.create(dependencyPath, "import '${conventions.riverpodImport}';\n");
    }
    final autoDispose = isAutoDispose(changes.read(argumentPath)!, argument) ? '.autoDispose' : '';
    final code = 'final $variable = Provider$autoDispose<$type>(\n'
        '  (ref) => ${creates ?? type}(ref.watch($argument)),\n'
        ');\n';
    changes.edit(dependencyPath, (source) {
      if (RegExp('\\b$variable\\s*=').hasMatch(maskSource(source))) return source;
      var result = addImport(source, conventions.riverpodImport, packageName: _project.packageName);
      for (final file in [typePath, argumentPath]) {
        if (file == dependencyPath) continue;
        result = conventions.addFileImport(result, from: dependencyPath, file: file);
      }
      return '${result.trimRight()}\n\n$code';
    }, manualStep: code);
  }
}

/// [source] 中的 Provider [name] 是 autoDispose 的；Riverpod 2.x 中常驻的 Provider 不能监听它。
bool isAutoDispose(String source, String name) =>
    RegExp('\\b$name\\s*=\\s*\\w+\\s*\\.\\s*autoDispose\\b').hasMatch(maskSource(source));

/// 用同样的参数调用时的实参：`(String id, {int page = 1})` → `id, page: page`。
String _arguments(String parameters) {
  // 参数名在默认值之前；旧式的函数参数为 `void onProgress(int sent)`
  final name = RegExp(r'(\w+)\s*(?:\([^=]*\)\s*\??)?\s*(?:=.*)?$');
  Iterable<String> names(String list) =>
      splitTopLevel(list).map((parameter) => name.firstMatch(parameter)![1]!);
  final masked = maskSource(parameters);
  return [
    for (final parameter in splitTopLevel(masked.substring(1, masked.lastIndexOf(')'))))
      if (parameter.startsWith('{'))
        for (final name in names(parameter.substring(1, parameter.length - 1))) '$name: $name'
      else if (parameter.startsWith('['))
        ...names(parameter.substring(1, parameter.length - 1))
      else
        ...names(parameter),
  ].join(', ');
}
