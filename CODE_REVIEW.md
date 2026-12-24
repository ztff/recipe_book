# 代码审查记录（recipe_book）

> 当前基线：**1.9.151+2220**（2026-12-24）—— `flutter analyze` 0 issues；`flutter test` **1016 项全过**（1.9.150 发布时 970 条；随后 N1–N6、备份恢复点、收藏/想做、步骤动图、多久没做筛选/排序、菜谱纯文本分享与图片占用统计清理共新增 46 条）；`lib/` 127 个 Dart 文件 32,988 行；`test/` 175 个测试文件。
> 第一轮（1.7.28，R1–R31）与第二轮（1.7.47–1.7.52，R32–R62）保留为历史记录；最新复核见下方「第三轮审查」。

---

# 第三轮审查（当前 · 2026-12-24，1.9.150）

范围：复核前两轮未闭项，并抽查 1.9.128～1.9.150 新增的链接导入、内置 WebView、小红书图文 OCR、系统分享、局域网接收、备份与图片链路。不是对 31,762 行源码的逐行重审。

## 总览

| 等级 | 含义 | 本轮新增/复开 |
|---|---|---|
| P1 | 稳定性 / 数据完整性，用户可能丢数据或遇到并发问题 | 1 |
| P2 | 资源、安全边界或结构风险，正常主流程不一定立刻出事 | 3 |
| P3 | 小项 / 体验 / 口径不一致 | 2 |
| 合计 | | **6 条（N1–N6）** |

本轮未发现新的直接丢库或启动即崩的 P0 问题；旧局域网 P0/P1 修复仍在，但接收端并发闸门发现一处复查窗口。

---

## 一、旧问题复核

| 项 | 当前状态 | 依据 / 说明 |
|---|---|---|
| R1–R31 | 保持已修 | 第一轮修复未回退；回归用例仍在 `test/backup_import_test.dart` 等 |
| R35 局域网并发上限 | **已修（第三次复核时曾复开，见 N1 修复记录）** | 现在 `_busy` 在 `await _readBody(req)` 之前占位，读取与后续处理全程包在 `try/finally` 中 |
| R42 `use_build_context_synchronously` | 仍关闭 | `analysis_options.yaml:13` |
| R43 空 `catch (_) {}` | 仍普遍 | 静态扫描 `lib/` 内约 83 处 |
| R46 局域网发现失败原因 | 仍合并为「没找到」 | `lan_share.dart` `discoverDevices` 捕获所有异常后返回空列表 |
| R47 分享大图未预压 | 仍为观察项 | 单张 >8MB 直接不发送；未压缩、未加进度，连接超时 6 秒 |
| R52 注释与实现不符 | 已修 | `AndroidManifest.xml` / `pubspec.yaml` / `about_settings_page.dart` / `update_checker.dart` 已同步为「本地优先、链接导入按需联网、获取更新交给浏览器」 |
| R56 无障碍语义 | 有改善但未完成 | `Semantics(` 12 处、`semanticLabel` 43 处（1.7.47 时为 0 / 12） |
| R57 `debugPrint` 进 release | 仍为观察项 | 静态扫描 21 处（1.7.47 时为 16 处），见 `image_migrate`、`backup` 等 |
| R58 接收来源标识 | 已修 | `IncomingRecipe.from` + `sendRecipeTo` 带 `x-device-name`，确认弹窗可显示来源 |
| R59 图片唯一名竞态 | 已收口（受 N1 影响） | 接收端本意由单请求 `_busy` 串行化；N1 修复后该项才真正成立 |
| R60 先校验后落图 | 已修 | `lan_payload.dart` 先解析校验文字，再解码/写入图片 |
| R61 三套备份/导出入口口径 | 仍分散 | `core/backup.dart`（自动备份）、`data/backup.dart`（整库 zip）、`data/lan_payload.dart`（局域网）各自处理 |
| R62 Windows 端 | 状态更新 | Windows x64 zip 已随 1.9.150 发布；本地 OCR、到点系统通知、系统分享入口、内置 WebView 仍仅 Android |

---

## 二、P1：并发 / 稳定性

### N1 局域网接收的 `_busy` 闸门存在 await 竞态（已修 · 2026-12-24）
- 位置：`lib/core/lan_share.dart` 的 `LanReceiver._handle`
- 现象（修前）：先检查 `if (_busy) return 429`，随后 `await _readBody(req)` 读请求体；`_busy = true` 写在 `await` **之后**。两个并发 POST 可以同时通过检查，各自读完 body 后都进入确认/落库流程，确认弹窗可能叠加，且同时写 SQLite。
- 影响：原本用于防并发写库和叠弹窗的保护失效；配合慢速请求更易触发。
- 修复：通过 `_busy` 检查后立即置 `true`，再 `await _readBody(req)`；读取、确认、落库、回复和 413 分支全部包在 `try/finally` 中，结束时复位 `_busy`。
- 回归：`test/lan_share_test.dart` 新增「第一条还在读请求体时，第二条并发请求直接 429」——第一条慢速请求只发一半 body，断言第二条得到 429、不进入确认/落库，补完第一条后正常 200 且只确认落库一次。
- 验证：`flutter analyze` 0 issues；`flutter test test/lan_share_test.dart` 11 条全过。

---

## 三、P2：新增功能的资源与安全边界

### N2 链接抓取 HTML 无响应体大小上限（已修 · 2026-12-24）
- 位置：`lib/core/link_fetch.dart` 的 `_fetchRecipePage`、`lib/core/link_guards.dart`
- 现象：`resp.transform(utf8.decoder).join().timeout(timeout)` 把整页读进内存，只有 20 秒总超时，没有字节上限；`downloadLinkImage` 已有 12MB 上限，页面抓取没有对应保护。
- 影响：异常大页面、慢速持续输出或错误页可能占用大量内存；影响链接导入稳定性。
- 修复：`link_guards.dart` 定义 `kMaxLinkHtmlBytes = 4MB`；`_fetchRecipePage` 先检查 `content-length`，再按块流式读取，超过上限立即中止并返回新增的 `LinkFetchError.tooLarge`，编辑页提示「$siteName页面内容太大，没法导入」。
- 回归：`test/link_fetch_security_test.dart` 覆盖正常小页面、`Content-Length` 超限、无 `Content-Length` 的流式超限三条。

