import '../cli_codegen/change_set.dart';
import '../cli_codegen/command_args.dart';
import '../cli_codegen/feature_support.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/generate_locales.dart';
import '../cli_codegen/json_source.dart';
import '../cli_codegen/library_names.dart';
import '../cli_codegen/source_editor.dart';
import '../cli_create_project/templates.g.dart';
import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import 'conventions.dart';
import 'data_layer.dart';
import 'request_models.dart';
import 'routes.dart';

/// `cli create <kind>:<名称>` 在 Riverpod 项目中支持的 kind（view 是 widget 的别名）。
const riverpodCreateKinds = [
  'page', 'provider', 'widget', 'view', 'datasource', 'repository', 'api', //
];

/// `cli create` 用于 Riverpod 项目的选项（规范第 9 节：不同场景使用不同类型的 Provider）。
class RiverpodCreateOptions {
  const RiverpodCreateOptions({
    this.param,
    this.sync = false,
    this.global = false,
    this.local = false,
    this.provider = true,
  });

  /// 页面 / Provider 的参数名，如 order_id；对应 family 和路径参数。
  final String? param;

  /// 表单等同步状态，用 Notifier 代替 AsyncNotifier。
  final bool sync;

  /// 全局状态，不加 autoDispose。
  final bool global;

  /// 本地数据源。
  final bool local;

  /// 为 false 时 page 只生成页面和路由。
  final bool provider;

  /// 使用了不适用于 [kind] 的选项时抛出 [FormatException]。
  void check(String kind) {
    void only(bool used, String option, List<String> kinds) {
      if (used && !kinds.contains(kind)) {
        throw FormatException('create $kind 不支持 $option，它只用于 ${kinds.join('、')}');
      }
    }

    only(param != null, '--param', const ['page', 'provider']);
    only(sync, '--sync', const ['page', 'provider']);
    only(global, '--global', const ['provider']);
    only(local, '--local', const ['datasource']);
    only(!provider, '--no-provider', const ['page']);
    if (sync && !provider) throw const FormatException('--sync 和 --no-provider 不能一起使用');
  }
}

/// 在 Riverpod 项目中生成 [CommandArgs.kind] 对应的代码。
///
/// 修改了 ARB 或 json_serializable 模型时执行 [runGenL10n]、[runBuildRunner]，不传时只提示命令。
/// 成功或用户取消覆盖时返回 true，执行上述命令失败时返回 false。参数有误抛出 [FormatException]，
/// 项目不满足条件抛出 [CliException]，两种情况都不会写入文件。
Future<bool> runRiverpodCreate(
  FlutterProject project,
  CommandArgs args, {
  RiverpodCreateOptions options = const RiverpodCreateOptions(),
  Confirm confirm = askUser,
  Future<bool> Function()? runGenL10n,
  Future<bool> Function()? runBuildRunner,
}) async {
  final kind = args.kind;
  if (!riverpodCreateKinds.contains(kind)) {
    throw FormatException('不支持的类型: "$kind"，可选: ${riverpodCreateKinds.join(' | ')}');
  }
  args.rejectExtra();
  if (args.withFile != null || args.from != null) {
    throw FormatException('create $kind 不支持 with / from');
  }
  options.check(kind);

  final conventions = RiverpodConventions(project);
  final changes = ChangeSet(project);
  final name = args.requireName(switch (kind) {
    'page' => '页面名',
    'widget' || 'view' => '组件名',
    'api' => '接口模块名',
    _ => '名称',
  });
  final module = args.on ?? name;
  DataLayer dataLayer() => DataLayer(changes, conventions, module: module, name: name);
  switch (kind) {
    case 'page' || 'provider':
      final feature = _Feature(changes, conventions, module, name, options);
      kind == 'page' ? feature.createPage() : feature.createProvider();
    case 'widget' || 'view':
      _rejectNames(name, [pascalCase(name)]);
      final dir = switch (args.on) {
        // 跨模块的业务组件放 shared，不含业务语义的放 core
        null || 'shared' => 'lib/shared/widgets',
        'core' => 'lib/core/widgets',
        final module => 'lib/features/$module/widgets',
      };
      changes.create('$dir/$name.dart', renderRiverpod('widget', {'Name': pascalCase(name)}));
    case 'datasource' when options.local:
      dataLayer().createLocal();
    case 'datasource':
      dataLayer().ensureRemoteDefaults();
    case 'repository':
      dataLayer().ensureRepository();
    case 'api':
      if (args.on != null) throw const FormatException('create api 不支持 on，接口路径统一放在 lib/core/api/');
      dataLayer().ensureApi(const [DataMethod.list('', []), DataMethod.detail('', [])]);
  }

  final usesRiverpod = changes.contents.values.any((code) => code.contains(conventions.riverpodImport));
  if (usesRiverpod && !['flutter_riverpod', 'hooks_riverpod'].any(project.hasDependency)) {
    changes.note('⚠️ pubspec.yaml 未依赖 flutter_riverpod，请执行 flutter pub add flutter_riverpod:^2.6.1');
  }
  if (changes.contents.isEmpty && changes.manualSteps.isEmpty) {
    logInfo('已是最新，没有需要改动的内容');
  }
  if (!changes.apply(confirm: confirm)) return true;

  Future<bool> step(bool needed, Future<bool> Function()? run, String command) async {
    if (!needed) return true;
    if (run != null) return run();
    logInfo('请在项目根目录执行: ${project.exists('.fvmrc') ? 'fvm ' : ''}$command');
    return true;
  }

  final needsBuild = requestModelsNeedBuild(changes);
  if (needsBuild) warnMissingModelDependencies(project);
  final generatedL10n = await step(changes.contents.keys.any((path) => path.endsWith('.arb')),
      runGenL10n, 'flutter gen-l10n');
  final generatedModels = await step(needsBuild, runBuildRunner,
      'dart run build_runner build --delete-conflicting-outputs');
  return generatedL10n && generatedModels;
}

