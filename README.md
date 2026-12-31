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
cli create page:home                # 生成页面，按当前项目自动选择 GetX、Bloc 或 Riverpod 写法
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

### 改造已有项目

在用 `flutter create` 建好的项目根目录执行，补齐规范的目录、依赖和配置：

```bash
cli init -t bloc       # 可选 getx / bloc / riverpod
```

- `pubspec.yaml` 的 `environment.sdk` 下限要在 3.8 以上（Flutter 3.32+），否则生成的代码无法编译。
- 与已有文件冲突时先列出来让你确认，加 `-y` 直接覆盖；请先提交代码。没改过的计数器示例会直接替换。
- 已有的 `README.md`、`AGENTS.md`、`.env.*.json` 保留；`lib/` 下模板里没有的文件不会改动，需要自己迁移。
- `--no-db`、`--no-pub`、`--flutter` 与 `create project` 相同。

## Bloc 项目

以下命令在 Bloc 项目（`pubspec.yaml` 里有 `flutter_bloc`）的任意子目录都能执行。`on <模块>` 指定 `lib/features/` 或 `lib/models/` 下的目录，不写时与名称相同。

### 生成功能代码

```bash
cli create page:order                  # 页面 + Cubit + 仓库 + 测试，并注册路由和依赖注入
cli create page:order_detail on order  # 放进已有的 order 模块
cli create page:pay on order --bloc    # 用 Bloc（event / state）代替 Cubit
cli create cubit:filter on order       # 只生成 Cubit，bloc:<名称> 同理
cli create widget:order_card on order  # 模块内组件；不写 on 时放在 lib/core/widgets/
cli create api:order                   # 接口类 + 路径常量 + 依赖注入
cli create repository:order            # 仓库，有同名接口类时自动注入
```

会自动修改 `app/di.dart`、`app/router/`、`api/api_paths.dart`。找不到合适的插入位置时不会硬改，而是打印需要手动添加的代码。重复执行不会重复添加。

类名与 Flutter 或常用依赖重名（如 `page:form` 的 `FormState`）、路由路径已被占用、已有方法的签名不同时会报错，不写入任何文件。

### 根据 JSON 生成模型

```bash
cli generate model:order on order with assets/models/order.json
cli generate model:order on order from https://example.com/api/order
```

- 每个类一个文件，放在 `lib/models/<模块>/`，自动更新 `models.dart` 并执行 `build_runner`。
- 接口外层的 `code / msg / data` 和分页结构会自动去掉。
- 名称以 `_request` 结尾时生成只有 `toJson` 的请求模型。
- 嵌套对象与已有类重名时直接复用并提示，请确认字段一致。重新生成时只改写本模型上次生成的嵌套类（带“… 的嵌套模型”注释）；模型文件里还有自己加的类、扩展等代码时会拒绝重新生成。
- 字段类型按示例推断，值为 `null` 或空列表时无法推断，请检查生成结果。

### 多语言

```bash
cli generate locales                   # 把 assets/locales/<语言>.json 合并到 lib/l10n/*.arb
cli generate locales i18n              # 指定目录
```

`zh_CN` 这类默认地区合并到 `app_zh.arb`，`zh_TW`、`en_GB` 等写入各自的 ARB。只有 `en_GB` 而项目中没有 `app_en.arb` 时两个都写，因为 gen-l10n 要求每种语言都有不带地区的 ARB。

`generate` 命令加 `--no-build` 时只生成文件，不执行 `build_runner` / `gen-l10n`。

## Riverpod 项目

以下命令在 Riverpod 项目（`pubspec.yaml` 里有 `flutter_riverpod`）的任意子目录都能执行，目录和写法按《Flutter 项目(Riverpod) 通用目录结构模版规范》。`on <模块>` 指定 `lib/features/` 下的目录，不写时与名称相同。