### N3 链接图片下载仅限 scheme + 魔数，未限制目标主机（已修 · 2026-12-24）
- 位置：`lib/core/link_fetch.dart` 的 `downloadLinkImage`、`lib/core/link_guards.dart`
- 现象：只校验 `http/https`、大小 ≤12MB、响应 MIME 与图片魔数；图片 URL 来自第三方页面 HTML，可以是任意主机（包括 `127.0.0.1`、局域网 IP 或非站点 CDN）。
- 影响：若页面内容被篡改或站点被劫持，App 可能在用户导入链接时被引导请求内网地址；即使只有图片字节才会落盘，请求本身已发出。
- 修复：图片白名单集中到 `link_guards.dart`（`chuimg.com`、`xiachufang.com`、`lanfanapp.com`、`douguo.com`、`meishi.cc`、`meishij.net`、`daydaycook.com`、`cdn.sanity.io`、`xiaohongshu.com`、`xhscdn.com`），仅允许 http/https 标准端口且拒绝 userInfo；`downloadLinkImage` 发请求前校验主机，关闭自动重定向，手动最多跟 3 跳并对每跳重新校验，保留 12MB 上限、MIME 与图片魔数校验。
- 回归：`test/link_fetch_security_test.dart` 覆盖白名单放行、环回/私网/链路本地/外部域名/非常规端口拒绝、非白名单地址不发请求、重定向到内网被拦截、正常图片下载。

### N4 两个内置 WebView 使用 unrestricted JS 且无导航白名单（已修 · 2026-12-24）
- 位置：`lib/features/recipes/xiaohongshu_import_page.dart`、`lib/features/recipes/link_verify_page.dart`
- 现象：两者都设置 `JavaScriptMode.unrestricted`，`NavigationDelegate` 只处理 `onPageFinished` / `onWebResourceError`，没有 `onNavigationRequest` 域名限制；入口 URL 由分享链接解析得到，后续重定向/页面链接可跳到其它站点。
- 影响：页面加载的是外部内容，若短链/页面跳到无关站点，会在同一 WebView 中执行脚本；目前没有注入 JS channel，风险主要是外部页面行为与数据暴露面。
- 修复：两个 WebView 的 `NavigationDelegate` 增加 `onNavigationRequest`，只拦截主框架并放行白名单（小红书短链/笔记/登录验证：`xhslink.com`、`xhslink.cn`、`xiaohongshu.com`；菜谱人机验证：五家菜谱站点域名），越界跳转 `NavigationDecision.prevent` 并提示；`onPageFinished` 与小红书 `_grab` 再校验当前 URL，防服务端重定向绕过；未新增 JS bridge。
- 回归：`test/link_fetch_security_test.dart` 覆盖两套 URL 白名单的允许/拦截。
- 实机补测（2026-12-24，Android 16 / API 36 x86_64 模拟器 `recipe_light`，临时 HTTP 代理供假页面）：
  - 小红书：从系统分享打开 `http://xhslink.com/start` → 同域跳 `http://xhslink.com/allowed` 放行并触发 `pageFinished`；随后跳 `http://example.com/blocked` 被拦，diag 记录 `xhs.blockedNav url=http://example.com/blocked`，代理无 `example.com` 请求。实测发现原轮询定时器会把拦截提示覆写回「页面还在加载」，已在 `xiaohongshu_import_page.dart` 用 `_navBlocked` + `_cancelRetry()` 收口并复测：提示保持「已拦截外部页面跳转…」，不再继续轮询；点「读取」或同域新页面会解除拦截态。
  - 人机验证页：用临时探针入口打开 `LinkVerifyPage(http://m.meishi.cc/html5/zuofa/start.html)`（验证后已删除探针），同域跳 `.../allowed.html` 放行并触发 `pageFinished`，随后跳 `http://example.com/blocked` 被拦，diag 记录 `verify.blockedNav url=http://example.com/blocked`，代理无 `example.com` 请求，页面提示保持「已拦截外部页面跳转；返回取消或重试一次」。
  - 留档：`build/n4_xhs_screen3.png`、`build/n4_xhs_diag3.log`、`build/n4_verify_screen.png`、`build/n4_verify_diag.log`。

---

## 四、P3：口径与维护

### N5 关于页与更新注释仍宣称「完全离线 / 不联网」（已修 · 2026-12-24）
- 位置：`lib/features/settings/about_settings_page.dart`、`lib/core/update_checker.dart`、`lib/features/settings/settings_page.dart`
- 现象（修前）：关于页仍写「完全离线：不联网、无账号、无上传……应用自己不联网」；1.9.128 起链接导入会按用户主动提供的链接访问菜谱站点和图片 CDN，文档已改为「本地优先、链接导入按需联网」，应用内文案和注释尚未同步。
- 修复：关于页改为「本地优先：数据默认只保存在这台设备上，无账号、无云同步、无后台上传。只有你主动使用链接导入时，应用才会访问对应菜谱站点和图片 CDN；获取更新只是交给系统浏览器打开发布页，应用自身不发起更新请求。」；设置首页关于行副标题改为「版本、获取更新与数据说明」；`update_checker.dart` 注释限定为「应用自身不发起更新请求，只通过系统浏览器打开发布页」。
- 回归：`test/settings_nav_test.dart` 关于页用例断言出现「本地优先」「只有你主动使用链接导入」且不再出现「完全离线」；`test/ui_19115_test.dart` 同步更新设置首页关于行语义标签。

### N6 自动备份保留策略当前为「只增不删」（已修 · 2026-12-24）
- 位置：`lib/core/backup.dart`（`BackupService.keep`、`_prune`）
- 现象（修前）：每 7 天自动备份到 `Download/recipe_book_backup`，但 `keep = 0` 时 `_prune` 直接返回，不删旧备份；数据与备份页只显示文件数和总大小，没有清理入口。
- 修复：按用户选择采用「固定保留最近 N 份」——`BackupService.keep = 10`；`run()` 写入新备份后调用 `_prune()`，超过 10 份时把 `list()`（新的在前）中第 11 份及更旧的通过 `yg/backup.delete` 删掉。页面仍显示份数与总大小。
- 回归：新增 `test/backup_prune_test.dart` 2 条，通过 `yg/backup` 假通道验证「已有 10 份 + 新备份后删掉最旧 1 份」和「未超过 10 份不删」。

---

## 五、结论

- 当前 1.9.150 的静态与测试基线干净：`flutter analyze` 0 issue，1009 条测试全过；前两轮数据安全修复整体保持。
- **N1–N6 已修**：N1 `_busy` 提前占位 + 并发回归；N2 HTML 4MB 上限 + 流式测试；N3 图片主机/CDN 白名单 + 逐跳重定向校验；N4 两个 WebView 主框架导航白名单 + 当前 URL 复核 + 模拟器实测；N5 关于页/设置副标题/更新注释统一为本地优先与按需联网说明；N6 自动备份保留最近 10 份、超出自动删最旧 + 保留策略回归。
- 第三轮 P1–P3 项已全部收口；旧观察项继续保留：`use_build_context_synchronously` 仍关闭、空 `catch` 83 处、`debugPrint` 21 处、无障碍语义仍不完整、三套备份口径分散。

---

# 第一轮审查（历史 · 2026-11-28，1.7.28）

基线：`flutter analyze` 0 issues；`flutter test` 由 128 项增至 **158 项全过**（2026-11-28）。
说明：下面这些问题跑测试不会红，属于「用了才出事」的类型。带「已实测」的是写临时 widget/单元测试跑出来的结论（临时文件已删）。
状态：`待修 / 观察 / 已修`。**31 条全部已修。**

