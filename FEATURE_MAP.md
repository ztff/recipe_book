# 功能测绘：现状与还能加什么

> 基线：2026-12-24，版本 `1.9.151+2220`。
> 依据：通读 `lib/`（127 个 Dart 文件，32,988 行）、Android 原生层（5 个 Kotlin 文件）与 `test/`（175 个测试文件，1016 条测试）。
> 原 1.7.28 版测绘中的缺口已随 1.7.29～1.9.150 大部分落地；本文按当前代码重新盘点，旧条目逐项对照见第四节。

---

## 一、现在有什么

按「用户要完成的一件事」排，不按代码目录排。

| 场景 | 已具备的能力 | 主要位置 |
| --- | --- | --- |
| 记一道菜 | 名称/描述/菜系/口味/难度/时长/份量（1～20 人）、封面（拍照/相册/16:9 框选/移除）、食材分组+数量单位、步骤（文字+配图+计时，配图支持 GIF / 动态 WebP 原样保存；动图可换图/移除、不裁剪）、小贴士、标签；未保存返回拦截；编辑页支持撤销导入草稿 | `recipe_edit_page.dart`、`recipe_edit_widgets.dart`、`step_crop_page.dart`、`step_crop_review_page.dart` |
| 从链接导入 | 下厨房、懒饭、豆果美食、美食杰、日日煮、小红书六家；粘贴链接/整段分享文案；Android 系统分享进入；下厨房人机验证走内置 WebView；小红书图文笔记优先解析正文、不完整时对前 12 张图做本地 OCR；视频笔记只导入标题/正文/封面；`#小程序://…` 给独立提示 | `core/link_recipe.dart`、`core/link_fetch.dart`、`core/link_guards.dart`、`core/xiaohongshu_ocr.dart`、`link_import_dialog.dart`、`link_verify_page.dart`、`xiaohongshu_import_page.dart` |
| 从图片导入 | 拍照/相册选图；Android 本地 PP-OCRv4 离线识别（长图分片）；解析菜谱草稿（用料/步骤/时长/份量/封面位置）；步骤图自动裁切与复核；低置信标记；识别规则可维护、可重新套用；识别留档 200 份、可导出最近一份 | `core/ocr.dart`、`core/screenshot_parser*.dart`、`core/image_stats.dart`、`recognition_settings_page.dart`、`ingredient_rules_page.dart` |
| 找一道菜 | 搜菜名/拼音首字母/标签/用料名；按菜系、用时（≤15/30/60/120 分）、标签、收藏、想做、一个月没做（从没做过或满 30 个自然日）筛选；排序：最近更新/最久没做/做得多/用时短/评分高/名称；默认排序记忆；首页「今天吃什么」今日卡；长按卡片可开始做、加清单、删除 | `recipe_list_page.dart`、`today_pick.dart`、`db.dart` 的 `ingredientSearchIndex()` / `allTags()` |
| 看一道菜 | 大图封面、份量实时换算（食材数量随 1～20 人缩放）、步骤图点开看大图、整行左滑给步骤打勾/取消、全部打勾后可结算评分并记入做菜记录、最近做菜记录、封面缺失时提示补图；收藏 / 想做两个独立标记，详情页胶囊点按即时切换；可发给附近设备 | `recipe_detail_page.dart`、`recipe_detail_sections.dart`、`step_swipe_toggle.dart`、`lan_share_sheet.dart` |
| 做一道菜 | 大字一屏一步、进度条、每步独立计时与多步并行计时、按截止时间计算剩余（不累计 tick 误差）、锁屏/后台系统闹钟通知、到点响铃/震动、屏幕常亮、食材抽屉（可调份量）、键盘快捷键、完成后评分+备注、空步骤保护 | `cook_mode_page.dart`、`core/cook_timer.dart`、`core/cook_notify.dart` |
| 选菜与随机推荐 | 「选菜」页按最近/常做/高分排序；支持统一按 N 人份或逐道调份量；「今天吃什么」按多久没做/评分/荤素配比/菜系去重加权随机挑菜，可直接生成或追加采购清单 | `pick_tab_page.dart`、`random_pick_sheet.dart`、`core/random_pick.dart` |
| 买菜 | 选多道菜生成清单，按各自份量缩放并合并同名同单位食材；勾选已买、记录已买数量；手动添加/修改/删除单项；按主料/辅料/调料/其他分组；整单清空；替换整单/删除单项可用撤销恢复已买状态 | `shopping_page.dart`、`shopping_plan.dart`、`shopping_flow.dart`、`data/db_shopping.dart` |
| 复盘 | 统计页 2×3 矩阵：菜谱数、做过次数、做过的天、平均分、最常做、最近做；菜系构成条；一句白话总结；零记录空态引导 | `stats_page.dart` |
| 分享与接收 | Android 系统分享文本（含链接）进入应用；局域网发送整道菜（含封面/步骤图/用料/步骤/荤素）；接收端默认关闭，打开后每条必须用户确认（显示发送方、菜名、用料数、步骤数、图片数），同一时刻只处理一条，请求体上限 8MB、图片最多 20 张；单条菜谱可复制纯文本（含用料/步骤/小贴士，按详情页当前份量换算）或 Android 系统分享纯文本到其他应用 | `core/share_intake.dart`、`core/lan_share.dart`、`core/recipe_share_text.dart`、`core/system_share.dart`、`data/lan_payload.dart`、`lan_share_sheet.dart` |
| 数据与备份 | 每 7 天自动备份到 `Download/recipe_book_backup`，固定保留最近 10 份、超出自动删最旧（`keep = 10`）；手动导出整库 zip（走系统保存对话框）；导入备份支持直接选 Download 里的自动备份恢复点或从文件管理器选文件（临时目录替换+失败回滚、缺图提示、导入不重灌内置规则；恢复点先复制到应用缓存再导入，原备份不动）；恢复 8 道示例菜；清空全部数据；启动后台清理孤儿图；图片占用统计与手动清理（引用集为空时只清临时文件）；缺失封面清单/封面体检 | `core/backup.dart`、`data/backup.dart`、`data/image_store.dart`、`core/image_migrate.dart`、`data_settings_page.dart`、`image_storage_page.dart`、`backup_points_page.dart`、`cover_check_page.dart`、`missing_covers_page.dart`、`BackupSaver.kt` |
| 外观与交互 | 跟随系统/浅色/深色；主题色（含跟随壁纸取色）；App 字号 85%～135% 且取 App 与系统较大生效值；纯黑背景、半透明毛玻璃/模糊强度/液态玻璃、减少视觉效果、悬浮底栏/操作条、顶部吸顶；底部导航顺序可调；135% 字号巡检体系 | `appearance_settings_page.dart`、`nav_order_settings_page.dart`、`core/design_tokens.dart`、`tool/sweep-135.ps1` |
| 烹饪设置 | 保持屏幕常亮、计时提示音、计时震动、到点系统通知分别开关 | `cook_settings_page.dart`、`cook_notify.dart` |
| 多端 | 同一套 Flutter 代码构建 Android 与 Windows 桌面；Releases 同时提供 3 个 ABI APK 和 `recipe-book-windows-x64.zip`。Android 独有：本地 OCR、到点系统通知、系统分享入口、内置 WebView 验证、图片重编码；Windows 无 OCR/系统通知，步骤图按原文件复制 | `lib/`、`android/app/src/main/kotlin/`、`windows/` |

