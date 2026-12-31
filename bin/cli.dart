import 'dart:io';

import 'package:cli/cli_bloc/create_feature.dart';
import 'package:cli/cli_bloc/generate_model.dart';
import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_codegen/generate_locales.dart';
import 'package:cli/cli_codegen/packages.dart';
import 'package:cli/cli_codegen/sort_imports.dart';
import 'package:cli/cli_convert_assets_to_webp.dart';
import 'package:cli/cli_create_common.dart';
import 'package:cli/cli_create_page.dart';
import 'package:cli/cli_create_project/create_project.dart';
import 'package:cli/cli_create_project/init_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_target.dart';
import 'package:args/args.dart';
import 'package:cli/cli_delete_unused_assets.dart';
import 'package:cli/cli_flutter_cleaner.dart';
import 'package:cli/cli_flutter_gen_index.dart';
import 'package:cli/cli_gen_icon/icon_gen.dart';
import 'package:cli/cli_generate_assets.dart';
import 'package:cli/cli_generate_languages.dart';
import 'package:cli/cli_generate_scan_add_asset_folders.dart';
import 'package:cli/cli_generate_x1_2x_pic.dart';
import 'package:cli/cli_image_modify_md5.dart';
import 'package:cli/cli_obfuscate/obfuscate.dart';
import 'package:cli/cli_riverpod/create_feature.dart';
import 'package:cli/cli_riverpod/generate_model.dart';
import 'package:cli/utils/cli_confirm.dart';
import 'package:cli/utils/cli_load_template_util.dart';
import 'package:cli/utils/cli_log_until.dart';
import 'package:cli/utils/cli_select.dart';