原生相关的三条（R20/R21/R22）只能在真机上验效果，代码已改、`flutter build apk --debug` 能过。

---

## 一、会丢数据

### R1 导入备份先删光旧图再拷新图（已修）
- 位置：`lib/data/backup.dart:66-109`
- 现象（改前）：先遍历 `appImageDir` 删掉全部文件，再逐个 copy 新图。中途失败（空间不足、权限、包内坏图）→ 库没动、图全没了，封面全空白，无回滚。
- 修法（已落地）：拷到同级 `images.importing/`，全部成功后再 `images → images.previous`、`images.importing → images`、删 `previous`；换目录失败自动把旧目录换回去。备份里没有图片时直接跳过（不再无意义地清空本地）。
- 回归测试 `test/backup_import_test.dart` 新增 3 条：拷贝失败旧图与库都不动、备份无图时不动本地、成功后无 `.importing`/`.previous` 残留。

### R2 导入后 reopen 失败无退路，且会顶掉原本的报错（已修）
- 位置：`lib/data/backup.dart:113-166`、`lib/data/db.dart` 的 `closeConnection()` / `reopen()`
- 现象（改前）：`.previous`（旧库）在 `reopen()` **之前**就删了；`reopen()` 写在 `finally` 里只 try 不 catch。`sqlite3.open` 或迁移抛错时 `_db` 停在已关闭连接上 → 之后每次查询都抛「Database has been closed」，只能杀进程；finally 抛的错还覆盖真正原因。
- 修法（已落地）：
  - `.previous` 改成**新库确认可用之后**才删；
  - `reopen()` 失败 → `_rollbackDatabase()`：先关半开连接（否则 Windows 上删不掉文件）→ 删坏库 → `.previous` 换回来 → 重开旧库 → 抛「已回滚到原来的库」；
  - 换库阶段失败时 `_tryReopen()` 重开旧连接，原始异常原样抛出；
  - `reopen()` 失败时会把半开的连接关掉，不留锁；`closeConnection()` 幂等，重复调用不再抛。
- 回归测试 `test/backup_import_test.dart` 新增：造一个「`COUNT(*)` 能过但迁移必炸」的库（`ingredient_rules` 上挂 abort 触发器），断言导入抛错后旧库数据还在、连接可继续写入、没有 `.previous` 残留。

### R25 存量图片迁移先删原图再改数据库引用（已修）
- 位置：`lib/core/image_migrate.dart`（步骤图 / 封面两处）
- 现象（改前）：`f.deleteSync()` 先执行，`db.renameImageReferences()` 后执行。改引用失败时库里指向一个已经不存在的文件，封面直接空白，且没有任何提示。
- 修法（已落地）：顺序反过来——先改库里的引用，再删原图。最坏只留下一个孤儿图，下次孤儿清理会带走。另外每张图单独 try/catch，一张坏图不再把整轮迁移带停。

### R26 迁移末段孤儿清理缺「引用集为空」保护（已修）
- 位置：`lib/core/image_migrate.dart` 末段
- 现象（改前）：`used.contains(base)` 判断不成立就直接删，`referencedImages()` 因故返回空集时会把用户照片全删光。`runOrphanCleanup` 有双重保护，两处口径不一致。
- 修法（已落地）：和 `runOrphanCleanup` 拉齐——`used` 为空时只清临时文件（`.` 开头或含 `.tmp.`）。

---

## 二、数据/界面明显不对

### R10 统计页永远停在启动那一刻的数字（已修｜已实测）
- 位置：`lib/features/stats/stats_page.dart`、`lib/data/db.dart`（新增 `watchStats()` / `_watchValue`）
- 实测：改前初始渲染 `[1, 菜谱, 0 次, 做过, …]`；`markCooked(id, 5, null)` 后再 pump，文本一字未变。
- 原因：IndexedStack 保活 + children 是 const 同一实例 → 父级 setState 时 `updateChild` 直接复用元素、不重建；统计页也不订阅 `watch*`。
- 修法（已落地）：`StatsPage` 改 StatefulWidget，stream 存在 State 里（避免每次 build 新建订阅），`StreamBuilder` 订阅 `watchStats()`。回归测试 `test/stats_page_refresh_test.dart` 用 IndexedStack 复刻首页结构，断言做完菜后「1 次 / 5.0」立刻出现。

### R11 「跳过评分」把 0 分算进平均分（已修｜已实测）
- 位置：`lib/features/cook/cook_mode_page.dart`（`_RateDialog`）、`lib/data/db.dart`（`markCooked` / `queryStats`）
- 实测：改前 `markCooked(id, 0, null)` 后 `averageRating == 0.0`。
- 修法（已落地）：跳过时 rating 传 null；`markCooked` 用 `last_rating = COALESCE(?, last_rating)` 保留上次评分；`queryStats` 平均分只统计 `last_rating > 0`（兼容历史脏数据）；列表卡片与统计页最近记录对 0 分不再显示星星。回归测试 `test/cook_rating_test.dart` 4 个用例。

### R13 菜系/口味不在预设列表里 → 编辑页断言失败（已修｜已实测）
- 位置：`lib/features/recipes/recipe_edit_page.dart`
- 实测异常：`There should be exactly one item with [DropdownButton]'s value: 粤式`
- 修法（已落地）：选项改成「预设 + 当前值」（`_cuisineOptions` / `_tasteOptions`），既不断言失败也能显示原值。回归测试 `test/edit_page_cuisine_test.dart`。

### R30 编辑页「几人份」只到 6，数据层允许 20（已修）
- 位置：`lib/features/recipes/recipe_edit_page.dart` 份量 chip
- 现象：导入的 8 人份菜谱打开后 1~6 一个都不选中，也没法改回去。
- 修法（已落地）：1~6 还是 chip，后面补一个「更多」下拉到 7~20；`_servings > 20` 时按 20 显示，不会触发 Dropdown 断言。
- 回归测试 `test/servings_and_empty_steps_test.dart`：8 人份打开后能看到「8 人」。

---

## 三、功能行为与预期不符

### R14 手动给步骤选配图，会被裁成 800×800 方图（已修）
- 位置：`lib/core/pick_image.dart`（新增 `forStep` 模式）、`recipe_edit_page.dart` 的 `_pickStepImage`
- 现象（改前）：`pickAndStoreImage()` 无参调用 → 走封面逻辑 → `makeThumbnail(800)` 中心裁方块，竖图上下内容全丢；详情页 `BoxFit.cover` 再裁一次。
- 修法（已落地）：新增 `forStep: true`：等比缩到 `kStepMaxSide`(1600) 存 JPEG，文件名叫 `step_<ts>.jpg`——**前缀必须带 `step_`**，图片迁移靠它区分步骤图和封面，否则会把步骤图当封面再裁一次方块。原生缩图失败时退回原样复制（也带前缀）。
- 回归测试 `test/step_image_store_test.dart`：步骤图必须带 `step_` 前缀、字节原样不裁切；封面路径保持原命名。真实缩图走 Android 原生通道，需真机确认效果。

