import 'dart:io';

import 'package:cli/cli_create_project/template_bundle.dart';

/// 把 templates/ 下的项目模板打包成 lib/cli_create_project/templates.g.dart。
///
/// 在 CLI 仓库根目录执行：dart run tool/bundle_templates.dart
void main() {
  final sources = readTemplateSources(Directory(templatesSourceDir));
  if (sources.isEmpty) {
    stderr.writeln('未找到模板目录 $templatesSourceDir/，请在 CLI 仓库根目录执行');
    exit(1);
  }
  File(bundledTemplatesPath).writeAsStringSync(bundleTemplates(sources));
  final counts = sources.entries.map((e) => '${e.key}: ${e.value.length}').join(', ');
  stdout.writeln('已生成 $bundledTemplatesPath（$counts 个文件）');
}