void _rejectNames(String name, List<String> classNames) =>
    rejectLibraryNames(name, classNames, names: riverpodLibraryNames);

const _adapterPath = 'test/support/api_adapter.dart';

/// 不能用作页面参数名：Widget 的成员，以及生成的代码中用到的变量。
const _reservedParams = {
  'key', 'context', 'ref', 'build', 'createElement', 'hashCode', 'runtimeType', 'toString', //
  'toStringShort', 'noSuchMethod', 'toJson', 'state', 'data', 'error', 'response',
};

/// 一个页面及其 Provider、状态和测试。
class _Feature {
  _Feature(this.changes, this.conventions, this.module, this.name, this.options);

  final ChangeSet changes;
  final RiverpodConventions conventions;
  final String module;
  final String name;
  final RiverpodCreateOptions options;

  FlutterProject get _project => changes.project;
  String get _pascal => pascalCase(name);
  String get _provider => '${camelCase(name)}Provider';
  String get _notifierClass => '${_pascal}Notifier';
  String get _stateClass => '${_pascal}State';
  String get _pageClass => '${_pascal}Page';

  String get _dir => 'lib/features/$module';
  String get _pagePath => '$_dir/pages/${name}_page.dart';
  String get _providerPath => '$_dir/providers/${name}_provider.dart';
  String get _statePath => '$_dir/providers/models/${name}_state.dart';
  String get _testPath => 'test/features/$module/${name}_provider_test.dart';

  /// 模板的前缀：列表、详情（带参数）或同步状态。
  String get _style => options.sync ? 'sync' : (_param == null ? 'list' : 'detail');

  /// 小驼峰的参数名；不合法时抛出 [FormatException]。
  late final String? _param = () {
    final value = options.param;
    if (value == null) return null;
    if (!RegExp(r'^[A-Za-z]\w*$').hasMatch(value)) {
      throw FormatException('--param 的参数名无效: "$value"，应为 order_id 这样的名称');
    }
    final param = camelCase(snakeCase(value));
    if (dartReservedWords.contains(param) || _reservedParams.contains(param)) {
      throw FormatException('参数名不能是 "$param"，请换一个名称，如 ${name}_id');
    }
    return param;
  }();

  Map<String, String> get _values => {
        'name': name,
        'Name': _pascal,
        'field': camelCase(name),
        'param': _param ?? '',
      };

  void createPage() {
    _rejectNames(name, [_pageClass, if (options.provider) ...[_stateClass, _notifierClass]]);
    if (options.provider) {
      conventions.requireRiverpod2();
      if (_canReuseProvider()) {
        if (!_project.exists(_pagePath)) changes.note('沿用已有的 $_provider（$_providerPath）');
        if (!options.sync) {
          DataLayer(changes, conventions, module: module, name: module)
              .checkImplementers(_dataMethod());
        }
      } else {
        createProvider();
      }
    }
    _createPageFile();
    addRoute(
        changes,
        conventions,
        PageRoute(
            module: module, name: name, pagePath: _pagePath, pageClass: _pageClass, param: _param));
  }

