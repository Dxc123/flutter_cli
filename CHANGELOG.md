## Unreleased

- `cli obfuscate config` 的敏感词表补充 777 个词，并新增 11 个子串片段：按 Apple 审核敏感词规则对整个混淆词池逐词审读，
  覆盖审核/评估、演示/测试/开发、支付/收益/提现、代理/抓包、色情低俗与粗口、赌博、毒品烟酒、宗教、政治与种族、暴力死亡、未成年等，
  可用词池由约 3850 个降到约 3070 个。
- 修复 `cli obfuscate` 把普通标识符里的片段误当成 `v_xxx_v` / `r_xxx_r` 标记的问题：例如 `Icons.star_border_rounded`
  会让 `config` 生成假的根参数 `r_border_r`，`apply` 后代码被改坏；现在标记前后不能紧挨字母或数字。
- 新增 `cli create project:<name>`：按 GetX / Bloc / Riverpod 三份目录结构规范生成可运行的 Flutter 项目骨架
  （`-t/--type`、`--org`、`--flutter`、`--no-db`、`--no-pub`），模板内置在 `templates/`，由 `tool/bundle_templates.dart` 打包。
- `cli create page` / `cli create common` 的模板改为内置在 CLI 中（`scaffold_templates/`），不再从 GitHub 下载，离线可用；
  移除 `http` 依赖，`cli -c` 仅用于清理旧版本遗留的 `.template_cache`。
- common 模板的 `extension/widget_padding_extension` 删除与 GetX `WidgetPaddingX` / `WidgetMarginX` 同名的
  `paddingXxx` / `marginXxx`（同时导入会报 ambiguous_extension_member_access），改用 GetX 自带扩展。

## 1.0.0

- Initial version.