### R15 检查页里把封面设成「不要这张」，返回编辑页又被塞回原图（已修）
- 位置：`step_crop_review_page.dart:213`（「不要这张」→ `onCoverChanged?.call(null)`）、`recipe_edit_page.dart`（`_coverDecided` + `resolveCoverAfterOcr`）
- 现象（改前）：用户明确「不要封面」和「还没设封面」都是 `_imagePath == null`，收尾时 `if (stored != null && _imagePath == null) _imagePath = stored;` 把原图塞回去，用户的选择失效。
- 修法（已落地）：加 `_coverDecided` 标记，`onCoverChanged` 一旦被调用（含传 null）就置 true，每轮 OCR 开始前重置；封面决策抽成纯函数 `resolveCoverAfterOcr(stored, decided, current)`：表过态完全听用户的，没表过态才用整图兜底。
- 回归测试 `test/cover_after_ocr_test.dart` 5 个用例：明确不要 → null、选了别的 → 用选的、没表态 → 整图兜底、已有封面保持、整图没存下也不清空。

### R12 改「默认排序」后列表页不生效（已修）
- 位置：`lib/features/recipes/recipe_list_page.dart`（`_sort`、`_lastDefaultSort`、`_onSettingsChanged`）、`app.dart` 的 IndexedStack 保活
- 现象（改前）：设置里改默认排序，回列表页仍是旧排序，要重启——`_sort` 只在 State 构造时读一次 `appSettings.value.defaultSort`。
- 修法（已落地）：State 里 `appSettings.addListener(_onSettingsChanged)`，`dispose` 里 remove。回调用 `_lastDefaultSort` 比对，只有默认排序真变了才 `setState(() => _sort = next)`，这样改字号之类不会把用户手动选的排序重置掉。
- 顺手踩到并修掉的坑：`_lastDefaultSort` 一开始写成 `late String _lastDefaultSort = ...`，`late` 是惰性求值，第一次读它正好在回调里、那时设置已是新值，比较永远相等，监听白加。改成普通字段初始化后正常。
- 回归测试 `test/list_default_sort_test.dart`：两条菜（`a汤` 未做、`z汤` 做过 1 次），默认排序「按名称」时首条是 `a汤`，把设置改成「做得多」后首条变 `z汤`（复刻 IndexedStack 不重建的场景）。

### R4 导入包缺图时静默通过（已修）
- 位置：`lib/data/backup.dart`（probe 阶段收集引用、新增 `ImportResult`）、`settings_page.dart`（`_import` 提示）
- 现象（改前）：probe 只校验 `COUNT(*) FROM recipes`。zip 里没有 `images/`、或引用名对不上（手工拼的包、早期备份）→ 导入「成功」，封面全空、无任何提示。
- 修法（已落地）：probe 打开 staging 库时顺手收集 `recipes.image_path` 与 `steps.image_path`（老库没这一列就跳过）；导入成功后逐个比对 `appImageDir`，缺的收进 `ImportResult.missingImages`；`_import` 按缺失数提示「有 N 张配图在备份里缺失，对应封面会是空白」。缺图不影响导入（文字数据优先）。
- 回归测试 `test/backup_import_test.dart` 新增 2 条：缺图时报出具体文件名、图齐时为空。

### R19 界面上的「识别可能不准」标记在多数情况下失效（已修）
- 位置：`lib/core/screenshot_parser.dart`（`_joinContinuation`、`_mergeRowFragments`、`_finalizeIngredient`）
- 原因：合并/续行时重建 `OcrLine` 不带 `score`/`alt`，新对象 `score == null` → `_isLowScore` 一律 false；即使分数保留，`_finalizeIngredient` 重建 `ScreenIngredient` 时又把 `low` 丢掉，白算。
- 修法（已落地）：新增 `_mergedConfidence()`，合并时取行内最低分、`alt` 拼起来带过去；`_finalizeIngredient` 补 `low: i.low`。
- 回归测试 `test/screenshot_parser_test.dart` 新增 2 条：名称框 0.52 + 数量框 0.99 合成一行后必须标低置信；两个高分框不能误标。

### R28 图片命名用毫秒时间戳，同一毫秒会覆盖（已修）
- 位置：`lib/core/pick_image.dart`
- 修法（已落地）：落盘前 `uniqueImageName()` 探一下，重名加 `_1`、`_2`。步骤图加后缀后仍保留 `step_` 前缀，不影响迁移。
- 回归测试 `test/step_image_store_test.dart`：同名文件已存在时必须避让、连存两张内容都在。

### R9 步骤拖动排序（无需改）
- 复核结论：`_reorderSteps` 的 `newIndex` 用法正确（`onReorderItem` 给的就是移除后的下标）、`ObjectKey` + `KeyedSubtree` 正确、控制器随对象走不串文本。
- 顺手加了 `oldIndex == newIndex` 提前 return，省一次无意义重建。

### R29 空步骤菜谱直接进烹饪页会 RangeError（已修）
- 位置：`lib/features/cook/cook_mode_page.dart` 的 `build`
- 修法（已落地）：`_steps.isEmpty` 时直接给「这道菜还没有步骤 + 返回」，不再摸 `_steps[0]`。
- 回归测试 `test/servings_and_empty_steps_test.dart`。

---

## 四、导入/备份链路的其他隐患

### R3 关连接→重开之间的空窗 + stream 在 build 里新建（已修）
- 位置：`lib/data/db.dart`（`_watch` / `_watchValue`）、`recipe_list_page.dart`、`shopping_page.dart`、`stats_page.dart`、`settings_page.dart`（`_import`）
- 现象（改前）：空窗期内任何一次 rebuild 都会让 `StreamBuilder(stream: appDb.watchRecipes())` 换新流重新订阅，新订阅首次查询撞上已关闭连接 → `async*` 带错误结束 → 订阅死掉，列表页 `!snap.hasData` 一直转圈；即使不在空窗期，搜索每敲一个字也会重建流、重跑全表查询。
- 修法（已落地）：
  - `_watch` / `_watchValue` 改成 controller + 手动订阅：查询抛错就跳过这一轮，等下一次 `_ping` 重试，流永不带错误结束；顺带解决 `async*` 挂在 `await for` 上时 `cancel()` 收不了尾的问题（会在页面销毁时一直挂着）。
  - 四个页面的 stream 全部提到 State 字段（`late final`），build 里不再新建。
  - 导入时弹不可关闭的遮罩（`barrierDismissible: false` + `PopScope(canPop: false)`），把空窗期挡在 UI 之外，`finally` 里关。
- 回归测试 `test/watch_stream_test.dart`：关闭连接后订阅，断言不报错、不结束；`reopen()` 后拿到数据；再写一笔还能收到；`cancel()` 2 秒内收尾。

