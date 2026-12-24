# 版本进度与待办

> 当前已发布：**1.9.151+2220**（2026-12-24）。本文按版本倒序保留验收清单；
> 尚未排期的需求与判据记在 [docs/backlog.md](docs/backlog.md)，项目文档索引见 [docs/README.md](docs/README.md)。

## 1.9.151（已发布 · 收藏/想做 · 步骤动图 · 多久没做 · 纯文本分享 · 图片占用与清理 · 审查修复）

- [x] 第三轮审查修复 N1–N6：局域网接收并发闸门提前占位；链接 HTML 抓取 4MB 上限；链接图片下载主机/CDN 白名单与逐跳重定向校验；小红书导入/人机验证 WebView 导航白名单与当前 URL 复核；关于页与设置文案改为本地优先、按需联网；自动备份保留最近 10 份、超出删最旧

- [x] 备份目录恢复点直接选：`从备份导入` 支持列出 `Download/recipe_book_backup` 自动备份并确认恢复，保留「选择其他文件」入口；Android `prepareRestore` 通过 MediaStore 复制到应用缓存，原备份不动
- [x] 收藏 / 想做：schema v5 新增 `favorite` / `want_to_cook`；详情页切换、列表筛选、卡片元信息显示；老库/旧备份自动补列，编辑保存不丢标记
- [x] 步骤配图动图：GIF / 动态 WebP 按内容识别后原样保存字节，保 `step_` 前缀与正确扩展名；编辑页动图隐藏裁剪入口并提示，`recropStepImage` 加保护；详情页/做菜页/大图由 `Image.file` 播放，备份原样保留
- [x] `flutter analyze` 0 issue；全量 999 条测试通过（本轮新增 7 条）；Android x64 release APK 重新编译通过（34,191,042 字节）
- [x] Android 16 模拟器手动验收：GIF / 动态 WebP 经系统照片选择器保存为 `step_*.gif` / `.webp`；编辑页菜单无「调整这张图」并提示不可裁剪；详情页、做菜页、大图查看器均循环播放；备份 zip 内动图与原始字节一致，恢复并重启后仍播放
- [x] 列表按「多久没做」筛选 / 排序：筛选行新增「一个月没做」（从没做过或满 30 个自然日），排序菜单新增「最久没做」（没做过→最旧→较旧），复用 `lastCookedAt`，不动表结构
- [x] analyze 0 issue；全量 1003 条测试通过（本次新增 4 条，`test/long_unmade_filter_test.dart`，日志 `build/test_full_stale.log`）
- [x] 单条菜谱纯文本分享：新增纯文本格式化（按当前份量换算、分组用料、编号步骤、小贴士）；详情页「更多」新增「复制菜谱文本」与 Android「分享到其他应用」（`yg/share` `shareText` → 系统分享面板），Windows 隐藏系统分享
- [x] analyze 0 issue；全量 1009 条测试通过（本次新增 6 条，`test/recipe_text_share_test.dart`，日志 `build/test_full_share.log`）；Android x64 release APK 重新编译通过（34,198,202 字节）
- [x] Android 16 模拟器冒烟：「更多」菜单显示「复制菜谱文本 / 分享到其他应用 / 发给附近设备 / 删除这道菜」，点「分享到其他应用」打开系统分享面板，预览为格式化纯文本（`build/share_chooser.png`）
- [x] 图片占用统计与清理入口：`data/image_store.dart` 新增 `ImageStorageStats` / `scanImageStorage` 统计 `images/` 总大小与被引用/孤儿/临时文件；数据与备份页新增「图片占用与清理」入口与明细页，确认后调 `runOrphanCleanup(force: true)`；引用集为空时只清临时文件、正常图保留保护
- [x] analyze 0 issue；全量 1016 条测试通过（本次新增 7 条，`test/image_storage_page_test.dart`，日志 `build/test_full_imgstats.log`）

## 1.9.150（已发布 · 去掉小红书视频识别功能）

- [x] 删除 Android 原生抽帧 `VideoFrames.kt`、`MainActivity` 的 `yg/video` 通道与 Dart 侧 `core/video_frames.dart`
- [x] 删除 `LinkRecipeDraft.videoUrl`、`_xhsVideoUrl` 视频流解析、`downloadLinkVideoToFile` 视频下载，以及 `ocrXiaohongshuVideo` / `applyXiaohongshuVideoOcr` 和整套视频字幕解析规则
- [x] 编辑页移除小红书视频下载 / 抽帧 / 逐帧 OCR 分支和进度提示；视频笔记只导入标题、正文、封面，并提示手动补充用料和步骤
- [x] 保留图文笔记图集 OCR、正文用料步骤抽取、全部其它来源链接导入；清理 4 条视频 OCR 单测，更新视频笔记解析测试为不再解析视频流
- [x] analyze 0 issue；全量测试 970 条全绿；arm64 release APK（1.9.150+2219 / versionCode 2219，33,019,328 字节）

## 1.9.148（小红书真机实测修复：404 误判 / 正文用料步骤 / 跳过无效 OCR）

- [x] 小红书 `/404/...error_code=300031` 与「当前笔记暂时无法浏览 / 当前内容因权限或已被删除」直接判不可用，不再把 404 页推荐卡片标题当成笔记导入；读取页显示明确提示，真机旧链接实测不再误弹
- [x] `parseXiaohongshuHtml` 从笔记正文抽取带「材料 / 食材 / 用料」与「步骤 / 做法」小节的用料和步骤（支持 `1、材料：`、`四个鸡蛋`、`两个番茄`、`1. 牛腩切块焯水` 等写法）；正文已给全用料+步骤时跳过图集 OCR，真机 17 图番茄炒蛋笔记 4 秒导入 3 条用料、6 步
- [x] 修正小红书导入提示语：正文解析出用料/步骤时显示「正文里识别出 x 条用料、y 步」，不再误报「请手动补充」
- [x] 补 404 拒绝、正文材料步骤抽取、真实夹具期望更新 2 条单测；analyze 0 issue；全量测试 973 条全绿；打包 arm64 release APK（1.9.148+2217 / versionCode 2217，33,039,592 字节）
- [x] 真机（型号略）实测：刷新分享的图文笔记正常（3 料 6 步）；视频笔记「虾仁滑蛋」能下载抽帧并回填（16 帧全流程约 41 秒），但字幕是口语半句，只得到 0 条用料、3 步碎片（「清理干净了」「我们把焯好水的」「焖个1分钟」），视频 OCR 质量仍待改善（该视频识别能力已在 1.9.150 整体移除）
- [x] 视频 OCR 采样密度与口语字幕合并策略（已取消：1.9.150 移除小红书视频画面识别，视频笔记只保留标题/正文/封面）

## 1.9.145（小红书视频解析按帧改进 · 自动测试多链接）

- [x] 视频 OCR 不再把所有帧拼成长图：改为按帧顺序做固定标题/水印过滤、字幕步骤提取、配料行提取
- [x] `<腌料>` / `配料：` 等配料卡标题识别；支持「糖半勺」「水约150ml」「韩式辣酱两」「洗净的青提20颗」等用量写法
- [x] 图文双栏 1~6 步卡片按左右栏 + 步骤编号归并，修复跨栏行粘成一段；从步骤正文提取常见用量配料
- [x] 自动验证 13 条真实小红书链接页面解析 + 11 条 OCR 样例：烤全鸡识别 6 条腌料 + 11 步；虾仁滑蛋饭 8 步；泥猛汤 8 步；韩式年糕 5 条料汁 + 3 步；减脂餐图文卡片 33 步
- [x] 补视频逐帧解析、腌料卡、纯水印兜底、图文双栏卡片 4 条单测
- [x] analyze 0 issue；全量测试 971 条全绿；打包 arm64 release APK（1.9.145+221 / versionCode 221，33,036,032 字节）

## 1.9.144（小红书视频笔记抽帧 OCR 补用料和步骤）

- [x] `LinkRecipeDraft.videoUrl` 解析 `note.video.media.stream`，优先 h264，http 升 https
- [x] 新增 Android 原生 `VideoFrames.kt` 均匀抽帧（最多 16 帧）与 `yg/video` 通道；Dart `video_frames.dart` 封装
- [x] 新增 `downloadLinkVideoToFile`：小红书 Referer、类型/大小/MP4 头校验、120MB 上限、失败清理
- [x] 新增 `ocrXiaohongshuVideo`：下载 → 抽帧 → 逐帧 OCR → 重复文本去重 → 合并解析；失败退回草稿；OCR 后保留 `videoUrl`
- [x] 编辑页小红书视频分支接入进度提示与抽帧识别结果提示
- [x] analyze 0 issue；全量测试 967 条全绿；打包 arm64 release APK（1.9.144+220 / versionCode 220，33,016,368 字节）
- [ ] 真机验证一条真实的小红书视频菜谱（当前样片「烤全鸡」视频流约 165MB，超过 120MB 上限会退回手动补充）

## 1.9.143（小红书图文笔记加图片 OCR 补用料和步骤）

- [x] `LinkRecipeDraft` 带 `galleryImageUrls` / `isVideo`，解析 state 全量图集并区分视频笔记
- [x] 新增 `xiaohongshu_ocr.dart`：多图 OCR 纵向拼接后走 `parseScreenRecipe`，标题保留网页结果、标签正文用 OCR 说明兜底
- [x] 编辑页导入小红书图文笔记时自动识别前 12 张图，回填用料和步骤；视频笔记给出手动补充提示
- [x] 单测补小红书图文图集解析、视频标记、多图 OCR 解析 3 条
- [x] analyze 0 issue；全量测试 967 条全绿；打包 arm64 release APK（1.9.143+219 / versionCode 219，33,008,788 字节）
- [ ] 真机验证一条真实的小红书图文菜谱（多图卡片）

## 1.9.142（小红书真实页解析修复 · 真实菜谱链接验证）

