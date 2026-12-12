# app_template

Flutter 项目（GetX），目录与分层遵循《Flutter 项目（GetX）通用目录结构模版规范》。

## 环境

- Flutter 版本见 `.fvmrc`，所有命令通过 `fvm` 执行
- 状态管理 / 依赖注入 / 路由 / 国际化：`get` 4.x（GetxController、Bindings、GetPage、Translations）
- 网络：`dio`（经 `core/network/ApiClient` 统一封装）
- 序列化：`json_annotation` + `json_serializable`
- 存储：`get_storage`（设置）、`flutter_secure_storage`（会话凭证）
<!-- #db-begin -->
- 本地数据库：`isar_community`（3.4.1，三个包版本保持一致）
<!-- #db-end -->

## 运行

```bash
fvm flutter pub get
fvm dart run build_runner build --delete-conflicting-outputs
fvm flutter run --dart-define-from-file=.env.dev.json
```

- 运行参数放在 `.env.<flavor>.json`（已被 .gitignore 忽略），字段说明见 `docs/dart-defines.example.json`。
- 未传 `API_BASE_URL` 时启动页会提示配置缺失，不进入业务页面。
- 预置登录页调用 `POST /auth/login`，响应格式 `{ "code": 0, "msg": "", "data": { "access_token": "", "user": {} } }`；没有可用后端时登录会提示网络错误，按实际协议修改 `core/api`、`core/models` 即可。
- 原生多环境（Android productFlavors、iOS scheme + xcconfig）未自动配置，需要时按规范第 11 节手动添加，并在 `pubspec.yaml` 中设置 `flutter: default-flavor: dev`。

## 目录

```
lib/
├── main.dart                 # 只调用 bootstrap()
├── bootstrap.dart            # 启动初始化：日志、环境、GetStorage / Settings（及数据库），失败页兜底
├── app/
│   ├── app.dart              # GetMaterialApp
│   ├── bootstrap_failure_app.dart
│   ├── bindings/             # InitialBinding、AppRequestContext
│   ├── middlewares/          # AuthMiddleware、GuestMiddleware
│   ├── routes/               # app_pages.dart + app_routes.dart（Routes / _Paths）
│   ├── modules/<page>/       # bindings / controllers / views（一个页面一个目录）
<!-- #db-begin -->
│   ├── data/<domain>/        # DataSource / Repository（records/ 放 Isar collection）
<!-- #db-end -->
<!-- #nodb-begin -->
│   ├── data/<domain>/        # DataSource / Repository
<!-- #nodb-end -->
│   ├── services/             # AuthService、SettingsService
│   └── theme/
<!-- #db-begin -->
├── core/                     # api、config、constants、database、dialogs、error、logging、models、network、storage、widgets
<!-- #db-end -->
<!-- #nodb-begin -->
├── core/                     # api、config、constants、dialogs、error、logging、models、network、storage、widgets
<!-- #nodb-end -->
├── shared/widgets/           # 跨页面业务组件
└── l10n/                     # AppTranslations、AppLocales、LocaleKeys、langs/
```

## 新增页面

1. 建目录 `lib/app/modules/<page>/{bindings,controllers,views}`（或 `get create page:<page>` 生成后清理示例代码）。
2. 在 `app_routes.dart` 的 `_Paths` 和 `Routes` 各加一个常量。
3. 在 `app_pages.dart` 的 `routes` 中加 `GetPage`，带上 binding 和需要的 middlewares。
4. 跳转用 `Get.toNamed(Routes.XXX)`。

工作规则见 `AGENTS.md`。
