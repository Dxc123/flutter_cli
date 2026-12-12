import 'dart:io';

import 'package:cli/cli_create_project/template_bundle.dart';

/// 把模板源码打包成 Dart 常量，运行时不再依赖网络或本地文件：
/// - templates/ → lib/cli_create_project/templates.g.dart（`create project`）
/// - scaffold_templates/ → lib/scaffold_templates.g.dart（`create page` / `create common`）
///
/// 在 CLI 仓库根目录执行：dart run tool/bundle_templates.dart
void main() {
  _bundle(
    sourceDir: templatesSourceDir,
    outputPath: bundledTemplatesPath,
    render: bundleTemplates,
  );
  _bundle(
    sourceDir: scaffoldTemplatesSourceDir,
    outputPath: bundledScaffoldTemplatesPath,
    render: bundleScaffoldTemplates,
  );
}

void _bundle({
  required String sourceDir,
  required String outputPath,
  required String Function(Map<String, Map<String, String>> sources) render,
}) {
  final sources = readTemplateSources(Directory(sourceDir));
  if (sources.isEmpty) {
    stderr.writeln('未找到模板目录 $sourceDir/，请在 CLI 仓库根目录执行');
    exit(1);
  }
  File(outputPath).writeAsStringSync(render(sources));
  final counts = sources.entries.map((e) => '${e.key}: ${e.value.length}').join(', ');
  stdout.writeln('已生成 $outputPath（$counts 个文件）');
}