void main(List<String> arguments) async {
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', help: '打印 CLI 工具帮助信息', negatable: false)
    ..addFlag('version', abbr: 'v', help: '打印 CLI 工具版本', negatable: false)
    ..addFlag('clear', abbr: 'c', help: '清除旧版本遗留的模板缓存 .template_cache（模板现已内置，不再下载）', negatable: false)
    ..addFlag('clean', abbr: 'l', help: '清理所有 Flutter 项目', negatable: false)
    ..addFlag('generate', abbr: 'g', help: '生成 index.dart(导出Dart头文件)', negatable: false)
    ..addFlag('md5', abbr: 'm', help: '批量修改asset目录下图片MD5值', negatable: false)
    ..addFlag('webp',abbr: 'w', help: '批量修改asset目录下图片格式:png->webp,同时修改lib目录下代码引用', negatable: false)
    ..addFlag('x1x2',abbr: 'x', help: '根据x3图片自动生成x1和x2图片', negatable: false)
    ..addFlag('delete', abbr: 'd', help: '批量删除asset目录下未使用资源', negatable: false)
    ..addFlag('excel', abbr: 'e', help: '读取assets目录下Excel表格(assets/languages.xlsx)翻译内容生成对应的语言文件', negatable: false)
    ..addFlag('scan', abbr: 's', help: '将assets路径自动加入pubspec.yaml', negatable: false)
    ..addFlag('assets', abbr: 'a', help: '将assets下的资源生成Dart静态资源类文件Assets.dart', negatable: false)
    ..addFlag('yes', abbr: 'y', help: '跳过确认提示，直接执行删除或覆盖', negatable: false);

  const flutterHelp = 'Flutter 命令，默认依次查找 fvm、flutter，如 "fvm flutter" 或 SDK 路径';
  final typeHelp = '项目类型，不区分大小写（不传时交互选择）\n'
      '${[for (final t in ProjectType.values) '${t.name.padRight(9)}${t.description}'].join('\n')}';

  // 子命令：create
  final createCommand = ArgParser()
    ..addOption('page', abbr: 'p', help: '创建页面，同 page:<名称>')
    ..addFlag('bloc', help: 'create page 用 Bloc 代替 Cubit（仅 Bloc 项目）', negatable: false)
    ..addOption('param',
        valueHelp: '参数名',
        help: 'create page / provider 带一个参数，如 order_id：路由为 /order/:orderId，'
            'Provider 用 family（仅 Riverpod 项目）')
    ..addFlag('sync',
        help: 'create page / provider 用于表单等同步状态：Notifier 代替 AsyncNotifier（仅 Riverpod 项目）',
        negatable: false)
    ..addFlag('global', help: 'create provider 用于全局状态，不加 autoDispose（仅 Riverpod 项目）', negatable: false)
    ..addFlag('local',
        help: 'create datasource 生成本地数据源，读写 core/storage（仅 Riverpod 项目）', negatable: false)
    ..addFlag('provider', help: '--no-provider：create page 只生成页面和路由（仅 Riverpod 项目）', defaultsTo: true)
    ..addFlag('build',
        help: 'create 需要时执行 gen-l10n / build_runner（仅 Riverpod 项目）', defaultsTo: true)
    ..addFlag('common', abbr: 'o', help: '生成 common 目录结构', negatable: false)
    ..addOption('project', help: '按目录规范生成 Flutter 项目')
    ..addOption('type',
        abbr: 't',
        valueHelp: 'getx|bloc|riverpod',
        help: '$typeHelp\n创建页面时按当前项目自动判断，也可用本选项指定')
    ..addOption('org', help: '项目包名前缀（flutter create --org）', defaultsTo: 'com.example')
    ..addOption('flutter', help: flutterHelp)
    ..addFlag('db', help: '生成本地数据库（GetX: isar_community，Riverpod: isar_plus）', defaultsTo: true)
    ..addFlag('pub', help: '生成后执行 pub get、gen-l10n 和 build_runner', defaultsTo: true)
    ..addFlag('yes', abbr: 'y', help: '已存在的文件直接覆盖，不再确认', negatable: false)
    ..addFlag('help', abbr: 'h', help: '显示 create 子命令帮助', negatable: false);
  parser.addCommand('create', createCommand);

  // 子命令：generate
  parser.addCommand(
    'generate',
    ArgParser()
      ..addFlag('build', help: '生成后执行 build_runner / gen-l10n', defaultsTo: true)
      ..addFlag('entity',
          help: '--no-entity：不生成接口实体，业务模型直接解析 JSON（仅 Riverpod 项目）', defaultsTo: true)
      ..addOption('flutter', help: flutterHelp)
      ..addFlag('yes', abbr: 'y', help: '已存在的文件直接覆盖，不再确认', negatable: false)
      ..addFlag('help', abbr: 'h', help: '显示 generate 子命令帮助', negatable: false),
  );

  // 子命令：init
  parser.addCommand(
    'init',
    ArgParser()
      ..addOption('type', abbr: 't', valueHelp: 'getx|bloc|riverpod', help: typeHelp)
      ..addOption('flutter', help: flutterHelp)
      ..addFlag('db', help: '生成本地数据库（GetX / Riverpod）', defaultsTo: true)
      ..addFlag('pub', help: '生成后执行 pub get、gen-l10n 和 build_runner', defaultsTo: true)
      ..addFlag('yes', abbr: 'y', help: '与模板不同的已有文件直接覆盖，不再确认', negatable: false)
      ..addFlag('help', abbr: 'h', help: '显示 init 子命令帮助', negatable: false),
  );

  // 子命令：install / remove / sort
  parser.addCommand(
    'install',
    ArgParser()
      ..addFlag('dev', help: '添加到 dev_dependencies', negatable: false)
      ..addOption('flutter', help: flutterHelp),
  );
  parser.addCommand('remove', ArgParser()..addOption('flutter', help: flutterHelp));
  parser.addCommand('sort');

  // 子命令：obfuscate
  parser.addCommand(
    'obfuscate',
    ArgParser()
      ..addOption('source-dir',
          valueHelp: '目录', help: '要扫描和混淆的源码目录（相对项目根目录），默认 $defaultSourceDir')
      ..addOption('config-file',
          valueHelp: '文件', help: '混淆配置文件（相对项目根目录），默认源码目录下的 $appConfigName')
      ..addOption('api-dir',
          valueHelp: '目录', help: 'config 时收集接口路径的目录（相对源码目录）', defaultsTo: defaultApiDir)
      ..addFlag('dry-run', help: '只预览，不写入任何文件', negatable: false)
      ..addFlag('help', abbr: 'h', help: '显示 obfuscate 子命令帮助', negatable: false),
  );

  if (arguments.isEmpty) {
    logError('未检测到参数，使用 --help 查看帮助');
    printGlobalHelp(parser);
    exit(64);
  }

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (e) {
    logError(e.message);
    printGlobalHelp(parser);
    exit(64);
  }

  try {
    await _run(parser, results);
  } on ConfirmationRequired catch (e) {
    logError(e.toString());
    exit(1);
  } on InputRequired catch (e) {
    logError(e.toString());
    exit(64);
  } on CliException catch (e) {
    e.message.split('\n').forEach(logError);
    exit(1);
  } on FormatException catch (e) {
    logError(e.message);
    logInfo('使用 --help 查看帮助');
    exit(64);
  } on FileSystemException catch (e) {
    logError('读写失败: ${e.path ?? ''} → ${e.osError?.message ?? e.message}');
    exit(1);
  }
}

