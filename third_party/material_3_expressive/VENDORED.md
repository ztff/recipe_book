# material_3_expressive（vendored）

本目录是本工程唯一的第三方 UI 依赖，vendor 进来是为了在 pub 上该包后续发版时**不被悄悄换掉**——它的组件 API 还在 `under development` 状态，一次小版本升级就可能改动构造参数或观感，直接吃 upstream 会把整个 App 的样式变成不可控变量。

- 包名 / 版本：`material_3_expressive` **1.2.3**
- 上游：https://github.com/paadevelopments/material_3_expressive
- 原始来源：pub.dev（镜像 `pub.flutter-io.cn`）的发布包 `material_3_expressive-1.2.3`
- 引入日期：2026-11-29（1.7.39 起精确锁版本使用，1.7.40 收尾时 vendor 到此处）
- 协议：MIT（见 `LICENSE`），上游 `NOTICE` 一并保留

## 改动说明

只做了两处与代码无关的处理，`lib/` 下的源码**一行未改**：

1. 去掉了 `example/`、`test/`、`doc/`、`analysis_options.yaml`，只保留运行期需要的 `lib/` 与几份说明文件。
2. 重写了 `pubspec.yaml`：删掉 `dev_dependencies`（上游 dev 依赖里有 `klin_dart` 的 `path: tools/klin_dart`，随包拷贝会解析失败），加上 `publish_to: 'none'` 防止被误当成可发布包。运行期 `dependencies` 与 `environment` 保持与上游一致。

## 升级流程

要升到新的上游版本时：先把新版本解包对照 `lib/` 差异，再整体替换本目录的 `lib/`，然后跑 `flutter pub get` → `flutter analyze` → `flutter test`。因为 `AppSpace/AppRadius` 等 token 与各 `App*` 外壳都是按本版本的参数面写的，上游若改了构造签名，改动会集中在 `lib/widgets/app_*.dart` 里，而不是散落在业务页面。