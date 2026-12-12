Flutter GetX 项目的 Dart 命令行工具。

模板在运行时从 https://github.com/Dxc123/flutter_getx_template 下载并缓存。


从git仓库安装到本地：(需要Flutter环境)

dart pub global activate -sgit https://github.com/Dxc123/flutter_cli.git

列出本地所有的cli 工具
dart pub global list

本地移除：dart pub global deactivate cli


生成page命令(生成 getx 项目目录结构，配合 Git 模版使用，页面名须为小写蛇形)：
cli create page:zt_home 或 cli create --page zt_home
（目标文件已存在时会询问是否覆盖，加 -y 直接覆盖；模板全部下载成功后才写入）

生成common目录命令：
cli create common 或 cli create --common

按目录结构规范生成 Flutter 项目（GetX / Bloc / Riverpod 三选一，不传 -t 时交互选择）：
cli create project:my_app -t getx
cli create project:my_app -t bloc --org com.company
cli create project:my_app -t riverpod --no-db
（执行 flutter create → 写入规范目录与基础代码 → 写入依赖 → pub get / gen-l10n / build_runner；
 Flutter 命令默认依次查找 fvm、flutter，也可用 --flutter "fvm flutter" 或 --flutter /path/to/flutter 指定；
 GetX 默认生成 isar_community、Riverpod 默认生成 isar_plus 本地数据库，--no-db 关闭；Bloc 使用 hive_ce；
 --no-pub 只生成文件不安装依赖；目标目录已存在且不为空时直接报错，不会覆盖（-y 也不会）；
 能确认所用 Flutter 版本已装在 fvm 中时才写入 .fvmrc，否则请在项目内执行 fvm use <版本>）
模板源码在本仓库 templates/ 下，修改后执行 dart run tool/bundle_templates.dart 重新打包


清理本地模板缓存命令：
cli --clear或者cli -c

清理当前目录下所有Flutter项目命令：
cli --clean或者cli -l

导出当前目录下所有dart头文件生成index.dart命令：
cli --generate或者cli -g

批量修改当前目录下所有图片的 MD5 值命令:
cli --md5或者cli -m

批量修改当前目录及其子目录下所有图片格式:png->webp命令:
cli --webp或者cli -w
（需要安装 cwebp；转换后会删除原 PNG，执行前会确认，加 -y 跳过确认）

根据x3图片自动生成x1和x2图片命令:
cli --x1x2或者cli -x
（处理直接位于 3.0x/ 或 3x/ 目录下的 png/jpg，生成到上级目录和 2.0x/(2x/)；已存在的 1x/2x 图会询问是否覆盖，加 -y 直接覆盖）

删除未使用资源功能
cli --delete或者cli -d

读取Excel表格翻译内容生成对应的语言文件
cli --excel或者cli -e

自动扫描资源assets文件夹以及其子文件夹并写入 pubspec.yaml
cli --scan或者cli -s

读取 pubspec.yaml 中 flutter.assets 配，并将assets下的资源生成 Dart 静态资源类 Assets
cli --assets或者cli -a


根据 iconfont 压缩包生成图标类(默认读取 assets/icons_download.zip，可在 pubspec.yaml 的 flutter_icons 下配置 src_zip、assets_dir、dist_file)
cli generate icons

生成或补全混淆配置 lib/app_config.json（已有映射不变，接口目录默认 lib/app/common/api）
cli obfuscate config [--api-dir app/common/api]

按配置混淆接口和模型（直接改写 lib 源码，请先提交代码，可用 --dry-run 预览）
cli obfuscate apply [--dry-run]

跳过确认提示（适用于 -w、-x、-d、-c 和 create）：
cli -y <命令>，如 cli -w -y
（CI 或脚本等读不到输入的环境中，遇到需要确认的操作会报错并以退出码 1 结束，需显式加 -y）

打印命令帮助信息：
cli --help / cli -h
打印 CLI 工具版本：
cli --version / cli -v