Future<void> _run(ArgParser parser, ArgResults results) async {
  // 全局帮助
  if (results.wasParsed('help')) {
    printGlobalHelp(parser);
    exit(0);
  }

  // 子命令不认识的选项会被当成全局选项解析（如 `cli install x -d` 变成删除资源），必须拦住
  if (results.command case final command?) {
    final misplaced = [
      for (final MapEntry(key: name, value: option) in parser.options.entries)
        if (name != 'yes' && results.wasParsed(name)) '-${option.abbr}/--$name',
    ];
    if (misplaced.isNotEmpty) {
      throw FormatException('${misplaced.join('、')} 不能与 ${command.name} 一起使用');
    }
  } else if (results.rest.isNotEmpty) {
    // 子命令拼错时（如 `cli instal x -d`）不能继续执行全局选项
    throw FormatException('未知的命令: ${results.rest.first}');
  }

  // 全局版本
  if (results.wasParsed('version')) {
    logInfo('CLI 版本: v1.0.0');
    exit(0);
  }

  final confirm = confirmer(yes: results['yes'] as bool);

  // 具体命令执行
  if (results.wasParsed('clear')) {
    await clearTemplateCache(confirm: confirm);
    exit(0);
  }

  if (results.wasParsed('clean')) {
    exit(await flutterClean() ? 0 : 1);
  }

  if (results.wasParsed('generate')) {
    generateIndex();
    exit(0);
  }

  if (results.wasParsed('md5')) {
    await imagesModifyMD5();
    exit(0);
  }
  if (results.wasParsed('webp')) {
    exit(await flutterConvertAssetsToWebp(confirm: confirm) ? 0 : 1);
  }
  if (results.wasParsed('x1x2')) {
    exit(await generateX1_2xPic(confirm: confirm) ? 0 : 1);
  }

  if (results.wasParsed('delete')) {
    await flutterDeleteUnusedAssets(confirm: confirm);
    exit(0);
  }

  if (results.wasParsed('excel')) {
    await generatedLanguages();
    exit(0);
  }
  if (results.wasParsed('scan')) {
    await scanAndAddAssetFolders();
    exit(0);
  }
  if (results.wasParsed('assets')) {
    await generateAssets();
    exit(0);
  }

  switch (results.command) {
    case ArgResults(name: 'generate') && final command:
      exit(await _generate(parser, command, confirm) ? 0 : 1);
    case ArgResults(name: 'init') && final command:
      exit(await _init(parser, command, confirm) ? 0 : 1);
    case ArgResults(name: 'install' || 'remove') && final command when command.rest.isEmpty:
      throw FormatException('缺少包名，用法: cli ${command.name} <包名> ...');
    case ArgResults(name: 'install') && final command:
      exit(await installPackages(command.rest,
              dev: command['dev'] as bool,
              command: _requireFlutter(command),
              runner: const SystemCommandRunner(),
              workingDirectory: Directory.current.path)
          ? 0
          : 1);
    case ArgResults(name: 'remove') && final command:
      exit(await removePackages(command.rest,
              command: _requireFlutter(command),
              runner: const SystemCommandRunner(),
              workingDirectory: Directory.current.path)
          ? 0
          : 1);
    case ArgResults(name: 'sort') && final command:
      exit(runSortImports(command.rest, cwd: Directory.current) ? 0 : 1);
  }

  // 子命令：obfuscate config / apply
  if (results.command?.name == 'obfuscate') {
    final command = results.command!;
    if (command['help'] as bool) {
      logInfo('obfuscate 子命令使用说明:');
      logInfo('  obfuscate config [--source-dir <目录>] [--api-dir <目录>] [--config-file <文件>] [--dry-run]\n'
          '  obfuscate apply  [--source-dir <目录>] [--config-file <文件>] [--dry-run]');
      logInfo(parser.commands['obfuscate']!.usage);
      logInfo('路径可以用绝对路径；apply 的 --source-dir、--config-file 要与 config 一致。\n\n'
          '示例：\n'
          '  默认结构（lib/app/common/api、lib/app_config.json）:\n'
          '    cli obfuscate config\n'
          '    cli obfuscate apply\n'
          '  自定义结构:\n'
          '    cli obfuscate config --source-dir client/src --api-dir network --config-file tool/obfuscate.json\n'
          '    cli obfuscate apply --source-dir client/src --config-file tool/obfuscate.json');
      exit(0);
    }
    final sourceDir = command['source-dir'] as String?;
    final configFile = command['config-file'] as String?;
    try {
      switch (command.rest.join(' ')) {
        case 'config':
          generateObfuscateConfig(
              dryRun: command['dry-run'] as bool,
              apiDir: command['api-dir'] as String,
              sourceDir: sourceDir,
              configFile: configFile);
        case 'apply':
          applyObfuscation(
              dryRun: command['dry-run'] as bool, sourceDir: sourceDir, configFile: configFile);
        default:
          logError('用法: cli obfuscate config [--api-dir 目录] [--dry-run] | cli obfuscate apply [--dry-run]');
          logInfo('自定义路径见 cli obfuscate --help');
          exit(64);
      }
    } on ObfuscateException catch (e) {
      logError(e.message);
      exit(1);
    }
    exit(0);
  }

  // 子命令解析
  if (results.command?.name == 'create') {
    final command = results.command!;

    // 子命令帮助
    if (command.wasParsed('help')) {
      logInfo('create 子命令使用说明:');
      logInfo(parser.commands['create']!.usage);
      exit(0);
    }

    final createConfirm = command['yes'] as bool ? alwaysYes : confirm;
    if (_featureCreateArgs(command) case (final type, final project, final args)?) {
      _rejectOptions(command, const ['org', 'db', 'pub'], 'create project');
      if (type == ProjectType.riverpod) {
        _rejectOptions(command, const ['bloc'], 'Bloc 项目');
        exit(await runRiverpodCreate(
          project,
          args,
          options: RiverpodCreateOptions(
            param: command['param'] as String?,
            sync: command['sync'] as bool,
            global: command['global'] as bool,
            local: command['local'] as bool,
            provider: command['provider'] as bool,
          ),
          confirm: createConfirm,
          runGenL10n: _buildStep(command, project, _genL10n),
          runBuildRunner: _buildStep(command, project, _buildRunner),
        )
            ? 0
            : 1);
      }
      _rejectOptions(command, const ['flutter'], 'create project');
      _rejectOptions(command, _riverpodOptions, 'Riverpod 项目');
      exit(runBlocCreate(project, args, bloc: command['bloc'] as bool, confirm: createConfirm)
          ? 0
          : 1);
    }

    final CreateTarget target;
    try {
      target = resolveCreateTarget(
        page: command['page'] as String?,
        common: command['common'] as bool,
        project: command['project'] as String?,
        rest: command.rest,
      );
    } on FormatException catch (e) {
      logError(e.message);
      logInfo(parser.commands['create']!.usage);
      exit(64);
    }

    _rejectOptions(command, const ['bloc'], 'Bloc 项目的 create page');
    _rejectOptions(command, _riverpodOptions, 'Riverpod 项目');
    if (!target.isProject) {
      _rejectOptions(command, [if (target.isCommon) 'type', 'org', 'flutter', 'db', 'pub'],
          'create project');
    }

    if (target.isProject) {
      final parsedType = _projectType(command);
      // 先检查目录，避免交互选完类型才发现目录已存在
      final dirError = projectDirectoryError(target.projectName!);
      if (dirError != null) {
        dirError.split('\n').forEach(logError);
        exit(1);
      }
      if (command.wasParsed('yes')) {
        logWarning('-y/--yes 对 create project 无效：不会覆盖已有目录');
      }
      final type = parsedType ?? selectProjectType();
      if (!type.supportsDatabase && command.wasParsed('db')) {
        logWarning('${type.label} 按规范使用 hive_ce，--[no-]db 不生效');
      }
      final ok = await createProject(ProjectOptions(
        name: target.projectName!,
        type: type,
        org: command['org'] as String,
        flutter: command['flutter'] as String?,
        db: command['db'] as bool,
        pub: command['pub'] as bool,
      ));
      exit(ok ? 0 : 1);
    }

    final bool ok;
    if (target.isCommon) {
      logSuccess('  → 创建 common 目录');
      ok = await createCommonStructure(confirm: createConfirm);
    } else {
      logSuccess('  → 创建页面: ${target.pageName}');
      ok = await createPage(target.pageName!, confirm: createConfirm);
    }
    exit(ok ? 0 : 1);
  }

  // 没有匹配到任何命令（如只传了 -y）
  logError('未指定要执行的命令');
  printGlobalHelp(parser);
  exit(64);
}

