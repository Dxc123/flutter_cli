# 仓库工作规则

## 开发规则
- 使用 `fvm` 执行 Flutter 和 Dart 命令。
- 只格式化本次修改的文件，禁止对整个项目执行格式化。
- 保留已有改动，不得用 `git reset`、`git checkout --` 覆盖或丢弃。
- 未修改依赖时，不得更新 `pubspec.lock`、`Podfile.lock`；不得顺手升级 `get` 版本。
- 只修改当前问题涉及的代码，不顺手重构无关代码。
- 新增页面必须按 `lib/app/modules/<page>/{bindings,controllers,views}` 建目录，并在 `app_routes.dart`（`_Paths` + `Routes`）和 `app_pages.dart`（`GetPage` + binding）注册；跳转只用 `Routes.XXX`。
- 用 get_cli 生成页面后，删除示例代码，检查路由文件没有重复常量和 import。
- Controller 依赖通过构造参数注入；core 内不得 `Get.find` 上层类型。
- 新增 Worker、Stream、Timer 或 Controller 监听时，必须在 `onClose` / `dispose` 中释放。
<!-- #db-begin -->
- Isar collection 只放 `lib/app/data/<domain>/records/`，只有 LocalDataSource 访问 Isar；新增 collection 后加入 `appSchemas` 并执行 build_runner。
<!-- #db-end -->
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
fvm dart format <本次修改的文件>
fvm flutter analyze
fvm flutter test
git diff --check
```
