# flutter_cli

Flutter 开发用的命令行工具：一条命令生成规范的项目和页面，并提供图片处理、多语言、代码混淆等常用功能。

模板都内置在工具里，不需要联网下载。

## 安装

需要先装好 Flutter。

```bash
dart pub global activate --source git https://github.com/Dxc123/flutter_cli.git   # 安装 / 更新
dart pub global deactivate cli                                                      # 卸载
```

## 快速上手

```bash
cli create project:my_app -t getx   # 生成一个 GetX 项目
cli create page:home                # 在当前目录生成 GetX 页面
cli --help                          # 查看全部命令
```

## 生成项目

```bash
cli create project:my_app -t getx      # 可选 getx / bloc / riverpod，不写 -t 会让你选
```

生成的是**能直接运行**的项目：目录结构、网络、存储、路由、主题、多语言、示例页面都已就绪，依赖也已装好。

| 类型 | 适合 | 主要用到 |
|---|---|---|
| `getx` | 习惯 GetX 的团队 | GetX、GetStorage、Isar |
| `bloc` | 偏好 Bloc 的团队 | flutter_bloc、get_it、go_router、Hive |
| `riverpod` | 偏好 Riverpod 的团队 | Riverpod 2.x、go_router、Isar |

常用选项：

| 选项 | 作用 |
|---|---|
| `--org com.company` | 包名前缀，默认 `com.example` |
| `--no-db` | 不要 Isar 数据库（GetX / Riverpod 默认带） |
| `--no-pub` | 只生成文件，不装依赖（没网时用） |
| `--flutter <路径>` | 指定 Flutter，默认自动找 fvm 或 flutter |

生成后运行：

```bash
cd my_app
flutter run --dart-define-from-file=.env.dev.json
```

注意：

- 同名目录已存在且不为空时不会生成，避免覆盖你的文件。
- 项目名用小写加下划线，如 `my_app`。
- 接口地址默认是 `https://api.example.com`，在 `.env.dev.json` 里改成你的；没改之前登录会提示网络错误。
- Android / iOS 的多渠道（flavor）配置需要自己加。

## 生成页面和 common 目录（GetX）

```bash
cli create page:user_info   # 生成 modules/user_info/ 下的 controller、binding、view
cli create common           # 生成 common/ 目录（路由、常量、常用扩展等）
```

文件已存在时会先问你是否覆盖，加 `-y` 直接覆盖。

common 里没有 `paddingAll`、`marginAll` 这类扩展，直接用 GetX 自带的即可。

## 其他命令

| 命令 | 作用 |
|---|---|
| `cli -s` | 扫描 assets 目录，写入 `pubspec.yaml` |
| `cli -a` | 生成资源类 `Assets`，代码里直接引用图片 |
| `cli -x` | 用 3x 图生成 1x、2x 图 |
| `cli -w` | png 转 webp，并替换代码里的引用（需安装 `cwebp`，会删除原图） |
| `cli -m` | 批量修改图片 MD5 |
| `cli -d` | 删除没用到的资源 |
| `cli -e` | 把 `assets/languages.xlsx` 转成多语言文件 |
| `cli -g` | 生成 `index.dart`，统一导出当前目录的 Dart 文件 |
| `cli -l` | 清理当前目录下所有 Flutter 项目（flutter clean） |
| `cli -c` | 删除旧版本留下的模板缓存 |
| `cli generate icons` | 用 iconfont 压缩包（默认 `assets/icons_download.zip`）生成图标类 |

会删除或覆盖文件的命令（`-w`、`-x`、`-d`、`-c`、`create page/common`）执行前会确认，加 `-y` 跳过确认。在 CI 等无法交互的环境里必须加 `-y`。

## 代码混淆

先提交代码，再执行：

```bash
cli obfuscate config           # 生成混淆配置 lib/app_config.json
cli obfuscate apply --dry-run  # 预览会改哪些地方
cli obfuscate apply            # 正式混淆（直接改 lib 下的源码）
```

接口文件默认在 `lib/app/common/api`，不在这里时加 `--api-dir <相对 lib 的目录>`。

## 参与开发

```bash
dart pub get
dart analyze --fatal-infos
dart test
```

模板源码：

- `templates/`：`create project` 用的三种项目模板，`_common/` 是三者共用的文件。
- `scaffold_templates/`：`create page` 和 `create common` 用的模板。

改完模板后执行 `dart run tool/bundle_templates.dart` 重新打包，否则改动不会生效（单测会检查这一点）。

`templates/` 里可以用注释标记控制 `--no-db` 时生成什么：

- 文件第一行写 `// #db-only`：只在带数据库时生成这个文件；
- `// #db-begin` … `// #db-end` 之间：只在带数据库时保留；
- `// #nodb-begin` … `// #nodb-end` 之间：只在不带数据库时保留。