/// `-t/--type` 指定的项目类型，没写时返回 null。
ProjectType? _projectType(ArgResults command) {
  final name = command['type'] as String?;
  if (name == null) return null;
  return ProjectType.tryParse(name) ??
      (throw FormatException(
          '未知的项目类型: "$name"，可选: ${ProjectType.values.map((t) => t.name).join(' | ')}'));
}

/// 使用了不适用于当前命令的选项时报错；[owner] 为这些选项所属的命令。
void _rejectOptions(ArgResults command, List<String> options, String owner) {
  final misused = [for (final o in options) if (command.wasParsed(o)) '--$o'];
  if (misused.isNotEmpty) throw FormatException('${misused.join('、')} 只用于 $owner');
}

/// `create` 中只用于 Riverpod 项目的选项。
const _riverpodOptions = ['param', 'sync', 'global', 'local', 'provider', 'build'];

/// `create` 应按 Bloc 或 Riverpod 规范生成时返回类型、项目和参数；创建项目、common 目录或
/// GetX 页面时返回 null。
(ProjectType, FlutterProject, CommandArgs)? _featureCreateArgs(ArgResults command) {
  if (command.wasParsed('project') || command['common'] as bool) return null;
  final page = command['page'] as String?;
  if (page == null && command.rest.isEmpty) return null;
  final args = CommandArgs.parse([if (page != null) 'page:$page', ...command.rest]);
  final CommandArgs(:kind, :on) = args;
  if (!blocCreateKinds.contains(kind) && !riverpodCreateKinds.contains(kind)) return null;

  final type = _projectType(command);
  final isPlainPage = kind == 'page' && on == null;
  if (type == ProjectType.getx) {
    if (isPlainPage) return null;
    throw FormatException('create $kind${on == null ? '' : ' on'} 不支持 -t getx');
  }
  if (type != null) {
    final project = FlutterProject.find(Directory.current) ??
        (throw const CliException('当前目录不在 Flutter 项目中（没有找到 pubspec.yaml）'));
    return (type, project, args);
  }
  const types = {ProjectType.bloc, ProjectType.riverpod};
  // 不在这两种项目中（或 pubspec.yaml 无法解析）：page 沿用 GetX 页面，其余命令不支持
  if (isPlainPage) {
    try {
      final project = FlutterProject.find(Directory.current);
      final type = project?.type;
      return types.contains(type) ? (type!, project!, args) : null;
    } on CliException {
      return null;
    }
  }
  final project = FlutterProject.require(Directory.current, types);
  return (project.type!, project, args);
}

