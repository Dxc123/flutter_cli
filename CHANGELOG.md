## Unreleased

- `cli obfuscate config` / `apply` 支持自定义路径：`--source-dir`（源码目录，默认 `lib`）和 `--config-file`
  （混淆配置文件，默认源码目录下的 `app_config.json`）；不传时与原来一致。新增 `cli obfuscate --help`，写入失败时还原已改的文件。
- 修复 `cli obfuscate config --dry-run` 忽略 `--dry-run`、照常写入配置的问题：现在只显示将新建或更新的文件和新增数量。
- 新增 Riverpod 项目的增量生成命令（参考 get_cli，按 Riverpod 目录结构规范）：
  - `cli create page|provider|widget|view|datasource|repository|api:<name> [on <module>]`，自动更新接口路径、入参模型、路由和 ARB，并生成 Provider 的单元测试；
    选项 `--param`（带参数的详情页）、`--sync`（表单）、`--global`（全局状态）、`--local`（本地数据源）、`--no-provider`、`--no-build`；
  - `cli generate model[:<name>] [on <module>] with <file.json> | from <url>`，生成接口实体和业务模型（`--no-entity` 只生成业务模型）；
  - `cli generate request with <file.json> | from <url>`，生成 `ApiRequest…Model` 入参模型；
  - `cli generate locales` 支持 Riverpod 项目。
- **行为变化**：在 Riverpod 项目中执行 `cli create page:<name>` 会生成 Riverpod 代码，原来生成 GetX 页面；加 `-t getx` 恢复原行为。
- 新增 Bloc 项目的增量生成命令（参考 get_cli，按 Bloc 目录结构规范）：
  - `cli create page|cubit|bloc|widget|view|repository|api:<name> [on <module>]`，自动更新 `di.dart`、路由和 `api_paths.dart`；
  - `cli generate model[:<name>] [on <module>] with <file.json> | from <url>`，生成 json_serializable 模型；
  - `cli generate locales [dir]`，把 JSON 合并到 ARB 文件。
- 新增 `cli init`（把已有 Flutter 项目改造成规范结构）、`cli install` / `cli remove`（增删依赖）、`cli sort`（整理 import）。
- **行为变化**：在 Bloc 项目中执行 `cli create page:<name>` 会生成 Bloc 代码，原来生成 GetX 页面；加 `-t getx` 恢复原行为。其他项目不受影响。
- **行为变化**：全局选项（`-y` 除外）与子命令同时使用时报错退出（64）。原来会忽略子命令、执行全局选项，例如 `cli create page:home -d` 会去删除资源。
  子命令拼错时（如 `cli instal x -d`）同样报错，不再执行全局选项。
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