### R27 设置页 build 里有一次没保护的查库（已修）
- 位置：`lib/features/settings/settings_page.dart`
- 修法（已落地）：`allRecipes()` 和 `referencedImages()` 包进同一个 try，失败时两个数字都显示 0，不再因为空窗期重建直接红屏。

### R5 两条备份口径不一致（已修）
- 位置：`lib/data/backup.dart` 的 `exportBackup`
- 现象（改前）：手动导出直接拷活动库文件，自动备份走 `snapshotTo`（`VACUUM INTO`）。现在非 WAL 恰好安全，一旦开 WAL 或有并发写就出坏包。
- 修法（已落地）：统一走 `db.snapshotTo()` 生成中间快照再打进 zip，`finally` 里删掉中间文件，不留 `.snapshot.sqlite`。
- 回归测试 `test/db_reopen_rules_test.dart`：导出成功且不留临时文件（其余备份用例也全部走这条新路径）。

### R6 注释与实现不符（已修）
- 位置：`lib/data/db.dart` 的 `snapshotTo`
- 处理：注释改成与现状一致——目前是默认 rollback journal，裸拷其实也安全，但为了以后开 WAL / 并发写不留隐患，统一用 `VACUUM INTO`。

### R7 reopen 会静默改写导入的库（已修）
- 位置：`lib/data/db.dart`（`reopen({afterImport})`、`_migrate({seedRules})`）、`lib/data/backup.dart` 导入后重开
- 现象（改前）：导入后 `reopen()` → `_migrate()` → `syncBuiltinIngredientRules()`，会往备份库补几十条内置规则、改写 `ingredient_rule_version`，打破「导入=完全还原」。
- 修法（已落地）：导入后的重开传 `afterImport: true`，只在**规则表一条都没有**（很老的备份）时才补内置，否则原样保留。
- 回归测试 `test/db_reopen_rules_test.dart` 3 条：精简过的库导入后仍是 1 条规则、全空的库会补、普通重开照旧补且不覆盖用户规则。

### R8 启动后台任务可能与导入撞车（已修）
- 位置：`lib/main.dart`（`_backgroundJobs` / `_autoBackup`）、`lib/data/backup.dart`（`importingBackup` 标志）
- 修法（已落地）：导入期间置 `importingBackup = true`；启动期的图片迁移、孤儿清理、自动备份在每步前检查，撞上就跳过这一轮。

---

## 五、原生层（Android）

### R20 OCR 和备份、缩图抢同一条单线程队列（已修）
- 位置：`android/.../MainActivity.kt`
- 修法（已落地）：拆成两条——`ocrWorker`（单线程，独占 ONNX 推理）+ `ioWorker`（2 线程，备份保存/列出/删除、图片重编码）。长截图识别时点备份不会再「点了没反应」。

### R21 退出界面时 `engine.close()` 可能与正在跑的识别并发（已修）
- 位置：`MainActivity.onDestroy`
- 修法（已落地）：不再直接 close，而是把 `close()` 排进 `ocrWorker` 队列尾部——前面的识别跑完才释放 ONNX session；随后 `shutdown()`（允许队列任务跑完）。同时所有 `result.success/error` 回调包 `runCatching`，界面已销毁时不再抛到主线程。

### R22 检测阶段丢弃的框坐标没加分片偏移（已修）
- 位置：`OcrEngine.kt`
- 修法（已落地）：新增 `tileTopOffset`，每片 detect 前设成该片顶部；`note()` 记录时 `top/bottom` 直接加上偏移，末段不再「补一次全局偏移」（原来那步对多片图根本不成立）。只影响诊断数据，不影响识别结果。

### R23 `recognize` 中途异常不回收到 `full` bitmap（已修）
- 位置：`OcrEngine.kt` 的 `recognize`
- 修法（已落地）：整段包进 try/finally 回收 `full`；每片的 `tile` / `detBitmap` 也各自 finally 回收，异常时不再把几十 MB 位图丢给 GC。

### R24 `detect` 里 `resized` 可能是 `src` 本身（已修）
- 位置：`OcrEngine.kt` 的 `detect`
- 修法（已落地）：`if (resized !== src) resized.recycle()`，尺寸相同（createScaledBitmap 返回原对象）时不再提前回收调用方的位图。

---

## 六、controller 生命周期

### R16 `recipe_edit_page._askChoice` 关闭后立刻 dispose（已修）
- 位置：`lib/features/recipes/recipe_edit_page.dart`
- 现象：`await showModalBottomSheet` 返回后立刻 `ctrl.dispose()`，退场动画期间 TextField 仍可能重建 → "used after dispose"。
- 修法（已落地）：改用 `TextFormField` + `onChanged` 收值，控制器由框架管理，不再手工 dispose。

### R17 `_pickCustomTimer` 三个 controller 从不 dispose（已修）
- 同上改法：三个 `TextFormField(initialValue:…)` + `onChanged`，既不漏也不提前释放。

### R18 `ingredient_rules_page._edit` 同样在关闭后立即 dispose（已修）
- 同上改法：`TextFormField(initialValue: name)` + `onChanged`。

---

## 七、小项

- **R31** OCR 留档的 `appVersion` 恒为 null（已修）：改成用 `PackageInfo.fromPlatform()` 取 `version+build`，取不到（测试/桌面）就留空，不影响写文件。
- **R8 附带**：`settings_page._backupNow` 里的 `referencedImages()` 保持有 try（`BackupService.run` 内部兜底）。

---

## 八、测试

- 现有 **158 项**全过（2026-11-28）。新增/扩充：
  - `test/screenshot_parser_test.dart` +2（低置信标记保留）
  - `test/servings_and_empty_steps_test.dart` +2（8 人份、空步骤烹饪页）
  - `test/db_reopen_rules_test.dart` +4（导入不补规则、空库补规则、普通重开、导出不留临时文件）
  - `test/step_image_store_test.dart` +1（同名避让）
  - 另有 R12 的 `test/list_default_sort_test.dart`
- 仍需真机验证（host 测试覆盖不到原生效果）：OCR 并发与销毁（R20/R21）、长截图识别耗时、步骤图 1600 等比缩、导入遮罩与缺图提示。

---

# 第二轮审查（2026-11-29，1.7.47 之后）

基线：`flutter analyze` 0 issue；`flutter test` 219 项全过；`lib/` 70 个文件 14885 行（不含 `third_party/`）。
方法：静态扫描 + 逐文件读关键路径（db / backup / lan_share / lan_payload / image_migrate / cook_timer / 编辑页）。第一轮 31 条已修的没有重复列。

## 总览

| 等级 | 含义 | 条数 |
|---|---|---|
| P0 | 安全或资源耗尽，正常使用就可能被外部触发 | 7 |
| P1 | 稳定性 / 数据完整性，出问题时用户会丢东西或看到崩溃 | 9 |
| P2 | 结构问题，不修也能跑，但每加一个功能都更贵 | 6 |
| P3 | 小项 / 体验 / 口径不一致 | 9 |
| 合计 | | **31 条（R32–R62）** |

