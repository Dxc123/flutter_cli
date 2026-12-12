# app_template

Flutter 项目（Riverpod），目录与分层遵循《Flutter 项目（Riverpod）通用目录结构模版规范》。

## 环境

- Flutter 版本见 `.fvmrc`，所有命令通过 `fvm` 执行
- 状态管理 / 依赖注入：`flutter_riverpod` 2.x；路由：`go_router`
- 网络：`dio`（经 `core/network/ApiClient` 统一封装）
- 序列化：`json_annotation` + `json_serializable`
- 存储：`shared_preferences`（设置）、`flutter_secure_storage`（会话凭证）
<!-- #db-begin -->
- 本地数据库：`isar_plus`（在 bootstrap 中打开，通过 `isarProvider` 注入）
<!-- #db-end -->
- 国际化：`flutter_localizations` + `intl` + gen-l10n（ARB 在 `lib/l10n`）

## 运行

```bash
fvm flutter pub get
fvm flutter gen-l10n
fvm dart run build_runner build --delete-conflicting-outputs
fvm flutter run --dart-define-from-file=.env.dev.json
```

- 运行参数放在 `.env.<flavor>.json`（已被 .gitignore 忽略），字段说明见 `docs/dart-defines.example.json`。
- 未传 `API_BASE_URL` 时停留在启动页并提示配置缺失。
- 预置登录页调用 `POST /auth/login`，响应格式 `{ "code": 0, "msg": "", "data": { "access_token": "", "user": {} } }`；没有可用后端时登录会提示网络错误，按实际协议修改 `core/api`、`core/models` 即可。
- 原生多环境（Android productFlavors、iOS scheme + xcconfig）未自动配置，需要时按规范第 11 节手动添加，并在 `pubspec.yaml` 中设置 `flutter: default-flavor: dev`。

## 目录

```
lib/
├── main.dart                 # 只调用 bootstrap()
├── bootstrap.dart            # 启动初始化：日志、SharedPreferences / 数据库，ProviderScope overrides，失败页兜底
├── app/                      # 应用壳：app.dart、router/（routerProvider + RouteNames）、theme/
<!-- #db-begin -->
├── core/                     # api、config、constants、database、dialogs、error、logging、models、network、storage、widgets
<!-- #db-end -->
<!-- #nodb-begin -->
├── core/                     # api、config、constants、dialogs、error、logging、models、network、storage、widgets
<!-- #nodb-end -->
├── features/<feature>/       # pages / widgets / providers（datasources、models）
│   ├── startup/              # 启动页、启动失败页
│   ├── auth/                 # 登录、会话（authSessionProvider）
│   ├── app_shell/            # 底部 Tab（StatefulShellRoute）
│   ├── home/ me/             # 示例 Tab 页
│   └── settings/             # 语言、主题（settingsProvider）
├── shared/widgets/           # 跨模块业务组件
└── l10n/                     # app_<locale>.arb + 生成的 app_localizations*.dart
```

工作规则见 `AGENTS.md`。