建议先用 `generate model` 生成模型，再创建页面，页面会直接使用同名的模型。没有模型时先用 `Map<String, dynamic>`，之后生成了模型再执行一次 `create page` 就会换过来。

### 生成功能代码

```bash
cli create page:order                                      # 分页列表页
cli create page:order_detail on order --param order_id     # 详情页，路由 /order/detail/:orderId
cli create page:order_create on order --sync               # 表单页
cli create page:about on settings --no-provider            # 只要页面和路由
cli create provider:cart --global                          # 只生成 Provider 部分；--global 不加 autoDispose
cli create widget:order_card on order                      # 模块内组件；不写 on 放 lib/shared/widgets/，on core 放 lib/core/widgets/
cli create datasource:order                                # 远端数据源（列表 + 详情）
cli create datasource:draft on order --local               # 本地数据源，读写 SettingsStore
cli create repository:order                                # 仓库接口和实现，转发数据源的方法
cli create api:order                                       # 只生成接口路径 lib/core/api/order_api.dart
```

`create page` 生成并接好以下内容：

| 内容 | 位置 |
|---|---|
| 页面 | `features/<模块>/pages/` |
| Notifier 和状态 | `features/<模块>/providers/`、`providers/models/` |
| 数据源和它的 Provider | `providers/datasources/`、`<模块>_repository_provider.dart`，整个模块共用 |
| 接口路径、入参模型 | `core/api/`、`core/models/api_request_models.dart` |
| 路由 | `app/router/`；项目已按模块拆分路由，或路由达到 30 条时，写到 `features/<模块>/<模块>_routes.dart` |
| 标题文案 | `lib/l10n/*.arb`，先用英文占位，请补充翻译 |
| Provider 的单元测试 | `test/features/<模块>/`，用 `test/support/api_adapter.dart` 返回协议 JSON |

- 接口路径（如 `/order/list`）和字段名按约定生成，请改成实际的接口。
- 有 `authSessionProvider` 时，未登录不发请求，切换账号后自动重新加载；`auth`、`startup` 模块除外。
- 模块里有仓库时，新页面从仓库取数据，方法会同时加到数据源和仓库；已有页面不会改动，命令会列出来。
- 已有的数据源、它的 Provider（变量名不限）和入参模型直接沿用；测试中手写的 Fake 会补上新增的方法。
- 修改了 ARB 或模型时自动执行 `gen-l10n` / `build_runner`，加 `--no-build` 只提示命令。
- 找不到合适的插入位置时打印需要手动添加的代码；重复执行不会重复添加，也不会改动已经修改过的 Notifier。名称、路由已被占用时报错，不写入任何文件。
- 规范基于 Riverpod 2.x。使用 3.x 的项目不能生成 Notifier（`create page`、`create provider`），其他命令可用。

### 根据 JSON 生成模型

```bash
cli generate model:order with assets/models/order.json               # 或 from <网址>
cli generate model:order_item on order with assets/models/item.json  # 写入 order 的模型文件
cli generate request with assets/models/create_order.json            # 入参模型
```

- `generate model` 生成两层：接口实体 `core/models/api_order_entity.dart`（与接口字段一一对应，都可空）和业务模型 `core/models/order_models.dart`（字段有默认值，时间戳转 `DateTime`，0/1 开关转 `bool`）。自动更新 `index.dart` 并执行 `build_runner`。
- 接口字段简单时加 `--no-entity`，只生成业务模型，由它直接解析 JSON。
- 接口外层的 `code / message / data` 和分页结构会自动去掉。
- 重新生成时保留自己加的方法和注释；如果改过生成的代码会拒绝，并指出改了哪个类的哪个成员。
- 嵌套对象与已有类重名时，字段和类型都能容纳示例才复用，否则加上父类名前缀单独生成，并提示原因。
- `generate request` 的类名由字段组合决定，如 `ApiRequestAddressIdRemarkModel`，写入 `api_request_models.dart`；已有相同字段的类时直接使用。
- 字段类型按示例推断，值为 `null` 或空列表时无法推断，请检查生成结果。