- [x] `__INITIAL_STATE__` 整段解不动时，单独截取 `noteDetailMap` 解 JSON，真实页标题 / 正文 / 封面能读
- [x] `og:image` 跳过 `picasso-static.xiaohongshu.com/fe-platform/` 站点 logo，取真实封面
- [x] 自动验证 3 条真实小红书菜谱链接：
  - 烤全鸡你以为很难？超容易啊！！（链接已脱敏）
  - 河南美食“鸡汤豆皮”详细做法，软糯入味好吃（链接已脱敏）
  - 低成本夜宵·香煎豆腐+火鸡面（链接已脱敏）
- [x] analyze 0 issue；全量测试 963 条全绿；打包 arm64 release APK（1.9.142+218 / versionCode 218，33,005,472 字节）
- [ ] 真机 WebView 验证（需新鲜分享短链，旧 `xhslink.com` 短链已过期跳首页/登录）

## 1.9.141（小红书菜谱链接导入最小原型）

- [x] 小红书短链 `xhslink.com` / `xhslink.cn` 与笔记长链识别，保留 `xsec_token`
- [x] `XiaohongshuImportPage` WebView 读取标题 / 正文 / 封面，自动重试、登录/验证页提示、手动「读取」
- [x] `parseXiaohongshuHtml` 解析 `__INITIAL_STATE__` 与 meta 兜底；用料与步骤按原型范围留空
- [x] 弹窗、编辑页、系统分享统一支持六家来源
- [x] 夹具 `xiaohongshu_note.html`；解析/弹窗/分享测试补齐
- [x] analyze 0 issue；全量测试 962 条全绿；打包 arm64 release APK（1.9.141+217 / versionCode 2217）
- [ ] 真机验证至少 3 条真实小红书分享链接（短链 + 未登录长链）
## 1.9.140（支持日日煮 DayDayCook 菜谱链接导入）

- [x] 日日煮 `daydaycook.com/(zh-Hans|zh-Hant|en)/recipe/<slug>` 链接识别、抓取（`fetchDaydaycookRecipe`）与页面解析（`parseDaydaycookHtml`）
- [x] 双布局去重（只取第一份 DOM）、`/_next/image` 封面与步骤图还原、基本配料分组规则、英文单位映射
- [x] 弹窗、编辑页、系统分享、人机验证页统一支持五家来源
- [x] 夹具 `daydaycook_three_red_minces.html`、`daydaycook_banana_toast.html`；解析/弹窗/分享测试补齐
- [x] analyze 0 issue；全量测试 956 条全绿；打包 arm64 release APK（1.9.140+216 / versionCode 2216）
## 1.9.139（支持豆果美食、美食杰菜谱链接导入）

- [x] 豆果 `douguo.com/cookbook/<id>`、美食杰 `meishi.cc` / `meishij.net` 的 `zuofa/<slug>.html` 链接识别、抓取与页面解析
- [x] 解析豆果 `m.douguo.com`（封面/简介/用料/步骤 background 图/小贴士去推广）与美食杰 `m.meishi.cc`（封面/用料分组标题跳过/步骤/小贴士）
- [x] 弹窗、编辑页、系统分享、人机验证页统一支持四家来源
- [x] 夹具 `douguo_3361518.html`、`douguo_3361525.html`、`meishi_lanrenbanhongshaorou_5.html`、`meishi_congyoujuanbing_3.html`；解析/弹窗/分享测试补齐
- [x] analyze 0 issue；全量测试 951 条全绿
- [x] 打包 arm64 release APK（1.9.139+215 / versionCode 2215，32,986,800 字节）
## 1.9.138（支持懒饭链接 · 微信小程序短链提示）

- [x] 懒饭 `lanfanapp.com/recipe/<id>` 链接识别、抓取（`fetchLanfanRecipe`）与页面解析（`parseLanfanHtml`：封面/分组用料/步骤/步骤小贴士/诀窍点）
- [x] 导入弹窗、编辑页、系统分享统一走 `parseRecipeLink`；`#小程序://…` 提示「这是微信小程序短链，请改用截图识别或网页链接」
- [x] 夹具 `lanfan_4266.html`、`lanfan_15043.html`；解析/弹窗/分享测试补齐
- [x] analyze 0 issue；全量测试 941 条全绿；打包 arm64 release APK（1.9.138+214 / versionCode 2214，32,981,964 字节）
## 1.9.137（详情页打勾改为整行左滑）

- [x] 新增 `StepSwipeToggle`：整条步骤左滑过 40dp 打勾 / 已勾再左滑取消；点配图只放大
- [x] 全量测试基线修复：`ui_1966_test` 加 `reveal()`，928 条全绿
## 1.9.136（详情页点配图只放大，不误触打勾）

- [x] 打勾区只包「编号 + 步骤正文」，配图/计时行移出；配图手势加 opaque
- [x] 新增 `test/ui_19136_test.dart`（1 条）
- [x] analyze 0 issue；全量测试 926 过 + 2 条既有失败（ui_1966 旧断言）；`ui_19136_test` 1 条过
## 1.9.135（步骤原文原样保留 · 行尾【标签】贴右 · 编辑页与详情页正文等宽）

- [x] 回滚 1.9.134 空白压缩：步骤原文换行 / 空格 / 制表符原样读写
- [x] `splitStepTagLine` + `StepBodyText`：正文整宽折行，行尾【标签】贴最后一行右端（放不下另起一行靠右），详情页与做菜页共用
- [x] 编辑页步骤框与详情页步骤正文等宽（`AppTextField.horizontalPadding`）
- [x] 重写 `ui_19134_test`（4 条）
- [x] analyze 0 issue；全量测试 925 过 + 2 条既有失败（ui_1966 旧断言，与本版无关）；`ui_19134_test` 4 条全过
## 1.9.134（步骤空白统一收口 · 详情页做完结算）

- [x] 步骤连续空白压成单个空格（`tidyStepText`，`AppDb.detail` 读出 + `saveRecipe` 落库都过一遍）
- [x] 详情页全部步骤打勾 → 「N 步都做完了」+「做完了 · 记下这次」→ 评分框 → `markCooked`（次数 +1 / 评分备注 / 记录刷新 / 勾清空）
- [x] 评分框抽到 `features/cook/rate_dialog.dart`，做菜页与详情页共用
- [x] analyze 0 issue；全量测试 925 过，2 条既有失败（ui_1966 旧断言，与本版无关）；`ui_19134_test` 4 条全过
## 1.9.133（浏览页排版对齐 · 菜谱页常亮 · 做饭打勾）

- [x] 详情页与编辑页共用 `RecipeType` 字阶（菜名/说明/小贴士/食材/步骤/小节标题全部同值同色）
- [x] 常亮改计数持有：详情页 + 做菜页都在，`KeepAwake` 管理，诊断日志 `awake.*`
- [x] 详情页点步骤打勾 / 取消，小节头显示「点步骤可打勾」→ `n/m` 进度
- [x] analyze 0 issue；全量测试 921 过，2 条既有失败（ui_1966 旧断言，与本版无关）；`ui_19133_test` 8 条全过
- **待办**：真机看 diag.log 里 `awake.wakelock enable` 后停留详情页超过熄屏时间是否仍常亮
## 1.9.132（浏览页步骤直出 · 编辑页对齐浏览页 · B 批修五个反馈问题）

- [x] 浏览页步骤不折叠；编辑页字阶对齐浏览页（见 CHANGELOG）
- [x] 纯黑主题开关两态轨道分色（#6B5745 / #322B23）
- [x] 长按菜谱菜单加「删除这道菜」（二次确认 → 删库清图）
- [x] 设置页「外观与列表」→「外观」，删掉重复的排序段
- [x] 编辑页点封面/步骤图弹「调整这张图」重框
- [x] 做菜页常亮加诊断日志（cook.wakelock / cook.wakelockErr）
- [x] analyze 0 issue；全量测试 916 过，2 条既有失败（ui_1966 颜色断言，1.9.132 之前就红）
- **待办**：真机看 diag.log 里 wakelock 行；ui_1966 两条旧断言待择机处理
> 1.8.7 已出测试包（版面与材质：配色收敛 / 纸感卡片 / 字阶留白）。1.8.0 是正式版。下一个版本开工前逐条确认。

## 1.8.7（版面与材质）

- [x] 色板重写：`core/theme.dart` 新增 `appColorScheme()`，覆盖 surface 五档 + 主/次/三级角色色，Material 与 M3E 共用一张板
- [x] 卡片默认色改成「纸」（浅色比背景白、深色比背景亮一档）+ AppCard 兜底发丝边；旧的 `color: surfaceContainerLow` 调用点在 AppCard 里统一归一
- [x] 首页双行大标题栏（`appTopBar(large: true)`）+ 标题 30 / 字距 -0.8
- [x] 留白分级：屏边 20、卡内 14、卡间距 12、缩略图 88/圆角 14
- [x] 输入框白槽（`AppRadius.field = 16`，白底 + 发丝边）
- [x] 底栏与纸面同色 + 顶线；统计页等宽数字与拉字距的栏目标签；列表项改 `M3EListStyle.standard` 去掉分段容器
- [x] analyze 0 issue，tests 251 全绿
- **没做/待定**：
  - 其它三个 tab 的标题还是 22（只有首页是大标题），是否统一等你一句话
  - 详情页/编辑页还没按新的"纸感"重排（这次的改动在主题层，它们跟着换了色但版式没动）
  - 底栏毛玻璃仍卡在 `extendBody` + 各页补底部 padding（属改格局）
  - 帧时间实测（模拟器测不出）

## 1.8.6（大字号适配）