  /// 已有的 Provider（可能修改过）只要页面用到的部分还在就不重新生成。
  bool _canReuseProvider() {
    final provider = _project.read(_providerPath);
    final state = _project.read(_statePath);
    if (provider == null || state == null) return false;
    // 重新执行 create page 时，换成后来生成的模型
    if (_project.exists(_pagePath) &&
        !options.sync &&
        state.contains(jsonMap) &&
        conventions.model(_dataMethod().models) != null) {
      return false;
    }
    final family = _param == null ? '' : r'\s*\.\s*family';
    final declared = RegExp('\\b$_provider\\s*=\\s*${options.sync ? '' : 'Async'}NotifierProvider'
        '(?:\\s*\\.\\s*autoDispose)?$family\\s*<\\s*$_notifierClass\\s*,\\s*$_stateClass\\b(?!\\s*\\?)');
    final (methods, fields) = switch (_style) {
      'sync' => (['submit'], ['submitting']),
      'list' => (['refresh', 'loadMore'], ['items', 'loadingMore', 'loadMoreError']),
      _ => (<String>[], <String>[]),
    };
    return declared.hasMatch(maskSource(provider)) &&
        // 页面不带参数调用这些方法
        methods.every((m) => RegExp('^Future<.+> $m\\((?!.*\\brequired\\b)[\\[{)]')
            .hasMatch(memberDeclaration(provider, _notifierClass, m) ?? '')) &&
        fields.every((m) => classHasMember(state, _stateClass, m));
  }

  /// 生成 Notifier、状态、数据源中的方法和测试。
  void createProvider() {
    _rejectNames(name, [_stateClass, _notifierClass]);
    conventions.requireRiverpod2();
    if (name.endsWith('_repository')) {
      throw FormatException('"$name" 对应的 $_providerPath 用于组装依赖，请换一个名称；生成仓库用 create repository');
    }
    final other = conventions.findProvider('lib', _provider);
    if (other != null && other != _providerPath) {
      throw CliException('$other 中已有 $_provider，请换一个名称${nameSuggestion(module, name)}');
    }
    if (conventions.modelsExport(_stateClass) case final path?) {
      throw CliException('$path 中已有同名的 $_stateClass，请换一个名称，如 ${name}_info');
    }
    final notifier = options.sync ? 'Notifier' : 'AsyncNotifier';
    final provider = '${notifier}Provider${options.global ? '' : '.autoDispose'}';
    final values = {
      ..._values,
      'declaration': _param == null
          ? 'final $_provider =\n    $provider<$_notifierClass, $_stateClass>($_notifierClass.new);'
          : 'final $_provider = $provider\n'
              '    .family<$_notifierClass, $_stateClass, String>($_notifierClass.new);',
      'base': '${options.global ? '' : 'AutoDispose'}${_param == null ? '' : 'Family'}$notifier',
    };
    if (options.sync) {
      final errorPath = _textErrors ? [conventions.errorPath] : const <String>[];
      final error = {
        'errorType': _textErrors ? 'AppErrorKind' : 'Object',
        'errorValue': _textErrors ? 'errorKindOf(error)' : 'error',
      };
      changes
        ..create(
            _statePath,
            renderRiverpod('sync_state', {
              ...values,
              ...error,
              'imports': conventions.imports(_statePath, files: errorPath),
            }))
        ..create(
            _providerPath,
            renderRiverpod('sync_provider', {
              ...values,
              ...error,
              'imports': _imports(_providerPath, files: [...errorPath, _statePath]),
              'paramComment': _param == null ? '' : '/// 参数为 $_param\n',
              'argType': _param == null ? '' : ', String',
              'arg': _param == null ? '' : 'String arg',
            }));
      _createTest(values);
      return;
    }

    // 数据源整个模块共用一个，方法按页面区分
    final data = DataLayer(changes, conventions, module: module, name: module);
    final method = _dataMethod();
    final (access, type) = data.ensureMethod(method);
    final typePaths = data.typePaths(data.remotePath, [type]);
    final session = publicModules.contains(module) ? null : conventions.session;
    final watched = {
      access.provider: access.providerPath,
      if (session != null) 'authSessionProvider': session.path,
    };
    for (final MapEntry(key: name, value: path) in watched.entries) {
      if (options.global && isAutoDispose(changes.read(path)!, name)) {
        throw CliException('$path 中的 $name 是 autoDispose 的，常驻的 Provider 不能监听它，请去掉 --global');
      }
    }
    changes
      ..create(
          _statePath,
          renderRiverpod('${_style}_state', {
            ...values,
            'imports': conventions.imports(_statePath, files: typePaths),
            'type': type,
            'nullableType': type.endsWith('?') ? type : '$type?',
          }))
      ..create(
          _providerPath,
          renderRiverpod('${_style}_provider', {
            ...values,
            'imports': _imports(_providerPath, files: [
              if (session != null) ...[conventions.errorPath, session.path],
              access.providerPath,
              _statePath,
            ]),
            'source': access.provider,
            'fetch': method.name,
            'session': session == null
                ? ''
                : '    // 切换账号时自动重新加载\n'
                    '    final session = ref.watch(authSessionProvider).valueOrNull;\n'
                    '    if (session == null) throw const AppError(AppErrorKind.unauthorized);',
          }));
    _createTest(values,
        access: access,
        method: method,
        generated: data.isGenerated(method, type) && data.remoteDependsOnClientOnly,
        type: type,
        sendsInt: data.sendsInt(method),
        session: session);
  }