FlutterCommand _requireFlutter(ArgResults command) =>
    findFlutterOrLog(command['flutter'] as String?, which: findExecutable) ?? exit(1);

List<String> _genL10n(FlutterCommand flutter) => [...flutter.flutter, 'gen-l10n'];

List<String> _buildRunner(FlutterCommand flutter) =>
    [...flutter.dart, 'run', 'build_runner', 'build', '--delete-conflicting-outputs'];

/// 写入文件后在 [project] 根目录执行的命令；加了 --no-build 时返回 null，由调用方提示手动执行。
Future<bool> Function()? _buildStep(ArgResults command, FlutterProject project,
    List<String> Function(FlutterCommand flutter) commandLine) {
  if (!(command['build'] as bool)) return null;
  return () async {
    final flutter = findFlutterOrLog(command['flutter'] as String?, which: findExecutable);
    if (flutter == null) {
      final manual = commandLine(const FlutterCommand(['flutter'], ['dart']));
      logError('文件已写入，请在项目根目录手动执行: ${manual.join(' ')}');
      return false;
    }
    final line = commandLine(flutter);
    logInfo('执行: ${line.join(' ')}');
    final code = await const SystemCommandRunner()
        .run(line.first, line.sublist(1), workingDirectory: project.root.path);
    if (code != 0) logError('执行失败（退出码 $code），修复后请在项目根目录重新执行上面的命令');
    return code == 0;
  };
}