- [x] 记菜页用料行：字号 ≥120% 时拆两行（行1 分组签 + 名称 + 删除；行2 数量 96 + 单位 150），100% 仍是一行
- [x] 修前证据：135% 下数量框只剩 58dp、「数量」提示被裁成空白槽，名称被挤到 60dp
- [x] 新增 `test/ingredient_row_test.dart` 2 条（100% 一行 / 135% 两行且数量框 ≥90、名称 ≥140）
- [x] 无头模拟器 x64 release 实装，135% 下截图确认两行完整可读
- [x] analyze 0 issue，tests 251 全绿（249 + 2）
- **没做/待定**：
  - 底栏毛玻璃（要 `extendBody` + 各页补底部 padding，属改格局，等你点头）
  - 帧时间实测（模拟器上 `dumpsys gfxinfo` 只看得到 1 帧、SurfaceFlinger latency 返回空，要真机或 `integration_test`）
  - 拆两行算是对「不改格局」的一次小越界（只在表单一行内），要不要保留看你

## 1.8.5（转场 / 数值）

- [x] 新增 `widgets/tab_fade.dart`：换 tab 时新页 190ms 淡入 + 上移 6dp 归位；页面仍挂在 IndexedStack 里，状态不丢
- [x] 新增 `core/tab_visibility.dart`：外壳给每个 tab 套一层，页面深处能知道"自己刚被看见"
- [x] 新增 `widgets/animated_number.dart`：统计四个数字 420ms 从 0 滚到目标值；被看见时重滚，后台变数据不滚、直接落值
- [x] 新增 `test/tab_and_number_test.dart` 8 条（滚到位 / 小数 / 占位符 / 移除动画 / 重进重滚 / 换页淡入 / 同页不重播 / 降级不建层）
- [x] `stats_page_refresh_test` 改为 `pumpAndSettle`：数字有动画，断言等终值
- [x] analyze 0 issue，tests 249 全绿（241 + 8）
- **没做/待定**：
  - 底栏毛玻璃（要 `extendBody` + 各页补底部 padding，属改格局，等你点头）
  - 帧时间实测（模拟器上 `dumpsys gfxinfo` 只看得到 1 帧、SurfaceFlinger latency 返回空，要真机或 `integration_test`）

## 1.8.4（压测收尾）

- [x] 深色 + 135% 字号全量巡检：首页 / 选菜 / 详情 / 统计 / 设置 / 外观，无溢出、无黑黄条、文案均可读
- [x] 详情页顶栏玻璃底部补一条细线（t > 0.4 起淡入），深色下不再和正文糊成一片
- [x] 封面压暗渐变两段 → 三段（0.58 / 0.26 / 0），浅色封面上白字标题对比度更稳
- [x] 搜索框提示文字「搜菜名、拼音首字母、标签或用料」→「搜菜名、拼音、标签、用料」，135% 不再截成省略号
- [x] analyze 0 issue，tests 241 全绿
- **没做/待定**：
  - 底栏毛玻璃（要 `extendBody` + 各页补底部 padding，属改格局，等你点头）
  - 帧时间实测（模拟器上 `dumpsys gfxinfo` 只看得到 1 帧、SurfaceFlinger latency 返回空，要真机或 `integration_test`）

## 1.8.3（P3 运动层）

- [x] 封面 Hero 转场：列表 84×84 缩略图 ↔ 详情通栏封面，tag 统一由 `AppMotion.coverTag(id)` 生成（带 id，同名菜不冲突）；无封面图的菜不参与
- [x] 新增 `widgets/staggered_enter.dart`：延迟折进同一条 controller 时间轴（Interval 占位），不挂定时器；`enabled` 只在首次决定，之后 rebuild 不重播
- [x] 详情页首屏 4 层错峰（标题/说明/元信息/标签），40ms 一档、单层 220ms
- [x] 列表首屏前 4 项错峰；闸门在"第一次拿到数据"的那一帧之后合上，搜索筛选滚动都不重播
- [x] 「移除动画」下全部不播（`AppMotion.enabled` 统一判定）
- [x] 新增 `test/staggered_enter_test.dart` 5 条：淡入到位、index 延迟、移除动画不走动画层、enabled=false、tag 不撞
- [x] analyze 0 issue，tests 241 全绿（236 + 5）
- **没做/待定**：
  - 底栏毛玻璃（要 `extendBody` + 各页补底部 padding，属改格局，等你点头）
  - 帧时间实测（release 包 `dumpsys gfxinfo` 报 0 帧，要 `--profile` 包才拿得到数字）
  - tab 指示器共享滑动、保存按钮形变（现 M3E 导航栏自带选中过渡，再叠一层边际收益低）

## 1.8.2（P2 材质层）

- [x] 新增 `widgets/glass.dart`：`AppGlass`（sigma / opacity / color / borderRadius 可传），`reduceEffects` 打开时退回 97% 不透明纯色
- [x] 详情页 `_CoverHeaderDelegate`：t > 0.01 才建玻璃，sigma 与面色透明度都乘 t，和收起进度联动
- [x] `AppSettings` 加 `reduceEffects`（默认 false，字段 + copyWith + load + persist 四处）
- [x] 设置 → 外观加「减少视觉效果」开关行（`AppSwitchTile`，走 `_apply`）
- [x] 新增 `test/glass_test.dart` 3 条：默认建 BackdropFilter、降级后树里没有 BackdropFilter 且面色 > 95% 不透明、copyWith 不误清字段
- [x] analyze 0 issue，tests 236 全绿（233 + 3）
- **没做**（现结构下做不了，不是偷懒）：
  - 底部导航毛玻璃 —— 要 `extendBody: true` 才有"背后内容"，且 80dp 栏会盖住列表最后一项，得给每页补底部 padding，属改布局
  - 列表页顶栏毛玻璃 —— 顶栏是静态的、body 不延伸到栏下，背后是纯色，糊了看不出来
  - 弹层底衬 —— `M3EBottomSheetTheme` 只有 `scrimOpacity` / `scrimColor`，没有模糊入口；`M3ESnackbar` 不暴露表面
- 留给 P3（运动层）：Hero 封面转场、列表项进场错峰、tab 指示器共享滑动、保存按钮形变

## 1.8.1（P1 反馈层）

- [x] 新增 `core/motion.dart`：五档时长（pressIn 100 / pressOut 160 / state 190 / enter 220）、两档曲线、四个幅度；`AppMotion.enabled` 读系统「移除动画」
- [x] 新增 `widgets/press_scale.dart`：`PressScale` 用 Listener（不抢手势）+ `HitTestBehavior.translucent`，滑动超过 12dp 复位；`SelectionPop` 用 TweenSequence 做 1 → 1.045 → 1
- [x] 按钮（filled / tonal / text / outlined / icon）统一套 0.97；`onPressed == null` 不套
- [x] 胶囊四种统一套 0.96 + 选中弹一下；纯展示的胶囊（IgnorePointer）不动
- [x] 卡片：`theme.dart` 里给 M3ECardTheme 设 `filledPressedElevation = level2`（3dp），`AppCard(onPressed:)` 再叠 0.99
- [x] 新增 `test/press_feedback_test.dart` 5 条：按下缩放、滑动复位、移除动画不缩放、enabled=false 无反应、选中弹回 1
- [x] 233 项全绿（原 228 + 5），analyze 0 issue
- 留在下一版（P2 材质层）：顶栏/底栏/弹层毛玻璃 + 滚动联动 + 低端机降级开关。**没做**：列表项进场错峰、Hero 转场、tab 指示器（P3）

## 1.8.0（正式版）

全站 Material 3 Expressive + 第二轮审查 R32–R62 全修，详见 CHANGELOG。1.7.39 ~ 1.7.52 是这一版的测试包。

## 1.7.52（R48 第二批：UI 两个大文件）

- [x] 新增 `features/recipes/recipe_edit_widgets.dart`（338 行）：`IngEdit` / `StepEdit` 模型、`IngredientEditRow`、`StepEditCard`、计时预设与 `lowConfidenceMark`
- [x] 页面的 `_ingRow` / `_stepCard` 变成薄包装：选分组 / 选单位 / 自定义计时三个弹窗做成回调传进去，页面只剩 `_askChoice` + `setState`
- [x] 新增 `features/recipes/recipe_detail_sections.dart`（260 行）：小节标题、份量调节、食材分组、步骤、做过的记录、时长格式化
- [x] 份量加减不再直接改 `_servingsOverride`，改成 `onMinus` / `onPlus` / `onReset` 回调
- [x] 编辑页 1608 → 1354 行，详情页 746 → 515 行
- [x] 228 项全绿；模拟器实拍：详情页胶囊/食材/份量、份量 +1 后数量联动、编辑页用料行与步骤卡（含「2 分钟 自定义」选中态）均与旧版一致
- 留在下一版：`_importFromImage`（约 210 行 OCR 流程，读写 8 个表单字段）还没搬，要先把表单字段抽成 `RecipeDraft` 草稿对象；这条不着急，等下次动 OCR 时顺手做

## 1.7.51（按 CODE_REVIEW 第二轮 R48 拆第一批）

- [x] `db.dart` 1359 → 1081 行：清单那套 SQL 搬到 `data/db_shopping.dart`（`extension ShoppingQueries on AppDb`），`db.dart` 里 `export` 它，所有调用点零改动
- [x] `AppDb` 补三个给扩展用的公开入口：`raw` / `ping()` / `watchRows()`，注释标明页面别用
- [x] `screenshot_parser.dart` 837 → 602 行：拆出 `screenshot_parser_rules.dart`（133 行）+ `screenshot_parser_lines.dart`（119 行），用 `part` 保住私有符号
- [x] 228 项全绿，analyze 0 issue；模拟器覆盖安装后冷启动正常，选菜 → 生成清单（6 条，主料/辅料/调料分组正确）走通
- 留在下一版：R48 第二批——`recipe_edit_page.dart`（1608 行）与 `recipe_detail_page.dart`（746 行）。这两个是类里的方法，`part` 救不了，必须做 widget 提取：先给编辑页定 `StepEditCallbacks` / `IngCallbacks` 参数束和 `RecipeDraft` 草稿对象，再搬 `_ingRow` / `_stepCard` / OCR 段；详情页按「封面头 / 食材 / 步骤 / 记录」提四个 StatelessWidget。搬完要整页实拍回归（选图、裁图、OCR、撤销、保存）