  /// 页面在模块数据源中对应的方法：order → fetchList，order_detail --param → fetchDetail，
  /// coupon on order → fetchCouponList。
  DataMethod _dataMethod() {
    final isList = _param == null;
    final suffix = isList ? 'list' : 'detail';
    // 去掉与模块重复的前缀；剩下的以数字开头时不去，如 order_2 不能对应 2List
    final prefix = name
        .replaceFirst(RegExp('^${module}_(?!\\d)'), '')
        .replaceFirst(RegExp('^$module\$'), '')
        .replaceFirst(RegExp('(^|_)$suffix\$'), '');
    // order_coupon on order 可能对应 OrderCoupon 或 Coupon；没有前缀时就是模块的模型
    final models = [
      _pascal,
      if (prefix.isEmpty) pascalCase(module) else ...[
        pascalCase('${module}_$prefix'),
        pascalCase(prefix),
      ],
    ];
    return isList
        ? DataMethod.list(prefix, models)
        : DataMethod.detail(prefix, models, param: _param!);
  }

  String _imports(String from,
          {List<String> packages = const [], required Iterable<String> files}) =>
      conventions.imports(from, packages: [conventions.riverpodImport, ...packages], files: files);

  /// 项目能把错误转换成 AppErrorKind，再映射成文案（`errorKindOf(error).message(l10n)`）。
  late final bool _textErrors = () {
    final source = maskSource(_project.read(conventions.errorPath)!);
    return RegExp(r'\bAppErrorKind\s+errorKindOf\s*\(').hasMatch(source) &&
        RegExp(r'\bextension\b[^{]*\bon\s+AppErrorKind\b[^}]*\bString\s+message\s*\(').hasMatch(source);
  }();

  void _createPageFile() {
    final (title, l10nPath) = _title();
    final usesProvider = options.provider;
    final toast = options.sync && _textErrors && l10nPath != null ? conventions.toastPath : null;
    final needsViews = usesProvider && !options.sync;
    final loading = needsViews ? conventions.viewPath('AppLoadingView') : null;
    final error = needsViews ? conventions.viewPath('AppErrorView', {'error', 'onRetry'}) : null;
    final empty = needsViews && _style == 'list' ? conventions.viewPath('AppEmptyView') : null;
    // 没有可直接使用的错误组件时只显示重试图标，不写死文案
    String errorView(String variable, String retry) => error != null
        ? 'AppErrorView(\n  error: $variable,\n  onRetry: $retry,\n)'
        : 'Center(\n  child: IconButton(\n    onPressed: $retry,\n'
            '    icon: const Icon(Icons.refresh),\n  ),\n)';
    String indented(String code, int spaces) => code.replaceAll('\n', '\n${' ' * spaces}');

    final target = _param == null ? _provider : '$_provider($_param)';
    final param = _param;
    changes.create(
      _pagePath,
      renderRiverpod('${usesProvider ? _style : 'plain'}_page', {
        ..._values,
        'imports': conventions.imports(_pagePath, packages: [
          'package:flutter/material.dart',
          if (usesProvider) conventions.riverpodImport,
        ], files: [
          if (usesProvider) _providerPath,
          if (usesProvider && _style == 'list') _statePath,
          if (toast != null) conventions.errorPath,
          ...[loading, error, empty, toast, l10nPath].nonNulls,
        ]),
        'l10nVariable': toast == null ? '' : '    final l10n = ${_l10n()};',
        'onError': toast == null
            ? '    if (error != null) {\n      // 在此提示失败原因\n    }'
            : '    if (error != null) AppDialogs.toast(error.message(l10n));',
        'title': title,
        'loadingView': loading == null
            ? 'const Center(child: CircularProgressIndicator())'
            : 'const AppLoadingView()',
        'emptyView':
            empty == null ? 'const Center(child: Icon(Icons.inbox_outlined))' : 'const AppEmptyView()',
        'errorView': indented(errorView('error', '() => ref.invalidate($target)'), 8),
        'loadMoreErrorTest': error == null ? '!= null' : 'case final error?',
        'loadMoreErrorView': indented(
            errorView('error', '() => ref.read($_provider.notifier).loadMore()'), 14),
        'requiredParam': param == null ? '' : ', required this.$param',
        'paramField': param == null ? '' : '\n  final String $param;',
        'providerArg': param == null ? '' : '($param)',
      }),
    );
  }