一句话概括现状：**录入（含链接/图片导入）、找菜、做菜、选菜、采购、备份、外观这条主线已完整；剩余缺口集中在计划、单条菜谱竖版图卡与重复菜谱整理。**

---

## 二、当前缺口与机会

工作量：S ≈ 半天内、M ≈ 一两天、L ≈ 三天以上（含测试）。

### A 档：改动小、直接补体验

1. **收藏 / 想做** ✅ 已完成（未发版）
   - 落地：`recipes` 新增 `favorite` / `want_to_cook`（schema v5，老库与旧备份自动补列）；列表筛选行新增「收藏」「想做」两枚胶囊，与菜系/用时/标签叠加过滤；详情页元信息行新增两枚 `AppFilterChip`，点按即时切换并落库；卡片元信息随带「收藏」「想做」字样；切换不更新 `updated_at`，不改变列表排序。

2. **按「多久没做」筛选 / 排序** ✅ 已完成（未发版）
   - 落地：列表筛选行新增「一个月没做」胶囊，按自然日判定，从没做过的也算，和菜系/用时/标签/收藏/想做叠加过滤，选中时今日卡让位；排序菜单新增「最久没做」，从没做过排最前，其余按上次做的时间从旧到新，并列按 id 兜底；复用 `lastCookedAt`，不改表结构，schema 仍为 v5；新增 `test/long_unmade_filter_test.dart` 4 条。

