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

## 本地补丁（1.9.114 起，改动过 `lib/` 源码）

本 App 只做中文。上游把这些串硬编码成英文常量，只进语义树、不上画面，所以在中文界面里读屏会念「Dismiss」「Collapsed, Drag handle」。`MaterialApp` 上的 `zh_CN` + `GlobalMaterialLocalizations` 管不到它们（它们不走 `Localizations`），只能就地改默认值：

| 文件 | 改动 |
| --- | --- |
| `components/bottom_sheets/res/m3e_bottom_sheet_strings.dart` | dragHandle / expand / collapse / dismiss / close / preview / collapsed / expanded / fullScreen 改中文 |
| `components/dialogs/res/m3e_dialog_strings.dart` | 全部 9 条改中文（含遮罩 dismiss、discard 系列兜底文案） |
| `components/side_sheets/res/m3e_side_sheet_strings.dart` | close / back / dismiss 改中文 |
| `components/search/res/m3e_search_constants.dart` | dismissBarrierLabel / clearButtonTooltip / backButtonTooltip 改中文 |
| `components/snackbar/m3e_snackbar.dart` | 关闭按钮内联 `semanticLabel: 'Dismiss'` 改「关闭」 |
| `components/text_fields/m3e_text_fields.dart` | 清空 / 显示密码 / 隐藏密码 / 错误 的默认语义串改中文 |
| `components/navigation_rail/m3e_navigation_rail.dart` | expandTooltip / collapseTooltip 改中文 |

升级上游版本时，这 7 个文件要按上表重新打一遍，否则读屏又会蹦英文。`components/lists`、`carousel`、`split_buttons` 里还有几处英文串（`Expand`/`Collapse`/`Back`/`Clear`），本 App 没用到这些组件，故未改；哪天用上了再补。

## 升级流程

要升到新的上游版本时：先把新版本解包对照 `lib/` 差异，再整体替换本目录的 `lib/`，然后跑 `flutter pub get` → `flutter analyze` → `flutter test`。因为 `AppSpace/AppRadius` 等 token 与各 `App*` 外壳都是按本版本的参数面写的，上游若改了构造签名，改动会集中在 `lib/widgets/app_*.dart` 里，而不是散落在业务页面。