---

## 一、P0：安全与资源

### R32 局域网收菜谱没有任何授权确认（已修｜1.7.48）
- 位置：`lib/core/lan_share.dart:231-250`、`lib/main.dart:88-92`
- 现象：`POST /recipe` 收到 JSON 直接调 `save()` 落库，成功后只弹一条「收到菜谱」。整条链路没有配对、没有确认、没有来源标识（只有发送端的机型名，而且那部分只在 UDP 发现包里）。
- 影响：同一 Wi-Fi 下任何一台设备（含被植入的 IoT、别人的手机）只要扫到 UDP 45455 拿到端口，就能无限往你库里塞菜谱，且**你只是收到一条提示**。配合 R33 还能把手机存储占满。
- 建议：加一层「首次接收需确认」（弹窗显示设备名 + 菜名 + 图片数，「接收 / 拒绝」），或者在设置里给「免确认」开关并默认关；落库前记一条来源 IP。

### R33 单请求 32MB 全量进内存，图片张数不设上限（已修｜1.7.48）
- 位置：`lan_share.dart:264-273`（`_readBody` 上限 32MB）、`lan_payload.dart:150-161`（每张 8MB，但**不限张数**）
- 现象：请求体先全部堆进 `List<int>`（32MB），再 `utf8.decode` 成字符串（再 32MB 量级），再 `jsonDecode` 成对象，再逐张 `base64Decode`（每张 8MB → 6MB 二进制 + 中间串）。峰值轻松过 100MB；图片 100 张就是 800MB 写盘。
- 影响：低端机 OOM 闪退，或者把存储写满。这是「一次请求就能打死 App」的路径。
- 建议：body 上限降到 8MB；图片张数（如 ≤ 20）和总量（如 ≤ 32MB）双限；`_readBody` 边读边判总长，别先 `addAll`。

### R34 图片解码与落盘在主 isolate（已修｜1.7.48）
- 位置：`lan_payload.dart:150-161`（`base64Decode` + `writeAsBytesSync`）
- 现象：接收/导入时在主线程解 base64 并同步写盘；单张最大 8MB。
- 影响：接收一条带图菜谱时界面卡住几百毫秒到数秒；叠加 R33 直接 ANR。
- 建议：`compute` / `Isolate.run` 里解码写盘，回到主线程只拿文件名。

### R35 HTTP 接收端没有并发上限（已修｜1.7.48）
- 位置：`lan_share.dart:180`（`http.listen(_handle)` 无排队）
- 现象：每个连接一个 `_handle`，可以同时跑多个 `save()`，同时写同一个 sqlite 连接。
- 影响：并发写库争用（sqlite 单写者），最坏部分请求 500；也给 R33 的放大攻击提供多路。
- 建议：加一个简单信号量/队列（同时处理 1–2 个），超出直接 429。

### R36 Manifest 的备份与明文流量策略过宽（部分已修｜1.7.49）
- 位置：`android/app/src/main/AndroidManifest.xml`
- 现象：没有 `android:allowBackup="false"`，也没有 `android:dataExtractionRules` / `fullBackupContent`；`android:usesCleartextTraffic="true"` 是**整个应用**级别的。
- 影响：(a) 云备份 / `adb backup` 可以把整个菜谱库和所有照片带走（含别人发来的菜谱），对「离线私密」这个定位是矛盾的；(b) 明文放开是全局的，将来接任何 http 域名都不会被系统拦。
- 建议：`allowBackup="false"` + 自定义 `networkSecurityConfig` 只对局域网段放开 cleartext。

### R37 导入备份不限解包体积（已修｜1.7.49）
- 位置：`lib/data/backup.dart:73`（`extractFileToDisk(zipFile.path, tmp.path)`）
- 现象：`archive` 4.7.1 自己会拒绝越界路径（`EntryWriter` 有 path 校验），但**没有传 `maxSize`**，也没有解包前的体积预检。
- 影响：一个几 MB 的压缩炸弹可以解出几 GB 写进系统临时目录，把存储占满；用户点的还是一个「导入备份」的正常按钮。
- 建议：传 `maxSize`（如 512MB）；解包前用 `File.lengthSync()` 做一次粗判。

### R38 设备名对同网段无鉴权暴露（已修｜1.7.48）
- 位置：`lan_share.dart:194`（UDP 应答带 `deviceName`）、`lan_share.dart:226-229`（`GET /hello` 返回 `{'app':'recipe_book','name':deviceName}`）
- 现象：任何同网设备发一个 `RECIPE_BOOK_V1` 包，就能拿到你的机型名和 HTTP 端口；`/hello` 还能再确认一次。
- 影响：弱信息泄露（机型 ≈ 设备画像），也让 R32 的发现成本几乎为零。
- 建议：设备名只在「用户主动点分享/接收」时回，`/hello` 去掉 `name` 或加一次性随机串。

---

## 二、P1：稳定性与数据完整性

### R39 数据库迁移没有事务、没有 schema 版本号（已修｜1.7.49）
- 位置：`lib/data/db.dart:565-654`（`_migrate`）、`657-663`（`_ensureColumn`）
- 现象：`CREATE TABLE IF NOT EXISTS` × 8 + `_ensureColumn` × 4 + `CREATE INDEX` 各自自动提交；版本判断靠「列在不在」（`PRAGMA table_info`），没有 `PRAGMA user_version`。
- 影响：迁移中途被杀 → 库停在「表有、索引没有」或「列加了一半」的中间态，下次启动靠幂等性碰运气；以后再加迁移（比如拆表、改类型）没有版本锚点，只能继续堆探列判断。
- 建议：`BEGIN IMMEDIATE` / `COMMIT` 包住整个 `_migrate`；加 `user_version`，每次改动 +1，按版本号顺序执行。

### R40 `reopen()` 先换连接再迁移，异常后对象处于半可用态（已修｜1.7.49）
- 位置：`db.dart:385-402`
- 现象：`_db = next` 之后才 `_migrate()`；`_migrate` 抛错时 `_db` 已经指向新连接（虽然会把 `next` 关掉，但 `_db` 仍指向那个已关的对象），随后 `rethrow`。
- 影响：调用方（导入流程）有回滚兜底，但如果将来别处直接调 `reopen()`，会拿到一个「看着正常、一查就抛 Database closed」的对象。
- 建议：迁移成功后再赋值 `_db`（先 `next` 局部迁移，成功后 `_db = next`）。

### R41 选图返回后直接 setState，没有 mounted（已修｜1.7.48）
- 位置：`lib/features/recipes/recipe_edit_page.dart:431-438`
- 现象：`await _pickSourceImage()` 之后直接 `setState(() => _ocrBusy = false)`；同一个函数往下一行就是 `if (mounted) setState(...)`，口径不一致。
- 影响：用户在选图界面停留期间这个页面被销毁（返回、被系统回收）→ 抛 `setState() called after dispose()`；debug 下红屏，release 下日志噪声 + 状态不一致。
- 建议：这一处补 `if (!mounted) return;`。全文件统一「await 之后要么 mounted 要么 return」。