3. **备份目录恢复点直接选** ✅ 已完成（未发版）
   - 落地：`从备份导入` 先进入 `backup_points_page.dart`，可点选 `Download/recipe_book_backup` 里的自动备份（按时间倒序显示日期与大小），或选择「其他文件」走原系统文件选择器。选自动备份后先弹确认，再通过 `yg/backup.open` 复制到应用缓存并复用 `importBackup` 覆盖导入，导入完删除缓存副本、不动原备份。

4. **单条菜谱对外分享** 🟡 纯文本已完成（未发版）
   - 落地：`core/recipe_share_text.dart` 把菜谱排为纯文本（按详情页当前份量换算用料，按主料→辅料→调料→自定义组归拢，编号步骤保留多行缩进，带简介与小贴士，不带 id/图片路径/本机状态）；详情页「更多」新增「复制菜谱文本」（全平台）与「分享到其他应用」（仅 Android，经 `yg/share` 的 `shareText` 调起系统分享面板；Windows 不显示）；新增 `test/recipe_text_share_test.dart` 6 条；Android 16 模拟器实测系统分享面板正常打开并显示纯文本预览（`build/share_chooser.png`）。
   - 剩余：竖版图卡（M 档，本次不做）。

5. **图片占用统计与清理入口** ✅ 已完成（未发版）
   - 落地：`data/image_store.dart` 新增 `ImageStorageStats` / `scanImageStorage`，扫描 `images/` 统计总大小与文件数，拆分为被菜谱引用、孤儿图（未被引用）、临时残留；引用集为空时正常图计入受保护、不计可清理。新增 `features/settings/image_storage_page.dart` 展示占用明细与清理按钮，确认后复用 `runOrphanCleanup(force: true)`，保留「引用集为空只清临时文件、不删正常图」保护；数据与备份页新增「图片占用与清理」入口，行内摘要显示总大小与可清理数量；新增 `test/image_storage_page_test.dart` 7 条。

### B 档：需要动数据或交互

6. **重复菜谱查重 / 合并**
   - 现状：同一道菜导入两次就是两条，没有按名称/用料相似度提示或合并入口。
   - 工作量：M（保存前提示相似；合并需处理用料、步骤、做菜记录和图片清理）。

7. **周菜单 / 用餐计划**
   - 现状：有「今天吃什么」随机推荐，但没有按日期排菜单、没有计划表，也不能从计划一键生成采购清单。
   - 工作量：L（新表 + 页面 + 与采购清单联动）。

### C 档：体验优化，可做可不做

- 搜索无历史/联想；要点进菜谱详情才能看完整内容。
- 统计只有摘要矩阵与菜系构成条，没有按月趋势、评分分布等图表；最常做/最近做不能点进菜谱。
- 设置字号只有滑块，没有「小/标准/大」快捷档。
- 列表无多选批量删除/批量打标签。
- OCR、到点系统通知、系统分享、内置 WebView 验证仅 Android；Windows 版能力仍少于 Android。

