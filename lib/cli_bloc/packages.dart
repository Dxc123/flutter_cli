import 'dart:io';

import 'package:path/path.dart' as p;

import '../cli_create_project/create_project.dart';
import '../utils/cli_log_until.dart';
import '../utils/cli_project_files.dart';
import 'bloc_project.dart';

final _packageName = RegExp(r'^[a-z_][a-z0-9_]*$');

/// 版本号或范围，如 `1.6.4`、`^1.0.0`、`>=1.0.0 <2.0.0`、`any`。
final _version = RegExp(r'^(any|[<>=^]*\d[\w.+<>= -]*)$');

/// `cli install <包名>[:<版本>] ...`：用一次 `flutter pub add` 添加全部依赖。
///
/// 只写版本号（如 `path:1.6.4`）表示固定该版本，与 get_cli 一致。任何 Flutter 项目都可使用。
/// 参数不合法时抛出 [FormatException]，不在项目内时抛出 [BlocCliException]。
Future<bool> installPackages(
  List<String> packages, {
  required bool dev,
  required FlutterCommand command,
  required CommandRunner runner,
  required String workingDirectory,
}) async {
  if (packages.isEmpty) {
    throw const FormatException('缺少包名，用法: cli install <包名>[:<版本>] ...');
  }
  for (final package in packages) {
    final colon = package.indexOf(':');
    _checkName(colon < 0 ? package : package.substring(0, colon));
    if (colon >= 0 && !_version.hasMatch(package.substring(colon + 1))) {
      throw FormatException('版本号不合法: "$package"，应如 path:1.6.4 或 path:^1.6.0');
    }
  }
  return _pub('添加依赖', ['add', for (final package in packages) '${dev ? 'dev:' : ''}$package'],
      command: command, runner: runner, workingDirectory: workingDirectory);
}

/// `cli remove <包名> ...`：用一次 `flutter pub remove` 移除全部依赖。
///
/// 异常同 [installPackages]。
Future<bool> removePackages(
  List<String> packages, {
  required FlutterCommand command,
  required CommandRunner runner,
  required String workingDirectory,
}) async {
  if (packages.isEmpty) throw const FormatException('缺少包名，用法: cli remove <包名> ...');
  packages.forEach(_checkName);
  return _pub('移除依赖', ['remove', ...packages],
      command: command, runner: runner, workingDirectory: workingDirectory);
}

/// 包名不会以 `-` 开头，因此校验后不会被 pub 当成选项。
void _checkName(String name) {
  if (!_packageName.hasMatch(name)) throw FormatException('包名不合法: "$name"');
}

Future<bool> _pub(
  String title,
  List<String> arguments, {
  required FlutterCommand command,
  required CommandRunner runner,
  required String workingDirectory,
}) async {
  final root = findProjectRoot(Directory(workingDirectory));
  if (!File(p.join(root.path, 'pubspec.yaml')).existsSync()) {
    throw const BlocCliException('当前目录不在 Flutter 项目中（找不到 pubspec.yaml）');
  }
  final line = [...command.flutter, 'pub', ...arguments];
  logInfo('$title: ${line.join(' ')}');
  final code = await runner.run(line.first, line.sublist(1), workingDirectory: root.path);
  if (code != 0) {
    logError('$title失败（退出码 $code）');
    return false;
  }
  logSuccess('✅ $title完成');
  return true;
}
