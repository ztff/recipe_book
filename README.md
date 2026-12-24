# 我的食谱 · Recipe Book

[![build](https://github.com/ztff/recipe_book/actions/workflows/build.yml/badge.svg)](https://github.com/ztff/recipe_book/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/ztff/recipe_book)](https://github.com/ztff/recipe_book/releases)
[![license](https://img.shields.io/github/license/ztff/recipe_book)](LICENSE)

一款**本地优先**的菜谱应用：结构化食材、拼音首字母搜索、烹饪模式计时、采购清单自动合并，支持菜谱链接导入和本地 OCR。
一套 Flutter 代码同时构建 **Android** 与 **Windows 桌面**。菜谱与图片默认只保存在本机，无账号、无云同步、无统计上报。

> 本项目代码由 AI 辅助编写。
>
> 以 MIT 协议开源，详见 [LICENSE](LICENSE)。

<p align="center">
  <img src="docs/screenshots/android-list.png" width="24%" alt="菜谱列表">
  <img src="docs/screenshots/android-detail.png" width="24%" alt="菜谱详情">
  <img src="docs/screenshots/android-cook.png" width="24%" alt="烹饪模式">
  <img src="docs/screenshots/android-shopping.png" width="24%" alt="采购清单">
</p>
<p align="center">
  <sub>Android：菜谱列表 · 详情页 · 烹饪模式 · 采购清单</sub>
</p>

<p align="center">
  <img src="docs/screenshots/android-dark.png" width="24%" alt="深色主题">
  <img src="docs/screenshots/android-settings.png" width="24%" alt="设置与整库备份">
  <img src="docs/screenshots/android-theme.png" width="24%" alt="外观设置：深色 + 绿色主题">
</p>
<p align="center">
  <sub>深色主题 · 设置与整库备份 · 主题模式 / 主题色 / 字号</sub>
</p>

<p align="center">
  <img src="docs/screenshots/desktop-dark.png" width="88%" alt="Windows 桌面端（深色主题）">
</p>
<p align="center">
  <sub>Windows 桌面端：宽屏时切换为左侧导航栏，支持 ↑↓ / 空格 / Esc 快捷键</sub>
</p>

## 特性

- **结构化食材** — 每条食材 = 分组（主料 / 辅料 / 调料）+ 名称 + 数量 + 单位；支持「适量 / 少许」这类模糊量
- **分步做法** — 步骤可排序、可配图、每步可挂计时（1 分 ~ 20 分）；详情页保留原文空格与行尾标签，整行左滑打勾/取消，全部完成可评分或跳过并记录做菜次数
- **拼音首字母搜索** — 输入 `xhs` 直接命中「西红柿炒鸡蛋」；也能按食材名、标签反查
- **多维度筛选** — 菜系 / 用时 / 自由标签 / 收藏 / 想做 / 一个月没做（从没做过或满 30 个自然日）；按最近更新、最久没做、做得多、用时短、评分高、名称排序
- **收藏与想做** — 每道菜谱可分别标记「收藏」（常做）和「想做」（待尝试），详情页一键切换，列表按标记筛选，切换不改变排序
- **菜谱链接导入** — 支持下厨房、懒饭、豆果美食、美食杰、日日煮和小红书：粘贴链接或整段分享文案即可导入菜名、简介、用料、步骤、小贴士与配图；Android 可把链接通过系统分享发送到本应用
  - 下厨房遇到人机验证时打开内置 WebView，验证通过后继续读取
  - 小红书图文笔记优先解析正文，正文不完整时对图集前 12 张图做本地 OCR；视频笔记只导入标题、正文和封面，用料和步骤需手动补充（不做视频画面识别）
  - 微信小程序短链 `#小程序://…` 会提示改用截图识别或网页链接
- **图片识别录入** — 对着菜谱照片或截图，Android 本地离线识别文字，自动填好菜名、食材、步骤，可逐条修改并框选步骤图
- **烹饪模式** — 大字一屏一步、屏幕常亮、步骤计时器（响铃 + 震动），结束自动弹评分
- **桌面快捷键** — ↑↓ / ←→ 翻步骤，空格 开始·暂停计时，Esc 结束
- **采购清单** — 勾选多道菜，食材自动合并去重（克/千克、毫升/升 归一相加，模糊量归并）
- **附近设备分享** — 同局域网两台设备直传菜谱；「接收附近设备发来的菜谱」默认关闭，不打开不监听端口
- **菜谱纯文本分享** — 详情页「更多」可复制菜谱文本（菜名、分类用时份量、简介、分组用料、步骤、小贴士），用料按详情页当前份量换算；Android 还可调起系统分享面板发给其他应用
- **做菜记录** — 做过几次、上次何时做的、最近评分，列表卡片直接显示角标
- **整库备份** — 数据库 + 全部图片打包成一个 zip（走系统「保存到文件」，可存到任意目录），换设备后导入还原；数据与备份页「从备份导入」还可直接点选 `Download/recipe_book_backup` 里的自动备份恢复
- **图片占用与清理** — 数据与备份页新增「图片占用与清理」：统计 `images/` 总占用与文件数，拆开显示被引用、孤儿图（未被引用）和临时残留；可手动清理孤儿图，引用集为空时只清临时文件、正常图保留保护
- **外观可调** — 跟随系统 / 浅色 / 深色三态切换，6 套主题色，全局字号 85% ~ 135%
- **烹饪模式开关** — 屏幕常亮、计时提示音、计时震动可分别关闭
- **默认排序** — 打开列表时按最近更新 / 最久没做 / 做得多 / 用时短 / 评分高 / 名称排列，不用每次点
- **开箱即用** — 首次启动自带 8 道示例菜，可一键重置或清空

## 安装

### Android

从 [Releases](../../releases) 下载对应 ABI 的 APK：

| 文件 | 适用 |
| --- | --- |
| `app-arm64-v8a-release.apk` | 绝大多数手机（推荐） |
| `app-armeabi-v7a-release.apk` | 较老的 32 位设备 |
| `app-x86_64-release.apk` | 模拟器 / x86 平板 |

安装时需允许「安装未知来源应用」。若系统提示风险，是因为该 APK 由本地构建、未走应用商店签名，属正常现象。

### Windows

下载 `recipe-book-windows-x64.zip`，解压后运行 `recipe_book.exe`。
整个文件夹要放在一起（exe 依赖同目录的 dll 与 `data` 目录）。

## 从源码构建

需要 Flutter 3.47+（Dart 3.13+）。Windows 端还需 Visual Studio 2022 的「使用 C++ 的桌面开发」工作负载。

当前版本基线：`1.9.151+2220`，`flutter analyze` 0 issue，`flutter test` 全绿（共 1016 条）。

```bash
flutter pub get

# 开发运行
flutter run -d windows
flutter run -d <android-device-id>

# 打包
flutter build windows --release      # build/windows/x64/runner/Release/
flutter build apk --release          # build/app/outputs/flutter-apk/
flutter build apk --release --split-per-abi   # 按 ABI 拆分，体积减半

# 测试
flutter test
```

Android 侧注意：本项目没有需要 NDK 编译的原生代码（SQLite 使用预编译库），
因此 `android/app/build.gradle.kts` 中没有强制 `ndkVersion`，可省去 2 GB 的 NDK 下载。

## 代码结构

```
lib/
  main.dart                        启动：数据目录自检、打开数据库、灌示例数据
  app.dart                         自适应外壳（手机底部导航 / 宽屏左侧栏）
  core/                            主题/设计 token、链接解析与抓取、OCR、图片、备份、拼音、单位等
  data/                            SQLite 层、示例数据、整库备份、图片存储、局域网载荷
  features/
    recipes/                       列表、详情、编辑、链接导入、步骤裁图
    cook/                          烹饪模式、评分、步骤适配
    shopping/                      采购清单、选菜、随机推荐
    stats/                         统计
    settings/                      外观、数据与备份、识别规则、附近设备等设置
  widgets/                         通用控件（卡片、弹层、滑动打勾、图片查看器等）
  platform/                        原生桥接
test/                              173 个测试文件（单元 / Widget / UI / 导入解析）
docs/                              项目文档，索引见 docs/README.md
```

## 项目文档

- 文档总索引：[docs/README.md](docs/README.md)
- 更新历史：[CHANGELOG.md](CHANGELOG.md)
- 版本验收清单：[NEXT.md](NEXT.md)
- UI 规范：[docs/ui-framework.md](docs/ui-framework.md)
- 待办池：[docs/backlog.md](docs/backlog.md)

## 数据与隐私

- 数据库是单个 SQLite 文件，图片存在同目录的 `images/`，路径在「设置 → 关于」里可见；备份包是一个 zip，解压后是 `recipe_book.sqlite` + `images/`
- 应用**不要求账号、不做云同步、不做统计上报**；菜谱数据默认只保存在本机
- **菜谱链接导入会联网**：仅当用户主动粘贴链接或通过系统分享导入时，应用才请求对应站点页面及图片资源（下厨房、懒饭、豆果美食、美食杰、日日煮、小红书）；部分站点/局域网分享使用 HTTP，因此 Android 清单允许明文请求（`usesCleartextTraffic="true"`）
- **附近设备分享**只在同网段局域网内通过 UDP 广播发现设备、本机 HTTP 接收菜谱，不出本机所在局域网；「接收附近设备发来的菜谱」默认关（1.9.59 起），不打开就不绑端口
- **截图识别**在 Android 本机离线运行，模型随 APK 打包，不上传图片和文字
- 设置里的「获取更新」只是把发布页网址交给系统浏览器打开，应用自身不后台轮询
- 启动过程会写 `startup.log` 到程序目录，仅用于排查启动问题，可随时删除

## 已知限制

- 小红书视频笔记不做画面识别，只导入标题、正文和封面；用料和步骤在编辑页手动补充
- 菜谱链接导入依赖第三方站点的页面结构，站点改版、风控或登录限制可能导致解析失败，可改用截图识别或手动录入
- 步骤图支持 GIF / 动态 WebP：按内容识别后原样保存字节（不缩放、不重编码，详情页与做菜页直接播放），动图不提供「调整这张图」裁剪；封面图仍保存为静态 JPEG
- 步骤排序使用上/下移按钮（拖动排序需要整页重构为 `ReorderableListView`）
- 导入备份后需重启应用才会读到新数据库（导入会关闭当前连接句柄）
- 首次进入时若无可用 GPU，Windows 版会因 Impeller 不支持软件渲染而启动失败

## 发布与签名

Release 里的 APK 使用项目自有的 keystore 签名（证书 `CN=YG, O=ztff`）。签名材料不入库：
`android/key.properties` 与 `*.jks` 均已写入 `.gitignore`。

CI（`.github/workflows/build.yml`）在推送 `v*` 标签时自动：

1. `flutter analyze` + `flutter test`
2. 构建 3 个 ABI 的 APK（用仓库 Secrets 里的 keystore 签名）
3. 构建 Windows 版并压缩成 zip
4. 用 `softprops/action-gh-release` 建 Release 并上传全部产物

需要的仓库 Secrets：

| 名称 | 内容 |
| --- | --- |
| `KEYSTORE_BASE64` | `base64 -w0 android/app/release-keystore.jks` 的输出 |
| `KEYSTORE_PASSWORD` | keystore 密码 |
| `KEY_PASSWORD` | key 密码 |
| `KEY_ALIAS` | key 别名（本项目为 `recipe`） |

Fork 后没配这些 Secrets 时，构建自动回退到 debug 签名（对应步骤会跳过），你自己的 fork 也能正常出包，
只是不能覆盖安装官方包。

**版本号规则**：`pubspec.yaml` 里的 `version: 1.9.150+2219`，`+`
前是 versionName、后面是 Android versionCode；升级必须让 versionCode 递增，否则手机上无法覆盖安装。

## 贡献

欢迎 Issue 与 PR。提交前请确保：

```bash
flutter analyze    # 0 issues
flutter test       # 全部通过
```

## 许可证

[MIT](LICENSE) © 2026 YG