## 1.7.50（按 CODE_REVIEW 第二轮 R49/R50 修）

- [x] R49 全局数据库搬到 `data/db_holder.dart`；lib 内 17 处 `import '…/main.dart'` 改指 `db_holder`；`main.dart` 只做装配并转发 `appDb`（老测试零改动）
- [x] R50 新增 `data/image_store.dart`：`imageFile` / `deleteImage(s)` / `clearAllImages` / `promoteTempImage` / `deleteTempFile`
- [x] R50 编辑页、重裁确认页里的删图 / 临时 PNG 顶替 / 整目录清空都收进 image_store；11 处 `File(imageFullPath(x))` 换成 `imageFile(x)`
- [x] R50 导出备份的「打包到临时目录再读字节」搬到 `data/backup.dart` 的 `exportBackupForSave()`，设置页不再碰 File
- [x] 新增守卫测试 `test/ui_storage_guard_test.dart` 2 条：UI 层禁写文件系统、lib 内禁 import main.dart
- [x] 228 项全绿（原 226 + 2）
- 留在下一版：R48 拆巨型文件（编辑页 1552 行 / db.dart 1185 行等），要单独一版做，配整页实拍回归

## 1.7.49（按 CODE_REVIEW 第二轮 R36/R37/R39/R40/R44/R45/R55 修）

- [x] R39 `_migrate` 包一个事务 + `PRAGMA user_version`（`kSchemaVersion = 1`），建表和补列要么全成要么全退
- [x] R40 `reopen()` 迁移成功后才换 `_db`，失败不会再留下半可用对象
- [x] R44 内置规则批量插入走事务（`_inTransactionOn`），启动少几十次 fsync
- [x] R45 `snapshotTo` 先写 `.tmp` 再顶替，VACUUM 失败不毁旧备份
- [x] R55 设置一次性写十条走一个事务
- [x] R37 导入备份：包体积 > 256MB 拒收，解包 `maxSize` 512MB
- [x] R36 部分修：`allowBackup=false` + `dataExtractionRules` 关掉云备份/换机迁移；`usesCleartextTraffic` 无法按私网段限制（Android 只支持按域名放行），保留并在 Manifest 里写明原因
- [x] 新增 3 条测试（schema 版本号、重开不重复补规则、快照覆盖不留 .tmp），226 项全绿
- 留在下一版：R48 拆分巨型文件、R49 去掉 core→main 反向依赖、R50 加图片存储层

## 1.7.48（按 CODE_REVIEW 第二轮 R32/R33/R34/R35/R38/R41/R54 修）

- [x] R32 收菜谱前弹确认（显示来源设备 / 菜名 / 料数 / 步数 / 图数），30 秒无应答按拒绝
- [x] R33 单请求 8MB 上限；一条菜谱最多 20 张图（超了整条拒收，不留半份数据）
- [x] R34 图片解码与落盘挪进 isolate
- [x] R35 接收串行化，忙时回 429
- [x] R38 `/hello` 去掉设备名；发送端改用 `x-device-name` 头，提示条能显示来源
- [x] R41 编辑页选图返回补 mounted；R54 字号读取 clamp
- [x] 新增 4 条测试（拒收 / 未确认 / 图超限 / hello 不报设备名），223 项全绿
- 留在下一版：R36 Manifest 收窄（allowBackup、networkSecurityConfig）、R37 解包限体积、R39 迁移事务化

## 1.7.47

- [x] 41 个文件的 `material_ui` 引用改指向桥接文件，`lib/` 里只剩一个文件碰 Material
- [x] 桥接文件用白名单放行符号（骨架 / 应用外壳 / 主题 / 路由 / 图标 / 文本输入 / 弹窗）
- [x] 新增 `test/material_free_guard_test.dart`：绕过桥接即测试失败
- 留在下一版：`pubspec.yaml` 里 `material_ui` 依赖本身还在。要做到「依赖也删掉」得走 A2（fork 改造 M3E 内部 109 个文件，2–3 天 + 永久自维护），暂不动

## 需求池（未排期，2026-11-29 记）

### 网页选菜：把链接发给别人，别人用浏览器挑菜

**要的效果**：我在手机上点「发个链接」，把 `http://192.168.x.x:端口/xxx` 发到家人群里；对方在**任意浏览器**里打开（不装 App、不扫码），看到我家菜谱，勾几道点提交；我这边收到这份「别人选好的菜」，直接进选菜页 / 采购清单。

**为什么走这条路**：现有「附近设备分享」只能手机对手机、且双方都要装 App（`core/lan_share.dart`：UDP 45455 发现 + 随机端口 HTTP `POST /recipe`）。网页版把「对方也要装 App」这个门槛去掉，仍然只在局域网内跑，不引入服务器、不违反离线定位（`FEATURE_MAP.md` D 档只是不云同步，不说不能当局域网服务器）。

**可复用的现成东西**
- `LanReceiver` 已经是一个在跑的 `HttpServer`（`InternetAddress.anyIPv4` + 随机端口），加个 `GET` 路由即可对外发页面
- `sendRecipeTo` 的 JSON 结构（菜谱 + 图片 base64）可以直接喂给页面
- 选菜页已有的「勾选 → 生成清单」流程（上限 6 道、按份量合并）可以照搬成提交后的落库动作

**必须先定的几件事**
1. **入口放哪**：详情页「分享」里加一项「网页分享」，还是选菜页顶栏一个「让家人选」？后者更像本需求的主场景。
2. **页面卖什么**：只有菜名+时长+菜系就能选；带缩略图好看但要考虑手机端发图的流量和内存（现在图片是 base64 塞 JSON）。
3. **提交后落到哪**：直接写采购清单（对方选完我就去买），还是先落成一个「待确认」列表，我在选菜页点头才算？倾向后者，避免别人误点。
4. **链接过期**：页面开多久有效、关掉开关后链接是否立刻失效、同一链接能不能多次提交。
5. **端口**：现在是随机端口，链接里得带端口（`192.168.1.7:38271`）；要不要为这个功能固定一个端口，让链接好记。
6. **安全边界**：局域网内没有鉴权，拿到链接的人都能提交。至少要做：单次提交数量上限（对齐选菜页 6 道）、去重、请求体大小限制、只读展示不外泄备注等隐私字段。

**验收标准（草稿）**
- 同一 Wi-Fi 下，另一台手机浏览器打开链接能看到全部菜谱（至少 8 条不卡）
- 勾 3 道提交后，App 在 3 秒内提示收到，落库无重复、无脏数据
- 对方断网/我关掉开关，页面给出明确提示而不是白屏
- 换到 4G 打不开时，页面文案要写明「需要和手机在同一个 Wi-Fi」

**明确不做**：公网可访问、账号体系、别人也能改我的菜谱、云端托管。

### 从下厨房 / 懒饭导入菜谱

> **1.9.128 进展**：下厨房分享链接导入已落地（用户选了「封面 + 步骤图一起下」的完整版）——
> 编辑页顶栏「从链接导入」→ 贴链接（自动读剪贴板）→ `dart:io HttpClient` 抓手机站 →
> 撞阿里云滑块时进内置 WebView（Android/iOS）滑一下后取 DOM → 解析菜名/用料/步骤/贴士 →
> 下载封面与步骤图（升到 1280 大图规格）→ 落编辑页草稿可改可撤销。
> 懒饭和「从文字导入」仍未做。
>
> **1.9.129 进展**：Android 系统分享入口已接（`ACTION_SEND` text/plain）——下厨房分享 → 选「我的食谱」→
> 冷启动（启动 Intent 的 `EXTRA_TEXT`）或热启动（`onNewIntent` 走 `yg/share` channel）→ `HomeShell` 收到后直接
> 开新建菜谱页并自动导入（`RecipeEditPage(initialLink: …)` → `_runLinkImport`）；认不出链接给提示。
> 仍未做：iOS Share Extension、懒饭、纯文字导入。
> 实测注意：下厨房对机房/代理出口 IP 直接返回滑动验证页，家用宽带/手机流量是否直出未验证，
> 所以保留了 WebView 兜底；Windows 端没有 WebView 实现，撞验证时给提示。
>
> **1.9.130 / 1.9.131 进展（真机卡死排查）**：三星 S21 真机反馈「导入成功后编辑页整页没反应」，
> 模拟器 4 条路径全过复现不出来 → 1.9.130 出诊断包（`lib/core/diag.dart`：diag.log + 看门狗 isolate +
> 帧间隔/慢帧 + 触摸打点 + 设置页「诊断日志」入口）。
> 真机回传日志抓到实锤：验证页 `verify.pop` 后约 150ms，退场动画里的 WebView 又报一次 `onPageFinished`
> （`grabbing=true mounted=true`）——1.9.129 旧代码在 finally 里复位 `_grabbing`，这次回调会重跑 JS 再
> `Navigator.pop` 一次，把底下的编辑页也弹掉（模拟器上人为还原旧时序已复现：`edit.popInvoked didPop=true` →
> `edit.dispose` → 回首页、图片下完 `mounted=false` 不提交）。
> 1.9.131：`LinkVerifyPage` pop 前再加一道 `route.isCurrent` 闸 + 保留 1.9.130 的 `popped` 修复；仍带诊断日志（kDiagBuild=true）。
> 未证实：旧版「填满的编辑页卡死、按返回直接进桌面」的形态与「退回首页」对不上，等真机再测；
> 真机「系统分享冷启动」路径至今没拿到过日志。
>
> **1.9.132 进展（浏览页直出 + 编辑页排版对齐浏览页）**：
> 浏览页步骤不再折叠（删 `_StepText`，`recipe_detail_sections.dart` 直接出 `Text`，15 / 1.62 / 字距 0）；
> 编辑页原来所有输入框都落到 M3E 基线 `bodyLarge`（16 / 24 / 字距 0.5）。
> `AppTextField` 新增可选 `textStyle`（透传 `M3ETextFieldTheme.inputTextStyle`），
> 只在编辑页调用点传：菜名 20 / 1.3 / w600、说明与小贴士 15 / 1.55 / 字距 0、用料名称与数量 15 / 1.4 / 字距 0、
> 用料单位框 Text 同步改 15 / 1.4、步骤正文 15 / 1.62 / 字距 0；浏览页说明从 bodyMedium（14 / 20 / 0.25）
> 提到 15 / 1.55 / 字距 0。新增 `test/ui_19132_test.dart` 5 条。
> 另查实：① 模拟器实测进做菜页 Activity 窗口 `fl=KEEP_SCREEN_ON`（wakelock_plus 链路正常，真机仍失效原因待定）；
> ② 纯黑下开关轨道：开 `primaryContainer` #2A2320、关 `surfaceContainerHighest` #2B251E，两档几乎同色；
> ③ 长按菜单 `card_actions.dart` 只有「开始做 / 加到采购清单」；④ 外观与列表页底部「菜谱列表 → 默认排序」
> 与首页右上角排序重复（两处都写 `defaultSort`）；⑤ 编辑页点封面只弹 拍一张/相册/移除，点步骤图无响应。