### R42 `use_build_context_synchronously` 被关掉了（待修）
- 位置：`analysis_options.yaml:13`
- 现象：显式关掉这条 lint，等于放弃「await 之后再用 context」的全量静态检查。
- 影响：这类 bug 只在真机上偶发（Navigator/Theme 取到已销毁的 context），测试很难抓。现在可疑点 3 处，规模只会涨。
- 建议：打开这条 lint，把现有 3 处换成「先取 `NavigatorState`/`ThemeData` 再 await」的写法。

### R43 86 处 `catch (_) {}` 把失败完全吞掉（观察）
- 位置（Top）：`data/backup.dart` 15、`core/lan_share.dart` 13、`data/ocr_raw_store.dart` 8、`recipe_edit_page.dart` 6、`core/cook_notify.dart` 5、`core/image_migrate.dart` 5、`data/db.dart` 5
- 现象：其中一部分是有意为之（清理临时文件、探测设备名），但也有「保存/写文件失败也静默」的。
- 影响：用户看到界面正常，实际数据没写进去；出问题时 `backup.log` 里也没有痕迹，只能靠猜。
- 建议：给「会丢用户数据」的那几类换成 `catch (e, st)` + 写一行日志（项目已有 `_blog` 机制，直接复用），其余保留。

### R44 内置规则逐条 INSERT，无事务（已修｜1.7.49）
- 位置：`db.dart:415-425`
- 现象：60+ 条规则每条一个隐式事务。
- 影响：每次启动/导入多几十次 fsync；在慢存储上能感知到启动变慢。
- 建议：`BEGIN/COMMIT` 包一层，或 `INSERT ... VALUES (...),(...)` 批量。

### R45 `snapshotTo` 先删目标再写（已修｜1.7.49）
- 位置：`db.dart:345-349`
- 现象：目标文件存在就先 `deleteSync()`，再 `VACUUM INTO`。
- 影响：手动导出覆盖同名备份时，如果 VACUUM 失败（空间不足），用户原有的那份备份已经没了。自动备份用带时间戳的新文件名，不受影响。
- 建议：先写 `xxx.tmp` 再 `rename` 覆盖。

### R46 局域网探索把所有失败原因吞掉（待修）
- 位置：`lan_share.dart:79-84`、`91-109`
- 现象：没连 Wi-Fi、被系统限制广播、端口冲突，最终都表现为「附近没有设备」。
- 影响：用户无法自查（要不要检查 Wi-Fi？要不要关热点？），支持成本全落在你身上。
- 建议：`discoverDevices` 返回 `(devices, reason)`，界面上区分「未连 Wi-Fi / 找不到设备 / 广播被拦」。

### R47 分享大图没有压缩预检，容易超时（观察）
- 位置：`lan_payload.dart:47-57`、`lan_share.dart:113-135`
- 现象：单张 ≤8MB 原样 base64（体积 +33%），连接超时 6 秒，没有重试。
- 影响：一张 8MB 图在慢 Wi-Fi 下必然超时，用户看到的是一个笼统的异常。
- 建议：发送前统一压到 cover 那种尺寸（`makeThumbnail` 已具备），或提高超时并给「正在发送 n%」。

---

## 三、P2：结构

### R48 四个巨型文件（已修｜1.7.51 + 1.7.52）
- 起点：`recipe_edit_page.dart` 1608 行、`db.dart` 1359、`screenshot_parser.dart` 837、`recipe_detail_page.dart` 746。编辑页一个文件里同时有：表单、用料行、步骤卡、OCR 入口、裁图跳转、计时预设、撤销提示条。
- 现状：编辑页 1354、db 1081（+ `db_shopping` 290）、parser 602（+ rules 133 + lines 119）、详情页 515（+ sections 260）、编辑页的用料行/步骤卡 338。
- 1.7.51：
  - `db.dart` 拆出采购清单那套 SQL（约 280 行）→ `data/db_shopping.dart` 的 `extension ShoppingQueries on AppDb`。调用点零改动，`db.dart` 里 `export` 它。为让扩展能用，`AppDb` 加了 `raw` / `ping()` / `watchRows()` 三个公开入口，注释写明「页面别用 raw，绕过 ping 界面不刷新」。
  - `screenshot_parser.dart` 拆出 `screenshot_parser_rules.dart`（133 行：关键词常量、用量正则、中文数字表）、`screenshot_parser_lines.dart`（119 行：续行合并、同行碎片拼合）。这两个用 `part`：内容全是私有符号，分库就互相看不见。
- 1.7.52：
  - `recipe_edit_widgets.dart`（338 行）：`IngEdit` / `StepEdit` 两个模型 + `IngredientEditRow` / `StepEditCard` 两个 StatelessWidget + `timerPresets` / `timerLabel` / `isCustomTimer` / `lowConfidenceMark`。三个弹窗动作（选分组 / 选单位 / 自定义计时）变成参数回调，页面留一层薄包装负责 `_askChoice` 和 `setState`。
  - `recipe_detail_sections.dart`（260 行）：`detailSectionTitle` / `servingsStepper` / `ingredientGroups` / `stepTiles` / `cookLogTile` / `fmtDuration`。份量加减原来直接改 `_servingsOverride`，换成 `onMinus` / `onPlus` / `onReset` 三个回调。
- 验收：analyze 0 issue、228 测试全绿；模拟器覆盖安装后实拍详情页（胶囊 / 食材 / 份量）、份量 +1（数量联动缩放、出现重置按钮）、编辑页（用料行、步骤卡、自定义计时选中态）全部与 1.7.50 一致。


### R49 `app_settings.dart` 反向依赖 `main.dart`（已修｜1.7.50）
- 位置：`lib/core/app_settings.dart:3-4`、`118-135`
- 现象：`core` 层 import `main.dart` 只为拿全局 `appDb`，形成 `main → app → features → app_settings → main` 的环。
- 影响：测试只能通过全局变量注入数据库；以后想把 core 单独抽包（比如 Windows 版复用）会被这个环卡住。
- 1.7.50 修法：全局实例搬到 `lib/data/db_holder.dart`（`appDb` getter/setter + `hasAppDb`），`main.dart` 只做装配并 `export … show appDb` 兼容老测试；`lib` 内 17 个原本 `import '…/main.dart'` 取数据库的文件（core 1 个 + features 16 个）全部改指 `db_holder`。`test/ui_storage_guard_test.dart` 第 2 条守着「lib 里不许再 import main.dart」。
- 未做：`app_settings` 仍是读全局、不是构造注入。显式注入需要 `AppScope` 铺到 40+ 调用点，收益要到「core 抽包」时才兑现，先记着。

