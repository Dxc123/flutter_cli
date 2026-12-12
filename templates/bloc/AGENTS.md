# 仓库工作规则

## 开发规则
- 使用 `fvm` 执行 Flutter 和 Dart 命令。
- 只格式化本次修改的文件，禁止对整个项目执行格式化。
- 保留已有改动，不得用 `git reset`、`git checkout --` 覆盖或丢弃。
- 未修改依赖时，不得更新 `pubspec.lock`、`Podfile.lock`。
- 只修改当前问题涉及的代码，不顺手重构无关代码。
- 依赖方向：presentation(bloc) → repository → api → models，单向；`features/` 下各模块之间禁止互相 import，共用内容提取到 `core/` 或 `models/`。
- Bloc 不直接调用 `api/`，统一经过 repository；简单页面用 Cubit，事件多、逻辑复杂的用 Bloc。
- 全局 Bloc 在 `app/app.dart` 提供，页面级 Bloc 在对应 GoRoute 的 builder 中提供。
- 新增模型放 `lib/models/<模块>/`，按规范第 13 节检查清单处理，并在 `models.dart` 中 export。
- `*.g.dart` 为生成文件，禁止手动修改，统一提交到 git。
- 新增 Stream 订阅或 Controller 时，必须在对应生命周期结束时取消（`close` / `dispose`）。
- 回复、项目文档、代码注释优先使用中文。

## 临时文件
- 只为验证本次修改新增的测试文件，验证通过后删除（除非要求保留）。

## 完成前验证
- 运行相关测试与静态分析；运行 `git diff --check`。
- 验证失败不得宣称已修复；未经要求不提交、不推送。

## 常用命令
```bash
fvm flutter pub get
fvm dart run build_runner build --delete-conflicting-outputs
fvm flutter gen-l10n
fvm dart format <本次修改的文件>
fvm flutter analyze
fvm flutter test
git diff --check
```