**要的效果**：在下厨房或懒饭里看到一道菜，两步之内弄进本 App，不用手打。

**现状（对着代码核过）**
- 导入只有一条路：截图/相册 → 原生 OCR（`MainActivity` 的 `yg/ocr` + `screenshot_parser.dart`），识别规则可维护
- 没有任何联网抓取能力：`pubspec.yaml` 里没有 http/dio，`lib/` 里唯一的 `HttpClient` 在 `core/lan_share.dart`，只连局域网
- 没有分享接收：`AndroidManifest.xml` 里只有 launcher 的 `intent-filter`；底部那段 `PROCESS_TEXT` 是 Flutter 模板自带的 `<queries>`（包可见性声明），不是入口

**三条路线，按性价比排**

1. **粘贴导入（推荐先做）**：外部 App 里复制菜谱文字 → 本 App「从文字导入」读剪贴板 → 复用现有解析规则切成菜名/用料/步骤。不用联网，不碰网页结构，`Clipboard` 现在只有写没有读，加读是几行；难的是解析器要能吃「段落」而不是「OCR 行」
2. **截图 OCR（已能用，做兜底）**：现在就能走，只是长菜谱要截好几屏、图片里夹广告
3. **分享链接进 App 抓网页（最后考虑）**：要加 http 依赖 + `ACTION_SEND`/`ACTION_VIEW` 的 intent-filter + `MainActivity` 把链接转给 Dart 侧。代价是「完全离线」被破一个口子、下厨房和懒饭的 H5 结构随时会变（改一次修一次），还可能撞登录墙/反爬

**必须先定的几件事**
1. 入口放哪：「＋记一道菜」里加一项「从别处导入」，还是编辑页顶部一个「粘贴」？倾向放进新建流程的第一步（截图导入 / 粘贴导入 / 手填三选一）
2. 粘贴的文本里必然混着「展开全部」「下载 App 领红包」这类噪音，要不要维护一份「噪音行黑名单」放进现有的识别规则里（现在规则表已经能配）
3. 封面图怎么办：粘贴路线拿不到图，是留空（用户自己补拍）还是让用户顺手贴一张截图裁出来
4. 导入结果必须落到编辑页可改，不能直接入库——第三方文本的用量格式太随意（「适量」「一小把」）

**验收标准（草稿）**
- 从下厨房复制「用料 + 步骤」两段文字，粘贴后菜名、用料与数量、步骤顺序正确，时长/份量能推断的填上
- 混入「展开全部」「下载 App」等噪音行时自动剔除，不塞进步骤里
- 懒饭的一条文本同样能导入
- 解析结果全部落在编辑页草稿里，不改原库

**明确不做**：登录下厨房账号批量抓收藏、绕反爬、把别人的图批量搬进来。

## 1.7.46：状态栏图标兜底 + 弹层双抓手 + 封面图分支验收

1. 状态栏图标一直是白的：Material 的 `AppBar` 会自己声明 `SystemUiOverlayStyle`，M3E 的顶栏不会（`appTopBar` 只是画内容）。所以没有顶栏的页（统计、设置这些其实有顶栏，但顶栏不声明）以及从详情页返回后，图标色就停在上一页留下的值上——统计页那张实拍里时间/信号几乎看不见
2. 修法：`app.dart` 的 `MaterialApp.builder` 里包一层 `AnnotatedRegion<SystemUiOverlayStyle>`，按 `Theme.of(context).brightness` 给 light/dark。逐页里更靠内的声明仍然优先，详情页封面展开时自己会换成白图标（`_CoverHeaderDelegate` 每帧回报的那条逻辑没动）
3. 「今天吃什么」弹层两条抓手：`M3EBottomSheet` 自带一条，`random_pick_sheet` 里又照着搬了一条 38×4 的 `Container`。删掉自绘那条
4. 封面图分支首次验收：给「葱油拌面」加封面（相册 → 裁切 → 保存），确认 `_CoverHeaderDelegate` 的图分支全通——图铺在顶栏下、t<0.5 时白字白图标、上滑收成实底、t≥0.5 切深图标、点封面进 `photo_viewer`（黑底 + 底部菜名 caption）、封面缩略图同时出现在首页列表和选菜卡片上
5. 顺带把「统计有数据」这态也验了：做完一次烹饪 → 打过 4.0 分，统计页数字/最常做/最近记录都正常，`做过 1 次` 胶囊回到详情页
6. 字号 85% 下限、135% 上限、浅色/深色、100% 下统计/设置/识别规则/规则弹窗/分享弹层/随机挑菜弹层逐页过完
7. 版本 1.7.46+82

## 1.7.45：排版收口到 M3E 的 15 档（+15 档强调）

1. 病根：`buildTheme()` 一直没设 `textTheme`，页面里的 `Theme.of(context).textTheme.*` 吃的是 Flutter 自带的 Typography，而 M3E 组件内部吃 `M3ETypography.material3()`——两套表并存，`letterSpacing`、`height`（M3E 用绝对行高 ÷ 字号）、`leadingDistribution: even` 都不同，所以同一屏里「页面写的 14 号」和「胶囊里的 14 号」看起来不一样高
2. 修法：`ThemeData.textTheme` 直接由 `M3ETypeScale.baseline().apply(color: onSurface).toTextTheme()` 生成；同时导出 `appTypeScale` / `appTypeScaleEmphasized` 和 `appTypeEmphasized(role)`，强调文字（标题、统计数字、「第 N 步」）改用 700 字重的强调档，替掉散落的 `fontWeight: w600`（w600 不在 M3 的 30 档里）
3. 清掉的临时字号：11 / 12 / 13 / 15 / 18 / 26 / 30 全部映射到标准档（labelSmall 11、labelMedium 12、bodyMedium 14、bodyLarge 16、titleLarge 22、headlineSmall 24、headlineMedium 28）；共 15 个文件、约 40 处
4. 其中几处 `TextStyle(fontSize: 12)` 本来就没生效——M3E 的 chip / 列表项只收 `String`（`plainTextOf` 拆出来），样式根本传不进去，顺手删掉
5. 校验：analyze 0、217 测试全绿、x64 包在 100% / 135% × 浅色 / 深色下逐页看过（首页、详情、编辑、烹饪、选菜、清单、统计、设置、外观、关于）
6. 版本 1.7.45+81

## 1.7.44：135% 字号下的两处挤压

1. 输入框不跟字号长：`M3ETextFieldTheme.containerHeight` 默认写死 56dp、`verticalPadding` 8dp，文字按 1.35 放大后「浮起的小标签 + 值」两行塞不进 56dp，值贴着底边（深色 135% 实拍最明显）。修法：`app_fields.dart` 新增 `appFieldHeight(context)` = `56 + (scale - 1) * 28`（`scale` = `MediaQuery.textScalerOf(context).scale(1.0)`，夹在 1~2），`verticalPadding` 同步 `8 * scale`；编辑页用料行那个写死 56 的「单位」盒子也改用这个函数，三个块继续等高
2. 份量行落单：选菜页把「点选的菜按原份量」和三个份量胶囊塞在同一个 `Wrap` 里，135% 下「6 人份」被挤到第二行、左边孤零零挂着。修法：说明文字单独一行，胶囊另起一行**横向列表**——先试过定宽 `Row`，320dp 窄屏直接溢出，被 `pick_and_random_test` 的「窄屏 + 大字号不溢出」用例挡下来
3. 深色模式走查：首页 / 详情 / 选菜 / 采购清单 / 编辑 / 统计 / 设置 / 分享弹层逐页看过，没有掉色、没有白图标压在深底上（详情页状态栏已在 1.7.43 处理）
4. 校验：`flutter analyze` 0、`flutter test` 217 全绿、x64 包在 135% 下浅色 + 深色各过一遍
5. 版本 1.7.44+80

## 1.7.43：残留 Material 清零（输入框 / 详情顶栏 / 看图 / 清单行）