### D 档：不建议做

- **云同步 / 多账号**：产品定位是本地优先，加同步等于重做账号体系与冲突处理。
- **营养与热量估算**：食材只存名称与数量，没有可靠换算库，算出来是假精确。
- **应用内下载安装**：沿用现结论，更新仍是交给系统浏览器打开 Releases 页。
- **社交/评论/菜谱广场**：与本地优先定位冲突。

---

## 三、建议的推进顺序

1. **先做小补齐**：多久没做筛选/排序、单条菜谱纯文本分享与图片占用统计清理已做（未发版）；剩竖版图卡（M 档）。
2. **再做库整理**：重复菜谱查重；自动备份保留策略已定（最近 10 份）。
3. **最后做计划能力**：周菜单/用餐计划与采购清单联动，属于 L 档，先确认是否真的会用。

---

## 四、1.7.28 旧缺口对照

| 旧编号 | 旧问题 | 当前状态 | 依据 |
| --- | --- | --- | --- |
| A1 | 搜用料搜不到 | ✅ 已支持 | `recipe_list_page.dart` `_filter` 匹配 `_ingredientIndex`；`db.ingredientSearchIndex()` |
| A2 | 标签能打不能筛 | ✅ 已支持 | 列表搜索框右侧漏斗打开标签表，选中标签生成胶囊 |
| A3 | 重新生成清单丢已买状态 | ✅ 已支持 | `db_shopping.replaceShopping` 按名称+单位保留 `checked` / `boughtQty` |
| A4 | 清单不能手动增删改 | ✅ 已支持 | `addShoppingItem` / `updateShoppingItem` / `deleteShoppingItem` + 页面「添加/改数量/删除」 |
| A5 | 清单没有分组 | ✅ 已支持 | 清单按主料/辅料/调料/其他分组展示，组内按名称排序 |
| A6 | 统计页记录点不动 | ⚪ 形态已变 | 统计页改为 2×3 摘要矩阵 + 菜系构成条，不再展示可点击的「最常做/最近记录」列表 |
| B1 | 计时器锁屏不准、切步就断 | ✅ 已支持 | `CookTimerSet` 每步独立计时 + 截止时间戳 + 后台系统闹钟通知 |
| B2 | 收藏 / 想做 | ✅ 已做（未发版） | `recipes.favorite` / `recipes.want_to_cook` + 列表筛选 + 详情页切换 |
| B3 | 多久没做筛选 | ✅ 已做（未发版） | 列表新增「一个月没做」筛选胶囊与「最久没做」排序，复用 `lastCookedAt` |
| B4 | 单条菜谱分享 | ✅ 纯文本已做（未发版） | 复制菜谱纯文本全平台可用，Android 可调系统分享面板；竖版图卡未做 |
| B5 | 清单按人数算 | ✅ 已支持 | 选菜页按人数或逐道调份量，`shopping_plan.dart` 按份量缩放后再合并 |
| B6 | 备份恢复点列表 | ✅ 已做（未发版） | `从备份导入` 可选 Download 内自动备份直接恢复，或仍走文件选择器；原备份保留，缓存副本导入后删除 |
| B7 | 重复菜谱查重 | ❌ 未做 | 无查重/合并入口 |
| B8 | 周菜单 / 今天吃什么 | 🟡 部分 | 「今天吃什么」随机推荐已做；周菜单/计划未做 |

---

## 五、仍需拍板的事

1. 单条菜谱对外分享的竖版图卡要不要做、需要什么版式？
2. 自动备份是保留固定几份，还是继续全部保留并在设置页展示占用？
3. 是否需要周菜单/计划功能，还是「今天吃什么」随机推荐已经够用？