  /// 页面标题的代码和它要导入的文件；文案写入 ARB，项目没有使用 ARB 时直接写在页面里。
  (String, String?) _title() {
    final text = name.split('_').map(pascalCase).join(' ');
    final l10n = conventions.l10n;
    if (l10n == null) {
      changes.note('项目没有配置 l10n.yaml 和 ARB，页面标题直接写在代码中');
      return ("const Text('$text')", null);
    }
    final prefixed = name == module || name.startsWith('${module}_') ? name : '${module}_$name';
    final arbs = conventions.arbs(l10n);
    // 已有的同名文案带占位符时是一个方法，不能作为标题
    final titlePrefix = camelCase(prefixed);
    final hasPlaceholder = arbs.values.any((arb) => '${arb['${titlePrefix}Title']}'.contains('{'));
    final key = hasPlaceholder ? '${titlePrefix}PageTitle' : '${titlePrefix}Title';
    final missing = [
      for (final MapEntry(key: path, value: arb) in arbs.entries)
        if (!arb.containsKey(key)) path,
    ];
    for (final path in missing) {
      changes.edit(path, (source) => appendArbMessages(source, {key: text}), manualStep: '');
    }
    if (missing.isNotEmpty) changes.note('已在 ARB 中添加 $key，暂用 "$text"，请补充各语言的翻译');
    return ('Text(${_l10n()}.$key)', l10n.output);
  }

  String _l10n() {
    final l10n = conventions.l10n!;
    return '${l10n.className}.of(context)${l10n.nullableGetter ? '!' : ''}';
  }