1. `app_fields.dart`：`AppTextField` 加 `tint`（整块淡色底，替掉「识别没把握」的 Material 橙色 `enabledBorder`）与 `borderless`（步骤正文写在卡片上）；`maxLines` 改 `int?` 支持不限行；新增 `AppFormField`——自己 new/dispose `TextEditingController`，替 `TextFormField(initialValue:)`，为的是躲开弹窗退场动画期间输入框重建导致的 used after dispose
2. `app_controls.dart`：新增 `AppTappable`（包 `M3ETappable`，`pressedScale: 1` + `M3EInteractionState.opacity` 自画状态层，带 `borderRadius` / `semanticLabel`），替掉全部 `InkWell` / `InkResponse`（10 处）；新增 `AppEdgeFade`；`AppProgress` 加 `trackColor` 透传（M3E 默认轨道是 secondaryContainer 浅绿）
3. `photo_viewer.dart` 重写：`showGeneralDialog` + 黑底页 + `InteractiveViewer`，关掉用右上角图标按钮（测试从找「关闭」文字改成找 `Icons.close`）
4. `recipe_detail_page.dart`：`SliverAppBar` + `FlexibleSpaceBar` → 自写 pinned `SliverPersistentHeader`（封面 200dp / 工具栏 56dp，`t = shrinkOffset / (maxExtent - minExtent)` 叠 `surface.withValues(alpha: t)`，无封面图时 range = 0 → t 恒 1 实底）；顶栏图标 `Color.lerp(白, onSurface, t)`；`_Meta` 实心胶囊 → `AppAssistChip`
5. `shopping_page` / `pick_tab_page` 底栏 `Material` → `DecoratedBox` + 顶部 `outlineVariant` 细线；采购清单 `_itemTile` 重排成一行（`AppTappable` 整行 + `M3ECheckbox` + 名称 + 数量 + 铅笔 + ×）；份量行 `SizedBox(26)` → `ConstrainedBox(minHeight: 26)`（135% 下会被压扁）
6. `recipe_list_page` / `ingredient_rules_page` 横滑 chips 包 `AppEdgeFade`：**先用 `ShaderMask(dstIn)` 实拍完全看不出效果**，改成右侧 40dp「透明 → `colorScheme.surface`」覆盖层才可见
7. `core/theme.dart` 删掉 `inputDecorationTheme`（场上已无 Material 输入框）
8. 详情页状态栏：这一页没有 `AppBar`，也就没人声明状态栏样式，图标一直留在「白色」——压在米色页头上基本看不见。改成 `AnnotatedRegion<SystemUiOverlayStyle>`：`_CoverHeaderDelegate` 每帧按 `t` 回报「现在是不是压在图上」，外层再用 post-frame 切 `light` / `dark`（不能在 build 里直接 setState）
9. 胶囊文字发灰：M3E 把 `onPressed == null` 当禁用态，标签色压到 38% 白；而调用点传的 leading `Icon` 自带颜色不受影响，于是「图标深、文字浅」两截色。修法：`app_chips.dart` 里展示用的 `AppAssistChip` / 无回调的 `AppChoiceChip` 给一个空回调按正常态上色，外面包 `IgnorePointer` 让它点不动、也不出水波纹
10. 校验：`flutter analyze` 0 error、`flutter test` 217 全绿、x64 包上 `medium_phone` 按 100% / 135% 两档复看
11. 版本 1.7.43+79

留在下一版：

1. ~~字号滑块只作用于 `textScaler`，还没有接管 M3E 自己那 30 档 type scale~~ ——1.7.45 关掉：`ThemeData.textTheme` 直接由 `M3ETypeScale.baseline()` 生成，全站只剩这一张表，滑块再乘 `textScaler` 就是在这张表上整体放大，不存在两套并存
2. ~~详情页「有封面图」那条分支本机没数据能复现（设置页统计图片 0），只实测了无图分支~~ ——1.7.46 关掉：塞进封面图后逐态验过（白字白图标 → 上滑收实底 → 切深图标 → 点开看图器）

## 1.7.42：按模拟器实测问题清单逐项修

1. 滑块卡死：根因是 `M3ESlider` 的轨道坐标没算全局 `textScaler`——界面被 1.35 倍放大后，点在哪都被换算成「超出最大值」再夹回 1.35。修法：`appearance_settings_page` 把滑块（连同比例预览）包进 `MediaQuery.withNoTextScaling`，滑块按真实像素走，外面的文字照旧放大；同一处「字号」行从 `AppListTile` 换成 `Icon + Text` 的 `Row`，顺手解决深色下露出近黑色面板
2. Tooltip 顶状态栏：`M3ETooltip` 纯文字默认 `preferredPlacement = above`，顶栏贴着屏幕上沿时无处分身，被 clamp 到 y≈0。修法：`AppIconButton` 不再把 `tooltip` 交给 `M3EIconButton`（它默认 above），改传 `semanticLabel` 并自己包 `M3ETooltip(preferredPlacement: below)`
3. 菜单看不出当前值：M3E 的 selected 只换一层极淡的底色，米色底上看不见。修法：三个选择器给选中项加 `trailing: Icon(Icons.check)`（新增私有 `_SelectedCheck`），不依赖 M3E 的淡底色
4. 编辑页输入框与选择框风格不一：`AppTextField` 传自定义 `M3ETextFieldTheme`——`filledShape` / `outlinedShape` 用 `AppRadius.control`，`activeIndicatorWidth` / `focusActiveIndicatorWidth = 0` 去掉底部横线，容器色改 `surfaceContainerHighest`
5. 统计页两行卡片不等高：`_cell` 外面套 `IntrinsicHeight` + `crossAxisAlignment: stretch`
6. 提示条压住详情页底栏：M3E 提示条挂根 Overlay，不认 `Scaffold` 底栏（Material 的 `ScaffoldMessenger` 会避开）。修法：`app_feedback.dart` 新增 `AppBottomBarInset`（挂载时把栏高登记进全局表，按挂载顺序取最上层）+ `appSnack` 的 `bottomInset`；抬升量 = 栏高 + 8 − 提示条自带的 `overlayBottomInset + 手势区`，比到底栏上沿多留 8dp。detail / 选菜 / 采购 / 首页框架各自声明栏高（72 / 68 / 68 / 80）。**一开始写成 `InheritedWidget`，实测 inset 恒为 0**——提示条是从按钮回调里弹的，回调的 context 在 `build` 返回的那层之上，查不到自己建出来的继承组件
7. 幽灵返回键：四个 tab 根页 `appTopBar(..., back: false)` 直接不给返回键（根因仍未定位，只是屏蔽症状）
8. 顺手统一：`pick_tab` 的「今天吃什么」、`cook_mode` 的计时三态、`lan_share` 的「重新找」从 Material `FilledButton.tonalIcon` 换成 `AppFilledButton.icon(tonal: true)`
9. 校验：`flutter analyze` 0、217 条测试全绿、x64 包重上 `medium_phone` 模拟器复测

## 1.7.41：顶栏 / 提示条 / 选择器 / 杂项组件

1. 新增 `lib/widgets/app_bars.dart`：`appTopBar()` 包 `M3EAppBar.top`，补上 M3E 不自动给的返回键（按 `Navigator.canPop`）、标题单行截断；17 处 `AppBar` 全换
2. 新增 `lib/widgets/app_feedback.dart`：`appSnack()` / `appSnackClear()` 包 `M3ESnackbar`。M3E 的提示条挂在 **根 Overlay** 上，不能像原来那样借 `ScaffoldMessenger` 的 key —— `Overlay.of` 是从下往上找的，拿 Overlay 自己的 context 会报 "No Overlay widget found"，所以改成「有页面 context 就用页面的，没有就借常驻主框架的 `appHomeKey`」；`MaterialApp` 改挂 `navigatorKey: rootNavigatorKey`
3. 新增 `lib/widgets/app_selects.dart`：`AppSelectField`（表单里带小标题的字段）、`AppSelectInline`（列表项尾部 / Wrap 里的窄控件）、`AppMenuButton`（图标 + 弹出菜单，替代 `PopupMenuButton`）。**没有**用 M3E 自带的 `M3EDropdownMenu`：它的选中项会渲染成 chip 摆进字段里，塞进列表项尾部或一行 Wrap 会把旁边控件挤变形
4. 换完：Divider 16 → `M3EDivider`；Tooltip 4 → `M3ETooltip`；Slider 1 → `M3ESlider`；Switch 1 → `M3ESwitch`；`CheckboxListTile` 1 → `M3ECheckbox` 自拼一行（`label` 也算点击热区，点菜名能勾）；Dropdown 7 + PopupMenu 2 → 上面那三个
5. 测试：`find.byTooltip` 匹配不到 `M3ETooltip`，改用 `find.byWidgetPredicate`；新增「二级页顶栏有返回键 / 首页没有」「点菜系字段弹菜单、选完字段跟着变」两条，共 217 条
6. 版本 1.7.41+77

留在下一版：

1. 仍是 Material 且刻意保留的少数点（代码里都有注释）：`recipe_edit_page` 用料名（橙色 `enabledBorder` 表示「识别没把握」）与步骤正文（无边框多行）2 处 `TextField`；4 处弹窗里的 `TextFormField` 用 `initialValue` + 本地变量，为躲开对话框退场动画期间的 "used after dispose"（`ingredient_rules_page` 另有 1 处同理）；`recipe_detail_page` 的 `SliverAppBar`（封面图要 `flexibleSpace`）；`photo_viewer` 的全屏看图（要黑色遮罩 + 透明 Dialog，M3E 弹窗没有 barrierColor）；`Scaffold` 本身仍用 Material
2. ~~字号滑块（0.85–1.35）仍靠 `MediaQuery.textScaler` 全局放大，没乘进 `M3ETypography` 的 30 档~~ ——1.7.45 起全站排版就是 M3E 那 30 档，滑块只乘一次 `textScaler`，不再有「两套一起乘」的问题
3. 双树共存何时收成纯 `M3EMaterialApp`：它会用 `M3EThemeData.toThemeData()` 整个替换现在的 `buildTheme`（卡片 0 抬升、AppBar 主题、输入框描边都在里面），没有真机截图核对前不建议动
4. 配色若觉得太艳，`DynamicSchemeVariant.expressive` → `fidelity` 一个词就能换；卡片圆角 20dp、chip 字号 14、M3E 顶栏比 Material 高 8dp 左右，这几个观感值待拍板

## 1.7.39 / 1.7.40：Material 3 Expressive 全量替换（已出测试包，未发 Release）