### R50 UI 层直接操作文件系统（已修｜1.7.50）
- 位置：`step_crop_review_page.dart:223/233`（`deleteSync`）、`pick_image.dart`、`lan_payload.dart`、`image_migrate.dart`
- 现象：文件增删散在页面和 core 里，没有 storage 层收口。
- 影响：和刚做完的 material 收口是同一类问题——想改存储策略（换目录、加密、清理口径）要改十几处。
- 建议：加 `lib/data/image_store.dart`，页面只调「存一张 / 删一张 / 按菜谱清」，文件路径不出这一层。
- 1.7.50 修法：新增 `data/image_store.dart`（`imageFile` / `imageExists` / `deleteImage` / `deleteImages` / `clearAllImages` / `promoteTempImage` / `deleteTempFile`）；页面里 11 处 `File(imageFullPath(x))` 改 `imageFile(x)`，编辑页与「重裁确认」页的删图、临时 PNG 顶替、整目录清空全部收进来；导出备份的「打包到临时文件」搬到 `data/backup.dart` 的 `exportBackupForSave()`，页面只拿名字 + 字节交给系统对话框。守卫测试第 1 条禁掉 features/widgets 里的 `deleteSync/renameSync/createSync/writeAsBytes/writeAsString/Directory()/getTemporaryDirectory()/.delete()/.rename(`。


### R51 输入校验三处各写一遍（观察）
- 位置：`shopping_page._submit`、`ingredient_rules_page._edit`、`recipe_edit_page._askChoice`
- 现象：名字必填、数量解析、单位兜底，三份相似逻辑。
- 建议：抽 `parseQty(String)` + `requireName(String)` 到 `core/validate.dart`，三处共用（也能顺手统一错误文案）。

### R52 注释与实现有出入（待修）
- `update_checker.dart:5`「应用本身不联网」——但 `LanReceiver` 默认开机常开 HTTP 服务；
- `lan_share.dart:264`「超过 32MB 直接拒绝」——但单张图 8MB、张数不限，实际能远超；
- `app_settings.dart` 的 `text_scale` 注释说「85%–135%」——读取时不 clamp（见 R54）。
- 影响：新人（或半年后的你）按注释理解会判断错安全边界。
- 建议：这三处按实际行为改写。

### R53 缺一个「数据层出口」的测试守卫（建议）
- 现状：material 收口有 `test/material_free_guard_test.dart` 守着，但「页面直接 `dart:io`」没有任何约束。
- 建议：加一条 guard 测试：`lib/features/**` 里出现 `File(` / `Directory(` 就红，逼着走 storage 层。

---

## 四、P3：小项

### R54 `textScale` 从库读取不 clamp（已修｜1.7.48）
- 位置：`app_settings.dart:107`
- `double.tryParse(g('text_scale') ?? '1') ?? 1.0`：库被改坏（或旧版本写过 0）会让整站字号变成 0 或 10，界面直接不可用。
- 建议：`.clamp(0.85, 1.35)`，和滑块范围一致。

### R55 设置持久化 10 次独立写（已修｜1.7.49）
- 位置：`app_settings.dart:120-131`
- 10 条 `setSetting` 各自提交；中途中断会出现「主题存了、字号没存」。
- 建议：包一个事务。

### R56 无障碍：几乎没有语义标注（观察）
- 全库 `Semantics(` 0 处，`semanticLabel` 12 处，tooltip 7 处。
- 自绘的卡片、胶囊、滑块、步骤卡对 TalkBack 基本是「一堆没名字的按钮」。
- 建议：优先给「图标按钮 + 自绘可点区域」补 `semanticLabel`，成本低收益高。

### R57 `debugPrint` 进 release 包（观察）
- 16 处，含 `image_migrate` 的文件名与迁移进度、`backup` 的错误串。
- release 下仍写 logcat，包含完整文件路径。
- 建议：包一个 `debugLog()`，`kReleaseMode` 时只保留「错误级」并脱掉路径。

### R58 局域网收到菜谱时无「来自谁」的标识（待修）
- 只弹「收到菜谱「xxx」」，用户无法判断是不是自己要的。
- 建议：`sendRecipeTo` 里带上发送端 `deviceName`，接收提示写成「收到「小明的手机」发来的「葱油拌面」」。（与 R32 的确认弹窗一起做最省事。）

### R59 `_uniqueName` 与并发写有竞态（观察）
- `lan_payload.dart:140-148`：先查全集再拼后缀，两个请求同时到达会算出同一个名字。
- 建议：唯一性交给库（`UNIQUE` 索引 + 冲突重试），或在 R35 的队列下串行化。

### R60 图片落盘在 `saveRecipe` 之前（观察）
- `lan_payload.dart:69`：先把封面写盘，再校验（名字为空 / 内容为空会抛错），失败的请求会留下孤儿图；虽然有 7 天孤儿清理兜底，但白写了盘。
- 建议：校验通过后再落图，或失败分支里删掉刚写的文件。

### R61 三份「备份/导出」入口口径分散（观察）
- 自动备份（`core/backup.dart` + 原生 channel 落盘）、手动导出（`data/backup.dart` 的 zip）、共享导出（`lan_payload`）三套都在打「库 + 图」，压缩参数和图片筛选口径各写一遍。
- 建议：抽一个 `buildBackupArchive(dest, {includeImages})`，三处复用。

### R62 桌面端仍是半成品（观察）
- `windows/` 目录在，`main.dart` 里有 `startup.log`、`Platform.resolvedExecutable` 这类桌面分支，但 `third_party` 与原生能力（OCR、通知、备份 channel）只做了 Android。
- 与「Windows 版对齐 1.7.x 暂缓」的结论一致，记录在此，避免以后误以为可以直接出包。

---

## 五、建议的修复顺序

1. **R32 + R38 + R33**：局域网接收的确认 + 体积/张数上限。这三条是唯一「外部设备能主动打到 App」的面，一起做只改 `lan_share.dart` / `lan_payload.dart` 两个文件。
2. **R39 + R40**：迁移事务化 + `user_version` + `reopen` 赋值顺序。数据安全的根，越晚改成本越高。
3. **R41 + R42**：`mounted` 与 lint 打开，一次性清掉异步 UI 的坑。
4. **R34 + R43**：图片落盘挪到 isolate；把「会丢用户数据」的 `catch (_)` 补日志。
5. **R36 + R37**：Manifest 备份/明文收窄，导入解包限体积。
6. 其余按 R48 → R49 → R50 的结构改造排期，可以和功能批次混着做。

## 六、结论

- 数据安全这条线（备份回滚、图片删除顺序、孤儿清理保护）经过第一轮 31 条修复后已经相当扎实，这轮没有再发现能直接丢库的问题。
- 真正的短板换到了**入口**：局域网接收是唯一一处「不经过用户、外部设备就能改数据」的路径，且没有确认、没有上限、没有并发控制。
- 其次是**结构性欠账**：迁移无版本号、core 反向依赖 main、UI 直接碰文件系统——都属于「现在不改，下一个大功能会加倍付账」的类型。