  /// 生成 Provider 的单元测试；用到的类不能在测试中替换时不生成。
  ///
  /// 直接使用数据源时按规范替换 Dio 的 HttpClientAdapter，用协议 JSON 连同解析一起测到；经过仓库、
  /// 数据源的写法与生成的不同（[generated] 为 false），或不能这样测时，替换仓库或数据源。
  void _createTest(
    Map<String, String> values, {
    DataAccess? access,
    DataMethod? method,
    bool generated = false,
    String? type,
    bool sendsInt = false,
    SessionProvider? session,
  }) {
    if (!_project.hasDependency('flutter_test')) return;
    final sessionTypePath = session == null
        ? null
        : visibleDeclaration(_project, session.path, session.session) ?? session.path;
    final fakes = {
      if (session != null) ...{
        session.session: _project.read(sessionTypePath!)!,
        session.notifier: _project.read(session.path)!,
      },
    };
    final common = {
      ...values,
      'target': '$_provider${_param == null ? '' : "('1')"}',
      'sessionOverride':
          session == null ? '' : '        authSessionProvider.overrideWith(_SignedInNotifier.new),',
      'sessionReady': session == null ? '' : '    await container.read(authSessionProvider.future);',
    };
    final files = [
      if (session != null) ...[
        session.path,
        _typeImport(session.session, sessionTypePath!),
      ],
      _providerPath,
      _statePath,
    ];
    final fakeSession = session == null
        ? ''
        : '\nclass _FakeSession extends Fake implements ${session.session} {}\n\n'
            '/// 已登录的会话\n'
            'class _SignedInNotifier extends ${session.notifier} {\n'
            '  @override\n'
            '  Future<${session.session}?> build() async => _FakeSession();\n'
            '}';
    void create(String template, Map<String, String> values,
        {List<String> packages = const [], required List<String> files}) {
      final closed = [
        for (final MapEntry(key: type, value: source) in fakes.entries)
          if (type.startsWith('_') ||
              classBody(source, type) == null ||
              classModifiers(source, type).any(const {'final', 'sealed', 'base'}.contains))
            type,
      ];
      if (closed.isNotEmpty) {
        changes.note('⚠️ ${closed.join('、')} 不能在测试中替换，未生成 $_provider 的测试');
        return;
      }
      changes.create(
          _testPath,
          renderRiverpod(template, {
            ...common,
            'imports': _imports(_testPath,
                packages: [...packages, 'package:flutter_test/flutter_test.dart'], files: files),
            ...values,
          }));
    }

    if (access == null) return create('sync_test', const {}, files: files);

    final fixture = conventions.fixture;
    final usesRepository = !access.type.endsWith('DataSource');
    if (fixture != null &&
        !usesRepository &&
        generated &&
        _parsesEmptyJson(type!) &&
        _ensureAdapter()) {
      return create(
        '${_style}_api_test',
        {
          'api': '${pascalCase(module)}Api.${method!.api}',
          'successCode': fixture.successCode,
          'type': type,
          'paramValue': sendsInt ? '1' : "'1'",
          'fakeClasses': fakeSession,
        },
        packages: const ['package:dio/dio.dart'],
        files: [
          // 列表测试用到状态类，详情测试用到模型
          ...files.where((path) => _style == 'list' || path != _statePath),
          if (_style != 'list' && type != jsonMap) modelsIndexPath,
          apiIndexPath,
          fixture.dioPath,
          _adapterPath,
        ],
      );
    }

    final item = _sample(type!);
    final declaration =
        memberDeclaration(changes.read(access.typePath)!, access.type, method!.name)!;
    if (item == null || declaration != method.signature(type)) {
      changes.note('⚠️ ${access.type} 的 ${method.name} 不能在测试中自动替换，未生成 $_provider 的测试');
      return;
    }
    fakes[access.type] = changes.read(access.typePath)!;
    if (item.fake case final fake?) fakes[fake.type] = _project.read(fake.path)!;
    create('${_style}_test', {
      'Source': access.type,
      'source': access.provider,
      'signature': declaration,
      'type': type,
      'item': item.code,
      'fakeClasses': [
        if (item.fake case final fake?)
          '\nclass _Fake${fake.type} extends Fake implements ${fake.type} {}',
        if (fakeSession.isNotEmpty) fakeSession,
      ].join('\n'),
    }, files: [
      ...files,
      access.providerPath,
      access.typePath,
      if (item.fake case final fake?) _typeImport(fake.type, fake.path),
    ]);
  }

  /// 使用 [path] 中的 [type] 时导入的文件：core/models 导出的模型统一从 index.dart 导入。
  String _typeImport(String type, String path) =>
      conventions.modelsExport(type) == null ? path : modelsIndexPath;

  /// 能从 `{}` 解析的类型：Map，或由字段全部可空的接口实体转换的业务模型。
  bool _parsesEmptyJson(String type) {
    if (type == jsonMap) return true;
    final path = conventions.modelsExport(type);
    return path != null && memberDeclaration(_project.read(path)!, type, 'fromEntity') != null;
  }

  /// 准备好 [_adapterPath]；项目中已有写法不同的同名文件时返回 false。
  bool _ensureAdapter() {
    if (_project.read(_adapterPath) case final existing?) {
      return ['responses', 'requests', 'offline']
          .every((member) => classHasMember(existing, 'FixtureAdapter', member));
    }
    changes.create(_adapterPath, projectTemplates['riverpod']![_adapterPath]!);
    return true;
  }

  /// 测试中 [type] 的示例值；项目中的类用 Fake 代替。不知道怎么构造时返回 null。
  ({String code, ({String type, String path})? fake})? _sample(String type) {
    final literal = switch (type) {
      jsonMap => '<String, dynamic>{}',
      'String' => "''",
      'int' => '0',
      'double' => '0.0',
      'bool' => 'true',
      _ => null,
    };
    if (literal != null) return (code: literal, fake: null);
    if (!RegExp(r'^\w+$').hasMatch(type)) return null;
    final data = DataLayer(changes, conventions, module: module, name: module);
    final path =
        conventions.modelsExport(type) ?? visibleDeclaration(_project, data.remotePath, type);
    return path == null ? null : (code: '_Fake$type()', fake: (type: type, path: path));
  }
}