/// `generate icons | model | request | locales`
Future<bool> _generate(ArgParser parser, ArgResults command, Confirm confirm) async {
  if (command['help'] as bool) {
    logInfo('generate 子命令使用说明:');
    logInfo('  generate icons\n'
        '  generate model[:<名称>] [on <模块>] with <文件.json> | from <网址>\n'
        '  generate request with <文件.json> | from <网址>（Riverpod 项目）\n'
        '  generate locales [目录]');
    logInfo(parser.commands['generate']!.usage);
    return true;
  }
  if (command.rest.isEmpty) {
    throw const FormatException('用法: cli generate icons | model | request | locales');
  }
  if (command.rest.join(' ') == 'icons') {
    await const IconGen().gen();
    return true;
  }

  final args = CommandArgs.parse(command.rest);
  final kind = args.kind;
  if (!const ['model', 'request', 'locales'].contains(kind)) {
    throw FormatException('不支持的类型: "$kind"，可选: icons | model | request | locales');
  }
  final project = FlutterProject.require(Directory.current,
      {if (kind != 'request') ProjectType.bloc, ProjectType.riverpod});
  final isRiverpod = project.type == ProjectType.riverpod;
  if (!isRiverpod || kind != 'model') {
    _rejectOptions(command, const ['entity'], 'Riverpod 项目的 generate model');
  }
  final createConfirm = command['yes'] as bool ? alwaysYes : confirm;

  if (kind == 'locales') {
    return runGenerateLocales(project, args,
        confirm: createConfirm, runGenL10n: _buildStep(command, project, _genL10n));
  }
  final buildRunner = _buildStep(command, project, _buildRunner);
  if (!isRiverpod) {
    return runGenerateModel(project, args, confirm: createConfirm, runBuildRunner: buildRunner);
  }
  return kind == 'request'
      ? runGenerateRequest(project, args, confirm: createConfirm, runBuildRunner: buildRunner)
      : runRiverpodGenerateModel(project, args,
          entity: command['entity'] as bool, confirm: createConfirm, runBuildRunner: buildRunner);
}

/// `init`：把当前目录的 Flutter 项目改造成规范结构
Future<bool> _init(ArgParser parser, ArgResults command, Confirm confirm) {
  if (command['help'] as bool) {
    logInfo('init 子命令使用说明:');
    logInfo(parser.commands['init']!.usage);
    exit(0);
  }
  if (command.rest.isNotEmpty) {
    throw FormatException('无法识别的参数: ${command.rest.join(' ')}');
  }
  return initProject(
    type: _projectType(command) ?? selectProjectType(),
    flutter: command['flutter'] as String?,
    db: command['db'] as bool,
    pub: command['pub'] as bool,
    confirm: command['yes'] as bool ? alwaysYes : confirm,
  );
}

