import 'dart:io';

import 'package:cli/cli_bloc/bloc_project.dart';
import 'package:cli/cli_bloc/command_args.dart';
import 'package:cli/cli_bloc/create_feature.dart';
import 'package:cli/cli_bloc/generate_locales.dart';
import 'package:cli/cli_bloc/generate_model.dart';
import 'package:cli/cli_bloc/packages.dart';
import 'package:cli/cli_bloc/sort_imports.dart';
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
    ..addFlag('common', abbr: 'o', help: '生成 common 目录结构', negatable: false)
    ..addOption('project', help: '按目录规范生成 Flutter 项目')
    ..addOption('type',
        abbr: 't',
        valueHelp: 'getx|bloc|riverpod',
        help: '$typeHelp\n创建页面时按当前项目自动判断，也可用 getx | bloc 指定')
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
      ..addOption('api-dir', help: '接口定义目录（相对 lib）', defaultsTo: defaultApiDir)
      ..addFlag('dry-run', help: 'apply 时只预览，不写入文件', negatable: false),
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
  } on BlocCliException catch (e) {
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
    try {
      switch (command.rest.join(' ')) {
        case 'config':
          generateObfuscateConfig(apiDir: command['api-dir'] as String);
        case 'apply':
          applyObfuscation(dryRun: command['dry-run'] as bool);
        default:
          logError('用法: cli obfuscate config [--api-dir 目录] | cli obfuscate apply [--dry-run]');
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
    if (_blocCreateArgs(command) case (final project, final args)?) {
      _rejectOptions(command, const ['org', 'flutter', 'db', 'pub'], 'create project');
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

/// `create` 应按 Bloc 规范生成时返回项目和参数；创建项目、common 目录或 GetX 页面时返回 null。
(BlocProject, CommandArgs)? _blocCreateArgs(ArgResults command) {
  if (command.wasParsed('project') || command['common'] as bool) return null;
  final page = command['page'] as String?;
  if (page == null && command.rest.isEmpty) return null;
  final args = CommandArgs.parse([if (page != null) 'page:$page', ...command.rest]);
  if (!blocCreateKinds.contains(args.kind)) return null;

  final type = _projectType(command);
  if (type == ProjectType.riverpod) {
    throw const FormatException('create page 等命令支持 getx 和 bloc，不支持 riverpod');
  }
  if (type == ProjectType.bloc) {
    return (BlocProject.require(Directory.current, force: true), args);
  }
  // 不在 Bloc 项目中（或 pubspec.yaml 无法解析）：page 沿用 GetX 页面，其余命令只支持 Bloc 项目
  if (args.kind == 'page' && args.on == null) {
    if (type == ProjectType.getx) return null;
    try {
      final project = BlocProject.find(Directory.current);
      return project == null ? null : (project, args);
    } on BlocCliException {
      return null;
    }
  }
  if (type == ProjectType.getx) {
    throw FormatException('create ${args.kind}${args.on == null ? '' : ' on'} 不支持 -t getx');
  }
  return (BlocProject.require(Directory.current), args);
}

FlutterCommand _requireFlutter(ArgResults command) =>
    findFlutterOrLog(command['flutter'] as String?, which: findExecutable) ?? exit(1);

/// `generate icons | model | locales`
Future<bool> _generate(ArgParser parser, ArgResults command, Confirm confirm) async {
  if (command['help'] as bool) {
    logInfo('generate 子命令使用说明:');
    logInfo('  generate icons\n'
        '  generate model[:<名称>] [on <模块>] with <文件.json> | from <网址>\n'
        '  generate locales [目录]');
    logInfo(parser.commands['generate']!.usage);
    return true;
  }
  if (command.rest.isEmpty) {
    throw const FormatException('用法: cli generate icons | model | locales');
  }
  if (command.rest.join(' ') == 'icons') {
    await const IconGen().gen();
    return true;
  }

  final args = CommandArgs.parse(command.rest);
  if (args.kind != 'model' && args.kind != 'locales') {
    throw FormatException('不支持的类型: "${args.kind}"，可选: icons | model | locales');
  }
  final project = BlocProject.require(Directory.current);
  final createConfirm = command['yes'] as bool ? alwaysYes : confirm;

  // 写入文件后在项目根目录执行；--no-build 时只提示命令
  Future<bool> Function()? build(List<String> Function(FlutterCommand flutter) commandLine) {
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

  return args.kind == 'model'
      ? runGenerateModel(project, args,
          confirm: createConfirm,
          runBuildRunner: build((f) =>
              [...f.dart, 'run', 'build_runner', 'build', '--delete-conflicting-outputs']))
      : runGenerateLocales(project, args,
          confirm: createConfirm, runGenL10n: build((f) => [...f.flutter, 'gen-l10n']));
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
  create           创建项目、页面等；页面按当前项目自动选择 GetX 或 Bloc 写法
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

  generate icons   根据 iconfont 压缩包生成图标类
  generate model[:<名称>] [on <模块>] with <文件.json> | from <网址>
                   根据 JSON 生成 json_serializable 模型（Bloc 项目）
  generate locales [目录]
                   把 <语言>.json 合并到 ARB 文件，默认 assets/locales（Bloc 项目）
    --no-build     只生成文件，不执行 build_runner / gen-l10n

  init             把当前 Flutter 项目改造成规范结构（-t getx | bloc | riverpod）
  install <包名>[:<版本>] ... [--dev]   添加依赖
  remove <包名> ...                     移除依赖
  sort <文件|目录|.>                    整理 import 顺序，. 表示 lib

  obfuscate config 生成或补全 lib/app_config.json
  obfuscate apply  按配置混淆接口和模型

用法示例：
  cli --clean
  cli create page:home（或 cli create --page home）
  cli create common（或 cli create --common）
  cli create project:my_app -t getx
  cli create project:my_app -t riverpod --org com.company --no-db
  cli create page:user_detail on user
  cli generate model:order on order with assets/models/order.json
  cli create --help
  cli -w -y（跳过确认，直接转换并删除原 PNG）
''');
}
