/// `generate model` 的输入：`with <文件.json>` 或 `from <网址>`。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../utils/cli_log_until.dart';
import 'command_args.dart';
import 'flutter_project.dart';

/// 获取 `from` 网址的内容，见 [fetchJson]。
typedef FetchJson = Future<String> Function(Uri url);

/// 示例 JSON 的来源：本地文件 [file] 或网址 [url]，二者只有一个。
class JsonSource {
  const JsonSource._(this.file, this.url);

  final String? file;
  final Uri? url;

  /// 解析 [args] 中的 with / from；都没写、都写了或网址无效时抛出 [FormatException]。
  static JsonSource parse(CommandArgs args) {
    final CommandArgs(:withFile, :from) = args;
    if ((withFile == null) == (from == null)) {
      throw const FormatException('请用 with <文件.json> 或 from <网址> 指定 JSON（二选一）');
    }
    return JsonSource._(withFile, from == null ? null : _parseUrl(from));
  }

  /// 没写模型名时，取 JSON 文件名或网址最后一段。
  String defaultName() => _defaultName(file, url);

  /// 读取并解析 JSON；错误信息中不含 JSON 的内容和网址中的参数（可能有 token）。
  Future<Object?> load(FetchJson fetch) async => switch (url) {
        final url? => _decode(await fetch(url), '${url.origin}${url.path}'),
        null => _decode(_readFile(file!), file!),
      };
}

Uri _parseUrl(String value) {
  final url = Uri.tryParse(value);
  if (url == null || !(url.isScheme('http') || url.isScheme('https')) || url.host.isEmpty) {
    throw const FormatException('from 后面需要 http 或 https 网址');
  }
  return url;
}

String _defaultName(String? file, Uri? url) {
  final last = file ?? url!.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '');
  final name = snakeCase(p.basenameWithoutExtension(last));
  if (!name.startsWith(RegExp('[a-z]'))) {
    throw const FormatException('无法从文件名或网址得到模型名，请用 model:<名称> 指定');
  }
  return name;
}

String _readFile(String path) {
  final file = File(path);
  if (!file.existsSync()) throw CliException('找不到 JSON 文件: $path');
  try {
    return file.readAsStringSync();
  } on FileSystemException catch (e) {
    throw CliException('无法读取 $path: ${e.message}');
  }
}

/// 解析 JSON；错误信息只包含来源 [label] 和位置，不包含内容。
Object? _decode(String text, String label) {
  try {
    return jsonDecode(text);
  } on FormatException catch (e) {
    final before = text.substring(0, e.offset ?? text.length).split('\n');
    throw CliException(
        '$label 不是合法的 JSON（第 ${before.length} 行第 ${before.last.length + 1} 列）');
  }
}

/// build.yaml 设置了 `field_rename`：没写键名的字段会按它转换，与 JSON 的键对不上，因此每个字段都要写出键名。
bool usesFieldRename(FlutterProject project) {
  final rename = RegExp(r'''^\s*field_rename\s*:\s*['"]?(\w+)''', multiLine: true)
      .firstMatch(project.read('build.yaml') ?? '')?[1];
  return rename != null && rename != 'none';
}

/// 项目缺少 json_serializable 相关依赖时提示安装命令。
void warnMissingModelDependencies(FlutterProject project) {
  final missing = [
    if (!project.hasDependency('json_annotation')) 'flutter pub add json_annotation',
    if (!project.hasDependency('json_serializable') || !project.hasDependency('build_runner'))
      'flutter pub add --dev build_runner json_serializable',
  ];
  if (missing.isEmpty) return;
  logWarning('⚠️ 项目缺少模型所需的依赖，请先执行：');
  for (final command in missing) {
    logWarning('  $command');
  }
}

/// 示例 JSON 的大小上限。
const _maxBytes = 5 * 1024 * 1024;

const _timeout = Duration(seconds: 30);

/// GET [url] 的内容；非 200、超时或过大时抛出 [CliException]。
Future<String> fetchJson(Uri url) async {
  final client = HttpClient()..connectionTimeout = _timeout;
  Future<String> get() async {
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw CliException('请求失败: HTTP ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > _maxBytes) throw const CliException('响应超过 5 MB，请换成较小的示例');
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  try {
    return await get().timeout(_timeout);
  } on TimeoutException {
    throw CliException('请求超时（${_timeout.inSeconds} 秒）');
  } on IOException catch (e) {
    throw CliException('请求失败: ${_reason(e)}');
  } on ArgumentError {
    // 端口超出范围、重定向到非 http 网址等；原始信息含完整网址
    throw const CliException('请求失败: 网址或重定向的地址无效');
  } on FormatException {
    throw const CliException('请求失败: 网址或重定向的地址无效');
  } finally {
    client.close(force: true);
  }
}

/// 异常的 toString 会带上完整网址（可能含 token），只取说明部分。
String _reason(IOException e) => switch (e) {
      SocketException(:final message) => message,
      TlsException(:final message) => message,
      HttpException(:final message) => message,
      _ => '网络错误',
    };