/// 打印全局帮助信息
void printGlobalHelp(ArgParser parser) {
  logInfo('CLI 工具支持以下命令：\n');
  logInfo(parser.usage);
  logInfo('''
子命令：
  create           创建项目、页面等；页面按当前项目自动选择 GetX、Bloc 或 Riverpod 写法
    page:<名称>    创建页面（也可用 --page <名称>）
    common         创建 GetX 的 common 目录（也可用 --common）
    project:<名称> 按目录规范生成 Flutter 项目（也可用 --project <名称>）
      -t, --type   getx | bloc | riverpod，不传时交互选择
      --org        包名前缀，默认 com.example
      --flutter    Flutter 命令，默认依次查找 fvm、flutter
      --no-db      不生成本地数据库（GetX/Riverpod 默认生成 Isar）
      --no-pub     只生成文件，不执行 pub get / gen-l10n / build_runner
    -y, --yes      已存在的文件直接覆盖
    -h, --help     显示 create 子命令帮助

  以下 create 命令用于 Bloc 项目，on <模块> 指定 lib/features/ 下的模块：
    page:<名称> [on <模块>] [--bloc]   页面 + Cubit（--bloc 用 Bloc）+ 仓库 + 测试，并添加路由和依赖注入
    cubit:<名称> / bloc:<名称> [on <模块>]
    widget:<名称> [on <模块>]          不写 on 时放在 lib/core/widgets/
    repository:<名称> [on <模块>]      有同名 api 时自动注入
    api:<名称>                         接口类 + 路径常量 + 依赖注入

  以下 create 命令用于 Riverpod 项目：
    page:<名称> [on <模块>]            页面 + Notifier + 状态 + 数据源 + 测试，并添加接口路径、路由和标题文案
      --param      带一个参数，如 --param order_id：详情页，Provider 用 family
      --sync       表单页，用 Notifier 代替 AsyncNotifier
      --no-provider                    只生成页面和路由
    provider:<名称> [on <模块>] [--param <参数名>] [--sync] [--global]
                                       只生成 Provider 部分；--global 用于全局状态，不加 autoDispose
    widget:<名称> [on <模块>|core]     不写 on 时放在 lib/shared/widgets/
    datasource:<名称> [on <模块>] [--local]   远端数据源；--local 为本地数据源
    repository:<名称> [on <模块>]      仓库接口和实现，转发数据源的方法
    api:<名称>                         接口路径类
      --no-build   不执行 gen-l10n / build_runner

  generate icons   根据 iconfont 压缩包生成图标类
  generate model[:<名称>] [on <模块>] with <文件.json> | from <网址>
                   根据 JSON 生成 json_serializable 模型（Bloc / Riverpod 项目）
    --no-entity    不生成接口实体，业务模型直接解析 JSON（Riverpod 项目）
  generate request with <文件.json> | from <网址>
                   根据请求 JSON 生成 ApiRequest…Model（Riverpod 项目）
  generate locales [目录]
                   把 <语言>.json 合并到 ARB 文件，默认 assets/locales（Bloc / Riverpod 项目）
    --no-build     只生成文件，不执行 build_runner / gen-l10n

  init             把当前 Flutter 项目改造成规范结构（-t getx | bloc | riverpod）
  install <包名>[:<版本>] ... [--dev]   添加依赖
  remove <包名> ...                     移除依赖
  sort <文件|目录|.>                    整理 import 顺序，. 表示 lib

  obfuscate config 生成或补全混淆配置，默认 lib/app_config.json
  obfuscate apply  按配置混淆接口和模型
    --source-dir   源码目录，默认 lib
    --config-file  混淆配置文件，默认源码目录下的 app_config.json
    --api-dir      config 时收集接口路径的目录（相对源码目录），默认 app/common/api
    --dry-run      只预览，不写入任何文件

用法示例：
  cli --clean
  cli create page:home（或 cli create --page home）
  cli create common（或 cli create --common）
  cli create project:my_app -t getx
  cli create project:my_app -t riverpod --org com.company --no-db
  cli create page:user_detail on user
  cli create page:order_detail on order --param order_id（Riverpod 项目）
  cli generate model:order on order with assets/models/order.json
  cli create --help
  cli -w -y（跳过确认，直接转换并删除原 PNG）
''');
}
