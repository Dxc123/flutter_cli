# flutter_cli

Flutter 项目的 Dart 命令行工具：按目录规范生成 GetX / Bloc / Riverpod 项目、生成 GetX 页面，以及资源处理、多语言、代码混淆等日常命令。

- `cli create project` 的项目模板内置在 CLI 中，离线可用。
- `cli create page` / `cli create common` 的模板在运行时从 [flutter_getx_template](https://github.com/Dxc123/flutter_getx_template) 下载并缓存。

## 安装

需要 Flutter 环境（Dart SDK >= 3.0）。

```bash
# 从 Git 仓库安装
dart pub global activate --source git https://github.com/Dxc123/flutter_cli.git

# 查看已安装的全局工具
dart pub global list

# 卸载
dart pub global deactivate cli
```

## 生成 Flutter 项目

按团队的三份目录结构规范生成**可直接运行**的项目骨架：目录结构、核心基础设施（网络、存储、路由、主题、多语言、错误处理）、预置页面、`AGENTS.md` 和 `README.md`，并装好依赖、生成好代码。

```bash
cli create project:my_app -t getx
cli create project:my_app -t bloc --org com.company
cli create project:my_app -t riverpod --no-db
cli create --project my_app            # 不传 -t 时交互选择类型
```

### 项目类型

| 类型 | 状态管理与路由 | 本地存储 | 多语言 |
|---|---|---|---|
| `getx` | GetxController + Bindings + GetPage | GetStorage、flutter_secure_storage，默认 isar_community | GetX Translations |
| `bloc` | flutter_bloc + get_it + go_router | hive_ce、flutter_secure_storage | gen-l10n（ARB） |
| `riverpod` | flutter_riverpod 2.x + go_router | shared_preferences、flutter_secure_storage，默认 isar_plus | gen-l10n（ARB） |

三种类型都带 dio 网络层、json_serializable 模型和示例测试。

### 选项

| 选项 | 说明 |
|---|---|
| `-t, --type <getx\|bloc\|riverpod>` | 项目类型，不区分大小写；不传时显示菜单选择，非交互环境（CI）必须指定 |
| `--org <包名前缀>` | 传给 `flutter create --org`，默认 `com.example` |
| `--flutter <命令>` | 使用的 Flutter，如 `--flutter "fvm flutter"` 或 `--flutter ~/fvm/versions/3.41.6/bin/flutter`；默认依次查找 PATH 中的 `fvm`、`flutter` |
| `--[no-]db` | 是否生成 Isar 本地数据库，默认生成（GetX: isar_community，Riverpod: isar_plus）；Bloc 按规范使用 hive_ce，不受影响 |
| `--[no-]pub` | 是否执行 `pub get`、`gen-l10n`、`build_runner`，默认执行；`--no-pub` 只生成文件并打印后续命令 |

### 执行过程

1. `flutter create --platforms android,ios` 创建工程；
2. 按所选规范写入目录与基础代码；
3. 写入 `pubspec.yaml` 依赖、`flutter.assets`，在 `.gitignore` 中追加环境变量与签名文件规则；
4. 执行 `flutter pub get` →（Bloc / Riverpod）`flutter gen-l10n` → `dart run build_runner build`；
5. 能确认所用 Flutter 版本已装在 fvm 中时写入 `.fvmrc`，否则请在项目内执行 `fvm use <版本>`。

生成后运行：

```bash
cd my_app
flutter run --dart-define-from-file=.env.dev.json
```

### 注意

- 目标目录已存在且不为空时直接报错，不会覆盖（`-y` 也不会）。
- 项目名须为小写蛇形，不能是 Dart 关键字，也不能与生成项目依赖的包同名（如 `dio`、`go_router`）。
- 任一步骤失败时会保留已生成的文件，并打印需要在项目目录继续执行的命令。
- 预置登录请求默认指向 `https://api.example.com`，没有后端时提示网络错误属于预期；接口地址在 `.env.dev.json` / `.env.prod.json` 中修改。
- 只生成 `.env.*.json` 与 `docs/dart-defines.example.json`，Android productFlavors / iOS Scheme 等原生 flavor 需按项目 README 手动配置。

## 页面与目录（GetX）

```bash
# 生成 GetX 页面（页面名须为小写蛇形）
cli create page:zt_home        # 或 cli create --page zt_home

# 生成 common 目录结构
cli create common              # 或 cli create --common
```

目标文件已存在时会询问是否覆盖，加 `-y` 直接覆盖；模板全部下载成功后才写入。

## 资源与代码工具

| 命令 | 说明 |
|---|---|
| `cli -c` / `--clear` | 清理本地模板缓存 |
| `cli -l` / `--clean` | 清理当前目录下所有 Flutter 项目 |
| `cli -g` / `--generate` | 导出当前目录下所有 Dart 文件，生成 `index.dart` |
| `cli -m` / `--md5` | 批量修改当前目录下所有图片的 MD5 值 |
| `cli -w` / `--webp` | 当前目录及子目录的 png 批量转 webp，并修改代码引用（需安装 `cwebp`；转换后删除原 PNG，执行前会确认） |
| `cli -x` / `--x1x2` | 根据 3x 图生成 1x、2x 图（处理直接位于 `3.0x/` 或 `3x/` 下的 png/jpg；已存在时询问是否覆盖） |
| `cli -d` / `--delete` | 删除未使用的资源 |
| `cli -e` / `--excel` | 读取 `assets/languages.xlsx` 翻译内容，生成对应的语言文件 |
| `cli -s` / `--scan` | 扫描 assets 及其子目录并写入 `pubspec.yaml` |
| `cli -a` / `--assets` | 按 `pubspec.yaml` 的 `flutter.assets` 生成静态资源类 `Assets` |
| `cli generate icons` | 根据 iconfont 压缩包生成图标类（默认读取 `assets/icons_download.zip`，可在 `pubspec.yaml` 的 `flutter_icons` 下配置 `src_zip`、`assets_dir`、`dist_file`） |

## 代码混淆

```bash
# 生成或补全混淆配置 lib/app_config.json（已有映射不变，接口目录默认 lib/app/common/api）
cli obfuscate config [--api-dir app/common/api]

# 按配置混淆接口和模型（直接改写 lib 源码，请先提交代码）
cli obfuscate apply [--dry-run]
```

## 通用选项

| 选项 | 说明 |
|---|---|
| `-y` / `--yes` | 跳过确认提示，适用于 `-w`、`-x`、`-d`、`-c` 和 `create page` / `create common`，如 `cli -w -y`。CI 等读不到输入的环境中，遇到需要确认的操作会报错并以退出码 1 结束，需显式加 `-y` |
| `-h` / `--help` | 打印帮助；`cli create --help` 查看 create 子命令帮助 |
| `-v` / `--version` | 打印版本 |

## 开发

```bash
dart pub get
dart analyze --fatal-infos
dart test
```

项目模板的源码在 `templates/`（`_common/` 为三种类型共用的文件，`getx/`、`bloc/`、`riverpod/` 为各类型文件），以真实的 Flutter 代码编写，包名占位为 `app_template`。修改后需重新打包：

```bash
dart run tool/bundle_templates.dart   # 生成 lib/cli_create_project/templates.g.dart
```

单测会检查 `templates.g.dart` 是否与 `templates/` 一致。模板中可用以下标记按 `--[no-]db` 条件生成（注释前缀可为 `//`、`#` 或 `<!--`）：

- 首行 `// #db-only`：整个文件只在启用数据库时生成；
- `// #db-begin` … `// #db-end`：只在启用数据库时保留；
- `// #nodb-begin` … `// #nodb-end`：只在不启用数据库时保留。
