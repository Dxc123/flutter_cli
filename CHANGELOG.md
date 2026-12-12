## Unreleased

- 新增 `cli create project:<name>`：按 GetX / Bloc / Riverpod 三份目录结构规范生成可运行的 Flutter 项目骨架
  （`-t/--type`、`--org`、`--flutter`、`--no-db`、`--no-pub`），模板内置在 `templates/`，由 `tool/bundle_templates.dart` 打包。
- `cli create page` / `cli create common` 的模板改为内置在 CLI 中（`scaffold_templates/`），不再从 GitHub 下载，离线可用；
  移除 `http` 依赖，`cli -c` 仅用于清理旧版本遗留的 `.template_cache`。
- common 模板的 `extension/widget_padding_extension` 删除与 GetX `WidgetPaddingX` / `WidgetMarginX` 同名的
  `paddingXxx` / `marginXxx`（同时导入会报 ambiguous_extension_member_access），改用 GetX 自带扩展。

## 1.0.0

- Initial version.
