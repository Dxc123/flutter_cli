import 'dart:io';
import 'package:path/path.dart' as path;

import '../scaffold_templates.g.dart';
import 'cli_confirm.dart';
import 'cli_log_until.dart';

/// 加载模板内容，失败返回 null
typedef TemplateLoader = Future<String?> Function(String templatePath);

/// 读取内置的 page / common 模板（见 scaffold_templates/），不需要网络。
///
/// [type] 为 `page` 或 `common`；模板不存在时返回 null。
TemplateLoader bundledTemplateLoader(String type) =>
    (templatePath) async => scaffoldTemplates[type]?[templatePath];

/// 按 {目标文件: 模板路径} 生成文件。
///
/// 已存在的文件需经 [confirm] 同意才覆盖，拒绝则不写入任何文件；
/// 先获取全部模板再写入，任一模板获取失败也不写入，避免留下不完整的目录。
/// 没有出错（包括用户取消）时返回 true。
Future<bool> writeTemplates(
  Map<String, String> files,
  TemplateLoader loader, {
  String Function(String content)? transform,
  Confirm confirm = askUser,
}) async {
  final notFiles = files.keys
      .where((f) => !const [FileSystemEntityType.file, FileSystemEntityType.notFound]
          .contains(FileSystemEntity.typeSync(f)))
      .toList();
  if (notFiles.isNotEmpty) {
    for (final f in notFiles) {
      logError('❌ 目标路径已存在且不是文件: $f');
    }
    logError('未写入任何文件');
    return false;
  }

  final existing = files.keys.where((f) => File(f).existsSync()).toList();
  if (existing.isNotEmpty) {
    logWarning('以下 ${existing.length} 个文件已存在:');
    for (final f in existing) {
      logWarning('  - $f');
    }
    if (!confirm('是否覆盖这些文件？')) {
      logWarning('❎ 已取消，未修改任何文件。');
      return true;
    }
  }

  final contents = <String, String>{};
  for (final MapEntry(key: target, value: template) in files.entries) {
    final content = await loader(template);
    if (content == null) {
      logError('❌ 获取模板失败: $template，未写入任何文件');
      return false;
    }
    contents[target] = transform == null ? content : transform(content);
  }

  var written = 0;
  for (final MapEntry(key: target, value: content) in contents.entries) {
    try {
      final file = File(target);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    } on FileSystemException catch (e) {
      logError('❌ 写入失败: $target → ${e.message} ${e.osError ?? ''}');
      logError('已写入 $written/${contents.length} 个文件，请检查后重试');
      return false;
    }
    written++;
    logSuccess('✅ Created file: $target');
  }
  return true;
}

/// 旧版本下载模板时使用的缓存目录；新版本使用内置模板，不再读写它。
Directory legacyTemplateCacheDir() =>
    Directory(path.join(_getGlobalPackagesPath(), '.template_cache'));

/// 存在旧版本的模板缓存时提示：其中的模板（包括手动修改）不再生效。
void warnIfLegacyTemplateCache() {
  final Directory dir;
  try {
    dir = legacyTemplateCacheDir();
  } on Exception {
    return; // 无法确定主目录时不提示
  }
  if (!dir.existsSync()) return;
  logWarning('检测到旧版本的模板缓存: ${dir.path}');
  logWarning('现在使用 CLI 内置模板，缓存中的模板（包括手动修改）不再生效；可执行 cli -c 清理');
}

/// 清理旧版本遗留的本地模板缓存。
///
/// 现在模板已内置在 CLI 中，不再下载和缓存；此命令只用于删除旧版本留下的
/// `.template_cache` 目录。
Future<void> clearTemplateCache({Confirm confirm = askUser}) async {
  final cacheDir = legacyTemplateCacheDir();

  if (!await cacheDir.exists()) {
    print('📭 No cache to clear.');
    return;
  }

  if (!confirm('将删除旧版本的模板缓存 ${cacheDir.path}（新版本已不再使用，其中手动修改过的模板也会一起删除），是否继续？')) {
    print('❎ Cancelled.');
    return;
  }

  await cacheDir.delete(recursive: true);
  print('🧹 Cleared template cache.');
}

//获取 mac 本地 .pub-cache/global_packages/cli目录
String _getGlobalPackagesPath() {
  return path.join(_getPubCachePath(), 'global_packages/cli');
}

String _getPubCachePath() {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE']; // macOS/Linux 或 Windows
  if (home == null) throw Exception('无法确定主目录');

  final pubCache = env['PUB_CACHE'] ?? path.join(home, '.pub-cache');
  return pubCache;
}