`cli generate locales` 用法见 Bloc 项目的[多语言](#多语言)。

## 依赖和 import

任何 Dart / Flutter 项目都能用：

```bash
cli install dio path:1.6.4             # 添加依赖，--dev 添加到 dev_dependencies
cli remove dio
cli sort .                             # 整理 lib/ 下的 import，也可以传文件或目录
```

## 生成页面和 common 目录（GetX）

不在 Bloc、Riverpod 项目里时，`create page` 生成 GetX 页面；在这两种项目里可以加 `-t getx` 指定。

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

会删除或覆盖文件的命令（`-w`、`-x`、`-d`、`-c`、`create`、`generate model/request/locales`、`init`）执行前会确认，加 `-y` 跳过确认。在 CI 等无法交互的环境里必须加 `-y`。

## 代码混淆

先提交代码，再执行：

```bash
cli obfuscate config --dry-run  # 预览会写到哪个文件、新增多少映射
cli obfuscate config            # 生成混淆配置 lib/app_config.json
cli obfuscate apply --dry-run   # 预览会改哪些文件
cli obfuscate apply             # 正式混淆（直接改 lib 下的源码）
```

`--dry-run` 不写入任何文件。混淆词是随机取的，所以 `config` 的预览只显示数量，不显示具体的词。

目录结构不同时用下面的选项指定，不写就用默认值：

| 选项 | 作用 | 默认值 | 相对路径的起点 |
|---|---|---|---|
| `--source-dir <目录>` | 要扫描和混淆的源码目录 | `lib` | 项目根目录 |
| `--api-dir <目录>` | 收集接口路径的目录，只用于 `config` | `app/common/api` | 源码目录 |
| `--config-file <文件>` | 混淆配置文件，上级目录不存在时自动创建 | 源码目录下的 `app_config.json` | 项目根目录 |

默认结构，不需要加选项：

```text
my_app/
├── pubspec.yaml
└── lib/
    ├── app_config.json      # 生成的混淆配置
    └── app/common/api/      # 接口文件
```

自定义结构：

```text
my_app/
├── pubspec.yaml
├── tool/obfuscate.json      # 生成的混淆配置
└── client/src/
    └── network/             # 接口文件
```

```bash
cli obfuscate config --source-dir client/src --api-dir network --config-file tool/obfuscate.json
cli obfuscate apply --source-dir client/src --config-file tool/obfuscate.json
```

- `apply` 的 `--source-dir`、`--config-file` 要与 `config` 一致。
- 在项目的任意子目录都能执行；也可以用绝对路径，路径中有空格时加引号。
- 接口文件分散在多个目录时，对每个目录各执行一次 `config --api-dir <目录>`，结果会合并到同一个配置文件。
- 配置文件已存在时保留其中的映射，只补充新的；`packageGroup` 和三个映射以外的内容不保留，不要指向其他用途的 JSON 文件。
- 指定了 `--source-dir` 时，会跳过其中的隐藏目录、`Pods`、`node_modules` 和工程的 `build` 目录。

## 参与开发

```bash
dart pub get
dart analyze --fatal-infos
dart test
```

模板源码：

- `templates/`：`create project` 用的三种项目模板，`_common/` 是三者共用的文件。
- `scaffold_templates/`：`create page`、`create common` 用的模板，`bloc/`、`riverpod/` 是对应项目各 `create` 命令用的模板。

改完模板后执行 `dart run tool/bundle_templates.dart` 重新打包，否则改动不会生效（单测会检查这一点）。

`templates/` 里可以用注释标记控制 `--no-db` 时生成什么：

- 文件第一行写 `// #db-only`：只在带数据库时生成这个文件；
- `// #db-begin` … `// #db-end` 之间：只在带数据库时保留；
- `// #nodb-begin` … `// #nodb-end` 之间：只在不带数据库时保留。