1. 主题层：`lib/core/design_tokens.dart`（间距 / 圆角 / 字号三套常量）+ `theme.dart` 用 `DynamicSchemeVariant.expressive` 生成色板，`MaterialApp.builder` 里包 `M3ETheme` 实现双树共存，`kUseExpressiveTheme` 可一键退回
2. 外壳组件：`lib/widgets/app_buttons.dart`、`app_controls.dart`、`app_chips.dart`、`app_surfaces.dart`、`app_dialogs.dart`、`app_fields.dart`，业务页面只认这些外壳，不直接 import M3E
3. 1.7.39 换完：按钮 68 处、图标按钮 26 处、FAB 2 处、进度条 12 处、chip 25 处
4. 1.7.40 换完：Card 21、ListTile 25、SwitchListTile 6、NavigationBar / NavigationRail、底部弹层 5、对话框 13、TextField 9、分段按钮 3
5. `material_3_expressive` 1.2.3 vendor 到 `third_party/`（改 path 依赖，`analysis_options.yaml` 排除该目录），版本号 1.7.40+76

## 已发（1.7.38）

1. 选菜页 `_peopleBar` 从 Row 改 Wrap：320dp / 135% 原来右溢 11px，现在换行
2. 选菜页网格从 `childAspectRatio: 0.86` 改成 `mainAxisExtent`：高度按「封面（宽 × 11/16）+ 文字区（80 + 40×(字号-1)）」算，360dp / 135% 原来底溢 13px
3. 新增 `AppDb.setShoppingChecked(ids, checked)`：一条 `UPDATE ... WHERE id IN (?)` 整组改，勾上同时 `COALESCE(bought_qty, qty)`；清单页 `toggleGroup` 改用它
4. 编辑页读库时把认不出的 `kind` 归一成空串（当自动），不再显示「已手动设为其他」
5. 导航设置页「恢复默认顺序（…）」的括号内容改成 `kDefaultNavOrder.map(navPageLabel)` 拼
6. 测试 +5（窄屏大字号不溢出 ×3 档、整组勾、点分组标题、脏 kind 编辑页、恢复默认文案），共 215 条

## 已发（1.7.37）

1. `shopping_items` 加 `bought_qty REAL`；`ShoppingRow.boughtQty` + `stillNeed`；`_ensureColumn` 补列
2. `toggleShopping` 勾上时 `bought_qty = COALESCE(bought_qty, qty)`，取消勾清成 NULL
3. `replaceShopping` 改成比「已买量 vs 新需求量」决定勾：没买过不勾、买够了勾、没买够放开勾但留着 bought_qty；`before.bought != null` 也算买过（不然上一轮放开的勾下一轮会被当成没买）
4. `appendShopping` 合并时留着 `bought_qty`，勾放开
5. 新增 `restoreShopping(items, dishes)`：单事务整份写回（连 checked / bought_qty），给清单页撤销用
6. 清单条目副标题加「已买 X · 还差 Y」；清单页 `_roll` 先拍快照，替换后给 8 秒「撤销」
7. 选菜页 `_submit` 成功即清空 `_servings` / `_names`；`_random` 改用 `r.servings`，`_peopleBar` 文案改「点选的菜按 N 人份」
8. `lan_payload` encode/decode 带 `kind`
9. `recipe_list_page._onSearchRequested` 先清 `_q` / `_cuisine` / `_maxMinutes` / `_tag` / `_searchCtrl`
10. 测试 +6（买不够、追加保留、取消清记录、撤销还原、追加后清空、跳转清筛选、分享带 kind），共 210 条

## 已发（1.7.36）

1. `recipes` 加 `kind TEXT NOT NULL DEFAULT ''`（空=自动）；`_migrate` 用 `_ensureColumn` 给老库补列
2. `RecipeRow.kind` / `RecipeDraft.kind`，`saveRecipe` 的 INSERT / UPDATE 都带上它
3. `dish_kind.dart` 新增 `dishKindCode` / `dishKindFromCode` / `resolveDishKind`（手动值优先，没有才 `classifyDish`）
4. 编辑页「类型」`SegmentedButton`（自动/荤/素/主食）+ `_autoKind` 实时预览；详情页只在手动定过时显示类型标签
5. `random_pick_sheet._kindOf` 改走 `resolveDishKind(code: r.kind, ...)`
6. 测试 +3（手动值优先、没选过仍自动、认不出的 code 当没选），共 204 条

## 已发（1.7.35）

1. 新文件 `core/nav_intents.dart`：`recipeSearchRequests` 自增计数 + `requestRecipeSearch()`，跨页「请菜谱页聚焦搜索」用
2. `pick_tab_page.dart` 删掉搜索框、菜系 chip、标签 chip、`_filter`、用料索引、`_allTags`，只留 `_sorted`（最近/常做/高分）
3. 选菜页新增 `_decideBar`（今天吃什么 + 搜菜谱）、`_peopleBar`（2/4/6 人份，再点取消）、`_sortBar`；`_baseServings` 优先用 `_people`
4. AppBar 骰子移除，随机入口只剩「今天吃什么」大按钮
5. `app.dart` 监听 `recipeSearchRequests` 切到 `NavPage.recipes`；`recipe_list_page.dart` 加 `FocusNode`，postFrame 里 `requestFocus()`
6. 测试 +2（按 4 人份选中、搜菜谱只发意图且本页无 TextField），共 201 条

## 已发（1.7.34）

1. 清单页结构改成一个 Card：`_billCard(shop)` = 标题行（本单 N 道 · 共 M 人份 / 收起展开）+ 菜名行（点进 `RecipeDetailPage`）+ Divider + 缩进一层的「清单 x/y + 加一项 + `_grouped`」
2. `_planOpen` 默认 true；收起时整个 body（菜名 + 清单）都收，只剩标题 + 一行菜名
3. plan 为空（老数据）时标题降级为「清单 · N 条料」，不显示空的菜名层
4. 删掉原 `_planBar`（独立小卡）和 build 里平级的「清单 x/y + 加一项」行

## 已发（1.7.33）

1. 新表 `shopping_plan_dishes`（recipe_id / name / servings / position），`_migrate` 里 CREATE IF NOT EXISTS，老库升级自动补表
2. `replaceShopping(items, {dishes})` 整份换掉菜名快照；`appendShopping(items, {dishes})` 同一 recipe_id 人份相加、新菜按 position 往后排；`clearShopping` / `wipeAll` 一起清
3. `applyPickedDishes` 和 `addRecipeToShopping` 都把菜名传下去，选菜 tab / 清单页骰子 / 菜谱长按 / 详情页「加清单」四个入口都能记上
4. 清单页顶部 `_planBar`：收着=一行「本单 N 道 · 共 M 人份」+ 一行菜名（省略号），展开=一道一行「菜名 · N 人份」可点进 `RecipeDetailPage`
5. 备用方案 B（缩略图卡）、C（按菜分区）、D（AppBar 计数+弹窗）当时没选，B/D 想加也就是换 `_planBar` 的壳

## 已发（1.7.32）

1. 采购 tab 改名「选菜」，一级页＝选菜页（搜索/筛选/卡片/卡片内改份量），顶部一条已选菜名 chip（`InputChip`，点 × 移除）
2. 清单降为二级页：`ShoppingPage` 改成 push 路由，「生成清单」生成后自动进清单页，「继续加菜」/返回回到选菜页，已选保留
3. 生成默认替换（已买保住），「追加」做次按钮；落库逻辑抽到 `shopping_flow.applyPickedDishes`，选菜页/清单页骰子/菜谱页加清单共用
4. `core/nav_pages.dart` + `AppSettings.navOrder`：顺序存 `app_settings` 的 `nav_order`（枚举 name 逗号串，认不出丢弃、缺的补最后）
5. `HomeShell` 改成记 `NavPage _current` 而不是下标，`IndexedStack` 子页挂 `ValueKey(p.name)`，调序不丢页面状态
6. 设置 → 「底部导航栏」（`NavOrderSettingsPage`）：上下箭头换位，改一步落盘一步，可恢复默认
7. `core/dish_kind.dart`：菜名 → 用料 → 标签三级判定荤/素/主食，带别名词表（鸡毛菜、牛油果、鸡蛋→蛋）和调料剔除（蚝油/鱼露/鸡精/猪油/虾皮…）
8. `pickRandomDishes` 加 `kindOf` + `balanced`：按 `balancedSlots` 分格挑（2 道 1 荤 1 素 … 5 道 2 荤 2 素 + 随意），某类空了退回全池
9. 「今天吃什么」加「荤素搭配」chip（默认开）、结果行荤/素小标、`_shortage()` 提示某类不够

## 已发（1.7.31）

1. 选菜页（B 方案）：采购页「加菜」→ 独立选菜页，搜索 + 菜系/时长/标签筛选 + 两列带图卡片，选中后在卡片上改份量，底部「替换清单 / 追加」
2. 采购页只留清单，空态给「选菜」「今天吃什么」两个入口
3. 今天吃什么：加权随机（三天内做过 ×0.2、两周内 ×0.55，4 分以上 ×1.8、1~2 分 ×0.7，同菜系 ×0.35），可挑 2~5 道、可限定 30 分钟内，「换一批」避开上一批
4. 菜谱列表长按、详情页「加清单」，都走 `addRecipeToShopping`：问份量 + 追加/替换
5. 新增 `planShopping`（纯函数，选菜页和随机挑菜共用）、`appendShopping`（同名同单位合并且取消已勾）

## 已发（1.7.24）

1. 检查更新（半离线，点了才开浏览器）
2. 开源协议 MIT + 版权声明
3. 说明加上「本项目代码由 AI 辅助编写」
4. OCR 原始行落盘，留最近 10 份，设置里可导出
5. 修「开水一壶」
6. 自动备份，7 天一次，留最近 3 份
7. 识别耗时预估
8. 份量换算（按人数 1~20）
9. 步骤配图裁切（框钉屏幕 + 检查配图页）

## 已发（1.7.28）

1. 步骤排序支持拖动

- 步骤卡右上「≡」按住即可拖动，上/下移按钮已删掉
- 用 `CustomScrollView` + `SliverReorderableList`（`onReorderItem`）替换原 `ListView`
- 编号按列表顺序现算，保存时按新顺序重排 `step_index`；拖动中文字、配图、计时不丢

2. 导入备份后不用重启

