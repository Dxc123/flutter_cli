# app_template

Flutter 项目（Bloc），目录与分层遵循《Flutter项目(Bloc)通用目录结构模版规范》。

## 环境

- Flutter 版本见 `.fvmrc`，所有命令通过 `fvm` 执行
- 状态管理：`flutter_bloc`（简单页面 Cubit，复杂逻辑 Bloc）；依赖注入：`get_it`；路由：`go_router`
- 网络：`dio`（经 `api/api_client.dart` 统一封装，拦截器在 `api/interceptors/`）
- 序列化：`json_annotation` + `json_serializable` + `build_runner`，全局配置见 `build.yaml`
- 存储：`hive_ce`（普通设置）、`flutter_secure_storage`（会话凭证），封装在 `core/storage/local_storage.dart`
- 国际化：`flutter_localizations` + `intl` + gen-l10n（ARB 在 `lib/l10n`）
- 测试：`flutter_test` + `bloc_test`

## 运行

```bash
fvm flutter pub get
fvm flutter gen-l10n
fvm dart run build_runner build --delete-conflicting-outputs
fvm flutter run --dart-define-from-file=.env.dev.json
```

- 接口地址通过 `API_BASE_URL` 注入（`.env.<flavor>.json` 已被 .gitignore 忽略，字段说明见 `docs/dart-defines.example.json`）。
- 预置登录页调用 `POST /auth/login`，响应格式 `{ "code": 0, "msg": "", "data": { "access_token": "", "user": {} } }`；没有可用后端时登录会提示网络错误，按实际协议修改 `api/` 与 `models/` 即可。

## 目录

```
lib/
├── main.dart          # 初始化 Hive、依赖注入，runApp
├── app/               # app.dart（MaterialApp.router + 全局 BlocProvider）、di.dart、router/
├── api/               # api_paths、api_client、api_exception、interceptors/、xxx_api.dart
├── models/            # converters/、common/（BaseResponse、PageData）、<模块>/，models.dart 统一 export
├── core/              # constants、storage、theme、utils、widgets
├── features/<模块>/   # repository/ + presentation/{bloc|cubit, pages, widgets}
└── l10n/              # app_<locale>.arb + 生成的 app_localizations*.dart
test/                  # 目录与 lib/ 一一对应
```

依赖方向：presentation(bloc) → repository → api → models。工作规则见 `AGENTS.md`。
