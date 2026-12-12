# 仓库工作规则

## 开发规则
- 使用 `fvm` 执行 Flutter 和 Dart 命令。
- 只格式化本次修改的文件，禁止对整个项目执行格式化。
- 保留已有改动，不得用 `git reset`、`git checkout --` 覆盖或丢弃。
- 未修改依赖时，不得更新 `pubspec.lock`、`Podfile.lock`。
- 只修改当前问题涉及的代码，不顺手重构无关代码。
- 新增业务模块放 `lib/features/<feature>/{pages,widgets,providers}`；DataSource 放 `providers/datasources/`，页面状态放 `providers/models/`。
- 跳转用 `RouteNames`（`context.goNamed` / `pushNamed`），业务代码不写路径字符串。
- core 不得 import features、shared、app；core 需要的业务数据通过 Provider 抽象在 bootstrap 中 override。
- 新增 Event、Stream 或 Controller 监听时，必须在对应生命周期结束时取消（`ref.onDispose` / `dispose`）。
- 界面文案只写在 `lib/l10n/*.arb`，修改后执行 `fvm flutter gen-l10n`。
- 回复、项目文档、代码注释优先使用中文。

## 临时文件
- 只为验证本次修改新增的测试文件，验证通过后删除（除非要求保留）。

## 完成前验证
- 运行相关测试与静态分析；运行 `git diff --check`。
- 验证失败不得宣称已修复；未经要求不提交、不推送。

## 常用命令
```bash
fvm flutter pub get
# #db-begin
fvm dart run build_runner build --delete-conflicting-outputs   # json_serializable / Isar 生成
# #db-end
# #nodb-begin
fvm dart run build_runner build --delete-conflicting-outputs   # json_serializable 生成
# #nodb-end
fvm flutter gen-l10n
fvm dart format <本次修改的文件>
fvm flutter analyze
fvm flutter test
git diff --check
```