- 导入时先把备份里的库落到临时文件并试打开，再换图片，最后关连接、换库、重开
- `AppDb` 加了 `closeConnection()` / `reopen()`，重开后变更流重新广播，页面自动按新数据重画
- 坏包（缺库、库打不开）在覆盖前就被拦住，旧库原样保留

3. 代码审查查出的三条（都有回归测试）

- 统计页整页改成订阅 `AppDb.watchStats()`：之前常驻在 IndexedStack 里只 build 一次，做完菜数字不更新
- 「跳过评分」不再写 0 分：`markCooked` 收到 null 时保留上一次评分（`COALESCE`），`queryStats` 的平均分只算 >0 的记录，老数据里的 0 分不再拉低平均分
- 菜系/口味选项 = 预设 + 当前值：导入的备份里有「粤式」这种预设外写法时，编辑页不再断言失败

4. 导入备份换图片不再「先删后拷」

- 拷到 `images.importing/` 成功后再整目录换上去，换失败自动回滚旧目录
- 之前是先清空本地图片再拷，中途失败会让所有封面消失
- 备份里没有图片时直接跳过，不动本地目录

5. 导入备份失败时不再把 app 弄死

- 旧库（`.previous`）改成新库确认可用之后才删
- 新库打不开就整库回滚并重开旧库，抛「已回滚到原来的库」
- `reopen()` 失败会关掉半开连接；`closeConnection()` 幂等，不再因重复关闭抛错盖掉真实原因

6. 数据流在导入空窗期不再「死订阅」

- `_watch` / `_watchValue` 改成 controller + 手动订阅：查询失败跳过这一轮，等下次 `_ping` 重试，流不会带错误结束
- 顺带修掉 `async*` 版本 `cancel()` 收不了尾的问题
- 列表页/采购页/统计页的流提到 State 字段，搜索时不再每敲一个字重建订阅
- 导入期间弹不可关闭遮罩，挡住关连接那几百毫秒

7. 手动给步骤选配图不再被裁成方图

- 新增 `forStep` 模式：等比缩到 1600 存 JPEG，文件名带 `step_` 前缀（图片迁移靠它区分步骤图和封面）
- 原生缩图失败时退回原样复制，同样带前缀

8. 检查配图页里「不要这张封面」能生效

- 加 `_coverDecided` 标记，区分「明确不要」和「还没设」
- 封面决策抽成纯函数 `resolveCoverAfterOcr`，配 5 条单测

9. 导入时缺图会明确提示

- probe 阶段收集库里引用的图片名，导入后比对实际文件
- `ImportResult.missingImages` 带出缺失列表，设置页提示「有 N 张配图缺失，封面会空白」
- 缺图不影响导入本身

10. 改设置里的「默认排序」立刻生效

- 列表页常驻 IndexedStack 不会重建，之前只在构造时读一次默认排序，改完要重启
- 改成监听 `appSettings`，只在默认排序真变化时更新当前排序（改字号不会重置手动选的排序）
- 坑：状态字段别用 `late` 惰性初始化，首次读它发生在回调里，比较永远相等

11. 代码审查剩下的 19 条全修完（都有回归测试或复核结论）

- 「识别可能不准」标黄失效：合并两列碎片/续行时补回 `score`，重建用料对象时补回 `low`
- 图片迁移：先改库引用再删原图；末段孤儿清理加了「引用集为空不删」保护
- 手动导出备份统一走 `VACUUM INTO` 快照，和自动备份一个口径，且不留临时文件
- 导入后的重开不再往备份库里补内置识别规则（规则表全空时才补）
- 启动期图片迁移/自动备份会避开正在进行的导入
- 设置页 build 里两次查库都包进 try，空窗期重建不再红屏
- 编辑页份量补「更多」下拉到 20 人份；空步骤菜谱进烹饪页不再 RangeError
- 图片命名同名自动加 `_1`、`_2`，同一毫秒连存两张不覆盖
- 三处弹窗不再手工 dispose controller（退场动画期间会 used after dispose）
- 步骤拖回原位直接 return
- Android：OCR 与备份/缩图拆成两条线程；退出时把 `engine.close()` 排到识别之后；长截图识别全程 try/finally 回收位图；`createScaledBitmap` 返回原图时不回收；检测阶段丢弃框补上分片偏移
- 细节与验证方式见仓库根 `CODE_REVIEW.md`

## 已发（1.7.30）

1. 采购清单按一次真实采购重做

- 选菜从 Chip 改成复选框，选中后右侧出现「N 人份」步进（默认菜谱份量，退出即弃），生成时逐条 `scaleQty` 按比例折算
- 同名同单位先本地累加再落库，分组取第一次遇到的那组；清单按 主料/辅料/调料/其他 分组，每组显示「已买/总数」和全勾的勾；点组标题可整组勾上/取消
- `replaceShopping` 不再整表删重插：按 `名称|单位` 保留 `checked`，返回保住的条数，提示里说明「保住了 N 条已买」
- 新增 `addShoppingItem` / `updateShoppingItem`（支持 `clearQty`）/ `deleteShoppingItem`；删除给撤销 SnackBar；清空改为二次确认
- 「生成清单」挪到固定底栏，菜谱一多也不会被埋到列表最下面
- 数量显示改走 `units.dart` 新增的 `formatQtyCoarse`：克/毫升按整数（<10 留一位小数），个数类按半个，不再出现 33.33 克、2.67 汤匙
- 老数据分组值越界时由「其他」兜住，不会凭空消失

2. 搜用料 + 标签筛选

- `AppDb.ingredientSearchIndex()` 一次查出 `recipe_id → 用料名`，避免逐菜查库；`queryRecipes` 的 WHERE 也补了 `id IN (SELECT ... FROM ingredients ...)` 这一支
- 列表页整页提到一个 StreamBuilder 里，每批数据到达时用 `identical(rows, _indexedFor)` 判断要不要重建索引与标签集合；库关闭重开期间 catch 住按空索引处理
- 新增标签 chip 横条（仅当库里真有标签时出现），「全部」同时清掉菜系/时长/标签
- 回归测试 `test/shopping_and_search_test.dart` 6 条

3. 局域网设备间分享（带图）

- 发现：UDP 45455 广播 `RECIPE_BOOK_V1`，接收端单播回 `OK|端口|设备名`；发送端同时发受限广播和按 /24 推出的子网广播，400ms 一轮最多三轮
- 传输：接收端 `HttpServer` 监听随机端口，`POST /recipe` 收 JSON（封面与步骤图 base64），落盘改名后入库，重名自动加编号（`lan_payload.dart`）
- 接收端只带菜谱本身，做过几次、评分这些本机记录不跟着走；请求体上限 32MB，单图 8MB 以上不带图
- UI：详情页右上角分享图标 → 底部「把这道菜发给附近设备」面板（扫描中 / 设备列表 / 发送中 / 已送达 / 没找到的排查提示）；「设置 → 数据与备份」新增接收开关（默认开），副标题显示本机名
- 设备名：Android 走新增的 `yg/device` 通道取 `Build.BRAND + Build.MODEL`，桌面取 `Platform.localHostname`
- `LanReceiver` 由设置开关驱动启停（`updateSettings` 里同步），单测环境跳过真实绑定，测试用 `start(forceLoopback: true)` 只绑 127.0.0.1 打通「HTTP 真发一次」链路
- Android 补 `INTERNET` / `ACCESS_NETWORK_STATE` / `ACCESS_WIFI_STATE` / `CHANGE_WIFI_MULTICAST_STATE`，`usesCleartextTraffic="true"`
- 回归测试 `test/lan_share_test.dart` 5 条；模拟器上自测通过（自己发给自己，收到「红烧排骨 2」）

## 已发（1.7.29）

1. 设置页拆成二级菜单

- 首页只留统计卡 + 五个入口：外观与列表、烹饪模式、数据与备份、识别、关于
- 每个入口一页，一屏就能看完，不用再上下拉好几屏；入口副标题直接显示当前状态（跟随系统 · 字号 100% · 默认排序 最近更新 / 常亮 · 响铃 / 上次备份时间）
- 从二级页返回时刷新首页统计（那边可能刚导入备份或清空数据）
- 回归测试 `test/settings_nav_test.dart` 3 条

2. 烹饪计时器重做（会烧坏菜的那种问题）

- 多个步骤可以同时计时：炖汤的 40 分钟开着，翻到下一步炒菜再开一个，互不打断
- 切步不再清零计时器：以前 `onPageChanged` 直接把 ticker 和剩余秒数清掉，汤炖着看一眼下一步就断了
- 剩余时间改成按「截止时间戳」现算：以前每秒减一，锁屏/挂起回来就漂；现在漏掉多少次 tick 都还是准的
- 别的步骤还在计时时，顶部出现「第 N 步 04:12」小条，点一下直接跳过去
- 暂停显示「已暂停」，继续从剩下的秒数重新起算，暂停那段不算进倒计时
- 到点提醒分两路：前台响铃/震动 + 底部提示（可点「去看看」跳到那一步）；切后台或锁屏交给系统闹钟 + 通知（`TimerAlarm.kt`，Android 13+ 首次计时申请通知权限），回到前台立刻撤掉，不会响两次
- 后台通知跟着设置走：新增「到点系统通知」开关；关了提示音和震动时发静音通知
- 纯逻辑抽成 `core/cook_timer.dart`，回归测试 `test/cook_timer_test.dart` 8 条

## 暂缓

### Windows 版跟上 1.7.x

- 现在停在 1.0.x，缺 OCR、配图、份量换算等全部新功能
- 2026-11-28 用户明确说先不做；等他主动提再动，汇报时也不要追问这件事

## 待定

### 1. 配图裁切的边界情况

- 一屏两张图时自动候选会选错
- 文字中间的大段空白可能被误判成图片
- 拿到更多真实样本后再调规则

## 不做

- **应用内下载安装**：要处理 FileProvider、安装权限、断点续传，不值当

## 备注

- 配图裁切依赖 OCR 落盘数据积累
