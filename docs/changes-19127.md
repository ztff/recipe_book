# 1.9.127 改动清单（工作区未提交）

版本 `1.9.127+202`。35 个文件改动 + 2 个新测试文件，`+1187 / −159`。
测试基线 821 → **836 绿**；`flutter analyze lib test` 干净。

这份文件只为"过一眼"用：每个文件改了什么、为什么改、怎么验。判据与账在
`docs/ui-issues-ledger.md`（§17 三批 14 条 / §18 浅色巡检），口径在
`docs/ui-framework.md`，工具链在 `docs/135-check.md`。

## 一、批一：一致性收口（A 组）

来源：全仓机械扫描（grep 圆角 / 间隙 / 颜色 / 字号字面量）。目标是"值是对的但没走 token"。

| 文件 | 改了什么 | 为什么 | 怎么验 |
| --- | --- | --- | --- |
| `lib/core/design_tokens.dart` | 新增 `AppRadius.small = 8` | 此前 `circular(7)` / `circular(8)` 散在十处，说明"小件"本来就是独立一档 | `test/ui_19127_radius_test.dart` |
| `lib/features/shopping/pick_tab_page.dart` | 选菜网格卡 14 → `AppRadius.card`(20) | 网格卡与列表卡同一比例，批里唯一看得出变化的一处 | 巡检 `12-选菜` |
| `lib/features/shopping/random_pick_sheet.dart` | 缩略图 10 → `control`(12)；荤素签 4 → `pill` | 收回档位 | 巡检 `12b-今天吃什么` |
| `lib/features/recipes/recipe_edit_page.dart` | 警示按钮与配图 10 → `control`；删外层「总用时（分钟）」标签 | 圆角收档；「总用时 / 30 分钟」两层说同一件事（§7.13） | 巡检 `11-编辑菜谱` |
| `lib/features/recipes/recipe_detail_page.dart` | 48 圆钮 24 → `pill` | 48 边长上两者等效，统一来源 | 巡检 `10-详情` |
| `lib/widgets/photo_viewer.dart` | 关闭钮同上 | 同上 | 看图页手工验 |
| `lib/features/recipes/lan_share_sheet.dart`、`recipe_detail_sections.dart`、`recipe_edit_widgets.dart`、`cook_mode_page.dart`、`step_crop_review_page.dart`、`lib/widgets/app_selects.dart`、`lib/features/settings/about_settings_page.dart`、`lib/features/shopping/shopping_page.dart` | 11 处写死 12 / 16 / 20 → token（值未变） | 留着"值对但不跟"等于给下次改圆角埋漏改点 | 视觉零差异；`ui_19127_radius_test` 兜底 |
| `lib/features/recipes/step_crop_page.dart` | 给 `circular(2)` 补一行注释：这是图形细节不是圆角档 | 免得下一轮又当漏改来"修" | 注释 |

**刻意保留、不进档**：采购清单勾选框 `circular(4)`（方形才看得出"勾完"）、进度条与
10×10 裁切角标 `circular(2)`。三条都在源码写了理由，测试白名单只放 4 和 2。

## 二、批二：视觉六条（B 组）

| 文件 | 改了什么 | 为什么 | 怎么验 |
| --- | --- | --- | --- |
| `lib/widgets/app_controls.dart` | `AppEdgeFade.defaultWidth = 40` 提成静态常量，注释写明"横向列表尾内边距必须大于它" | 首页标签行末尾被渐隐带吃掉半个字 | 见下一行 |
| `lib/features/recipes/recipe_list_page.dart` | 标签行尾 padding → `AppEdgeFade.defaultWidth + 8`（48） | 同上 | 巡检 `00-首页` 滑到最右 |
| `lib/features/recipes/recipe_detail_page.dart` | ① 撤销 1.9.60「照片态顶栏常显」，三态统一"正文标题滚出去再补"，`fadeStart = 96 + cover`；② 顶栏四颗收三颗，分享 / 删除并进「更多」（`kDetailActionShare` / `kDetailActionDelete`），标题宽 175 → 231dp | 135% 下顶栏右侧三颗钮把标题挤成 `回锅肉美味…`；删除又是最右一颗最容易擦到 | 巡检 `10-详情`；交互手工验（见第四节） |
| `lib/features/settings/cook_settings_page.dart` | 新增 `_WhenItWorksCard`（三句从 `_syncWakelock` / `_onTimerDone` / `_scheduleBackgroundAlarms` 的真实分支抄） | 四个开关"各自管什么时候"没人说得清 | 巡检 `03-烹饪模式` |
| `lib/features/settings/cover_check_page.dart` | 通过态由居中死页改 `ListView`：勾环 + `_RulesCard` + `cover-check-again` | 死页没有任何出口，看完还得按返回 | 巡检 `06-封面体检` |
| `lib/features/settings/appearance_settings_page.dart` | 模糊强度三态副标题 | 见第四节 C4 | 巡检 `02-外观与列表` |

**撤销的三条**（记录在 ledger §17，不改代码）：A3 卡片间距（实测统一 12）、
A4 行线两种画法（判据成立，改为框架指引）、B3 浮起操作条压正文（滚到底有留白）。

## 三、批三：C 组规范

| 项 | 落点 | 说明 |
| --- | --- | --- |
| C2 危险红登记 | 清空数据卡、确认框红钮、删除菜单项 | 判据"按下去回不来"，三处 |
| C3 虚线框登记 | 只许 `stats/stats_page.dart` 一处 | 尺寸 2dp 线 / dash 6 / gap 5 |
| C4 模糊强度三态副标题 | `appearance_settings_page.dart` | 可用 / 被"减少视觉效果"压住 / 毛玻璃没开 |
| C1 **改向** | 荤素主食三签 | 不统一成墨色，保留三色并登记进框架 §3 |
| 守护 | `test/ui_19127_c_group_test.dart`（新，7 条） | 钉住以上四条 |

## 四、浅色巡检收尾（§18）

| 文件 | 改了什么 | 为什么 | 怎么验 |
| --- | --- | --- | --- |
| `third_party/.../m3e_switch_theme.dart` | `trackColor` 开态按 `scheme.brightness` 分档（浅色 `onSurfaceVariant`，深色 `primaryContainer`）；`thumbColor` 浅色交互态改 `onSurface` | 浅色下 `primaryContainer` 就是墨 `#241A13`，一屏 9 个近纯黑胶囊对纸面 15:1，深色同档只有 2.3:1，差 6.6 倍 | `test/ui_batch2_test.dart` U06 两条 widget + 一条对比度比值 |
| `lib/features/settings/nav_order_settings_page.dart` | 灰态按钮文案「已经是默认顺序」（不带清单）+ 打勾图标 | C4 全仓反扫 19 处禁用态，只剩这一处变灰不解释 | `test/nav_and_kind_test.dart` 两条 |
| `tool/sweep-135.ps1` | 见第五节 | 工具链 | 两轮全量实跑 |
| `test/ui_batch2_test.dart` | `host()` 加 `brightness` 参数（默认 dark）；U06 拆两条 | 支撑上表第一行 | 自身即测试 |
| `test/nav_and_kind_test.dart` | 原"按钮写法与默认一致"拆两条 | 支撑禁用文案 | 自身即测试 |

**证伪的六条**（都不改代码）：顶栏三颗钮颜色不一致（三区亮度 max 全 255）、
编辑页封面圆角丢失（反推 r≈13dp 就是 `control`）、设置页行间有线（像素级无线）、
清空数据粉底过跳（C2 既定）、开关关态只剩形状（放大 4 倍看见 2dp 描边一直在）、
全量不含 Stage 5（日志尾巴明写 `共 19 页`）。

## 五、工具链（`tool/sweep-135.ps1`）

| 改动 | 为什么 | 怎么验 |
| --- | --- | --- |
| 新增 `-Theme dark\|light` + `Set-ThemeMode` | 以前每轮浅色都要人工点一下，导致 1.9.119 之后连续两轮只拍深色 | `1211-2143-light\` 19 页 |
| `-Theme` 对两档都显式切（原来 `dark` 只是"不切"） | 上一轮留在浅色时，下一轮会把浅色图当深色图拍下来 | 本轮 `-Theme dark` |
| 新增 `Wait-AnyDesc` | 排序页按钮两种文案，精确前缀等会卡死 | Stage 1 实跑 |
| `Start-App` 每轮先查前台包名 | 退过头会一路按回退进别的 App（这次进了 Google 搜索），整轮停在 18 页 | 修复后 19 页一次齐 |
| `Set-ThemeMode` 进设置页先滑回顶部 | 设置页保留上次滚动位置，`外观与列表` 在屏外等不到 | 同上 |
| 默认输出目录按 `-light` 加后缀 | 深色那轮不被覆盖 | 目录名 |
| 第 16 页选图不再写死 `-Index 0`，改为数出图库张数逐张试 | 图库顺序会变，首图不再是菜谱长截图；写死就整页拍不到（深色轮连挂两轮） | `-Stage 4` 一次出 `16-检查配图` |
| 选图后同时盯「检查配图」和「识别到的原始文字」 | 认不出的图 OCR 完弹的是预览层（`复制全部 / 关闭`），不是回编辑页；不关它后面所有点击都落空 | 日志里可见"只认到原文，关掉换下一张"后落到第 3 张成功 |

## 六、没动的

- `android/local.properties.bak-1206`：刻意不提交的工作副本备份。
- `D:\Documents\DoubaoWork\ZX\全盘软件清单.xlsx`：你自己维护。
- 版本号停在 `1.9.127+202`，未发布不递增。
- 没有 commit / push。

## 七、验证方式一览

```powershell
flutter analyze lib test          # 干净
flutter test                      # 836 绿
pwsh -NoProfile -File .\tool\sweep-135.ps1 -Seed -Theme light   # 19 页 + 总览
pwsh -NoProfile -File .\tool\sweep-135.ps1 -Seed -Theme dark    # 19 页 + 总览
```

巡检目录：`D:\toolchains\sweep135\1211-2122-light\`（改前）、`1211-2143-light\`（开关开态前）、
`1211-2213-light\`（禁用文案第一版，含截断）、`1211-2223-light\`、`1211-2233-light\`（浅色 19 页实时基线）。
深色：`1211-2101\`（C 组后旧基线）、**`1211-2246\`（本轮 19 页 + 总览，由浅色切回深色拍得，
证明 `-Theme dark` 现在真的会切）**。

## 八、A2 间隙口径（§19）

批复为"乙：6 立档、10 全收"，只动那 22 个说不出理由的 10。

- `lib/core/design_tokens.dart` — 新增 `AppSpace.pair = 6`，注释写明 4 和 8 为什么都不行
- 15 个文件、60 处：38 处 `6` → `AppSpace.pair`；10 全部收到档位
  （竖直 12 → `md`、横向 8 → `pair`、网格 2 → `md`）
- `main.dart` / `nav_order_settings_page.dart` / `shopping_actions.dart` — 补 `design_tokens` import
- 顺手 5 处档外值：详情页 14 → `md`、编辑页 22 ×2 → `xl`、选菜空态 18 → `lg`、启动失败页 40 → `xxl`
- `test/ui_19127_space_test.dart` — 新增 2 条（间隙只许档位值或 `AppSpace`；`pair` 必须等于 6）
- 文档：`ui-framework.md §1`、`CHANGELOG.md` 第 20 条、`ui-issues-ledger.md §19`

`EdgeInsets` 的 32 处 6 / 10 **故意不动**——那是控件自己的脚垫，不是"两个元素隔多远"。
验证目录：`1211-A2-light\`（19 页 + 总览，一次跑齐）。

## 九、A3 批一：三个主 tab 的左缘（§20）

A2 只处理"元素之间的间隙"，`EdgeInsets` 被框架 §1 排除在外。A3 接着算这一块。
测绘见 `docs/a3-plan.md`，这一节只记落地。

| 改动 | 原值 | 现 |
| --- | --- | --- |
| `pick_tab_page` 网格页边距 | `12, 2, 12, 20` | `AppSpace.page, 2, AppSpace.page, 20` |
| `_shoppingBanner` | `16, 6, 12, 2` | `20, 6, 20, 2` |
| `_selectedBar` / `peopleBar` / `sortBar` | `12, 6, 12, 0` | `20, 6, 20, 0` |
| `decideBar` | `12, 4, 12, 2` | `20, 4, 20, 2` |
| `tileW` 公式 | `12 * 2` | `AppSpace.page * 2` |
| `ingredient_rules_page` 搜索框 | `12, 8, 12, 0` | `16, 8, 16, 0` |
| `AppSpace.page` 注释 | "别再用 12 或 20"（笔误） | "别再用 12 或 16" |

为什么五条一起改：只把网格收 20、上面几条留 12，不齐只是换了个方向。
底栏那条没动——它在浮起胶囊内部，属操作条，归 A4。（**批二已收**，见第十节第 4 项）

**计划外**：`tileW` 必须同步（不然卡宽算大 16/cols）；「− 1 人份 +」在 320 宽 / 135%
下溢出 5.2px，改成中间 `Expanded + Center + FittedBox` 按需缩放。

**验证**：`analyze` 干净、`test` 840 绿（新 2 条 `ui_a3_gutter_test.dart`）；
装机实拍浅/深×首页/选菜，四张左缘全是 **x=52**（改前选菜 31）。

## 十、A3 批二：十四个二级页也收平（§20）

批一只对齐了三个主 tab，二级页还是 16 —— 从选菜点进详情、从设置点进任一子页，
内容左缘会往回缩 4dp。这一批把 15 个页面 + 4 处漏项一次收平。

| 文件 | 位置 | 原 | 现 |
| --- | --- | --- | --- |
| `recipe_detail_page` | 页级 `fromLTRB` | 16 | `AppSpace.page` |
| `recipe_detail_page` | 底部动作条 `SafeArea.minimum` | `16,8,16,12` | `page,8,page,12` |
| `recipe_detail_page` | `AppFloatingActionBar(insetX: 16)` | 显式 16 | 用默认（`page`） |
| `recipe_edit_page` | 页级 `SliverPadding` + 「步骤」节 `SliverPadding` | 16 | `AppSpace.page` |
| `shopping_page` | `ListView.padding` | 16 | `AppSpace.page` |
| `appearance/cook/data/recognition_settings_page` | `ListView.padding`（同一条文本批量替换） | `16,8,16,32` | `page,8,page,32` |
| `data_settings_page` | 补 `import core/design_tokens.dart` | — | — |
| `ingredient_rules_page` | 列表 / 搜索框（批一的 16 再收一档）/ 标签行 | 16 / 16 / 字面 20 | `AppSpace.page` |
| `cover_check_page` | 空态 `16,40,16,32` + 列表态 `16,8,16,32` | 16 | `AppSpace.page` |
| `missing_covers_page` / `nav_order_settings_page` | 页级 | 16 | `AppSpace.page` |
| `step_crop_review_page` | 顶部说明条 + 列表 | `16,10,16,10` / `16,12,16,24` | `AppSpace.page` |
| `pick_tab_page` | 底栏通栏纸条 | `16,8,12,8` | `page,8,page,8` |

**结构修**：`detailSectionTitle` 在 320 宽 / 135% 下溢出 2.0px（`ui_stress_test` 抓住）。
标题原来定宽、中间靠 `Spacer` 顶开，空间不够只能溢出 → 标题 + hint 包 `Expanded`、
标题再 `Flexible` + 单行省略，去掉 `Spacer`。定位手法记在 `a3-plan.md`
（临时 `zz_probe_test` hook `FlutterError.onError` 打出出错的文件行列）。

**四处漏项是拍出来的，不是读出来的**：首轮 15 页实拍里 `16-检查配图` 左缘 x=42（16dp），
顺着查又找到编辑页「步骤」节（在首屏外）、详情页底部动作条、选菜底栏纸条。
`pick_tab_page` 底栏这条原记在 A4，这次一并收掉。

**没动的**：卡片内部的 16/20（`AppCard` children 的脚垫）、`shopping_page` 浮起底栏纸条内部、
详情页「换一张封面」胶囊内 padding、编辑页 OCR 进度条卡内、`cook_mode_page` 的全屏计时芯片条、
`step_crop_page` 全屏裁切页的提示条 —— 全属控件内部或全屏工具页，框架 §1 的边界不破。

**验证**：`analyze` 干净、`test` **841 绿**、`ui_a3_gutter_test` 扩到 3 条；出新包装机后
浅深各 19 页实拍（`1212-A3c-light` / `1212-A3c-dark`），像素扫描 15 页 x=52（19.8dp）。

## 十一、A4：卡片内边立档（`AppSpace.card`）

A3 收完页级 20 之后，`EdgeInsets` 里剩下的按框架 §1 属"控件自己的脚垫"。
测绘见 `docs/a4-plan.md`，这一节只记落地（用户选甲：只立档，不改值）。

| 改动 | 位置 |
| --- | --- |
| `AppSpace.card = 16` 立档 | `lib/core/design_tokens.dart`（含为什么不等于 `page`、两处例外） |
| 裸 `16` → `AppSpace.card` ×15 | `about`×2、`appearance`×6、`cook_settings`×1、`cover_check`×3（含一处 `symmetric`）、`missing_covers`×1、`recognition`×1、`today_card`×3 |
| 统计页 24 补注释 | `stats_page.dart` 六格数据卡：`xl` 的理由（135% 下 16 会把数字列挤在一起） |

**没改的**：行垂直节奏（14/12/10）、按钮内边（9/8/6 与 6 处左右不等）、
缩略图小卡的 12 —— 前两组还缺判据，第三组是语义正确。

**验证**：`analyze` 干净、`flutter test` **842 绿**（新 1 条 `ui_a4_card_test.dart`：
卡内边只许 16/24/12，16 必须走 token，24 只许统计页）；出新包装机后浅深各 19 页实拍
（`1212-A4-light` / `1212-A4-dark`），与 A3c 逐页像素扫描比对——卡左缘与卡内距应逐页不变。
- 实拍差分：浅深各 19 页与 `1212-A3c-*` 逐页比像素（跳过状态栏、步长 4、阈值 12），
  **18 页 0.000% 差异**，唯 `12b-今天吃什么` 1.05% / 1.21%——那是弹层里
  "随机推荐"抽到的菜不同，数据差异不是布局差异。

## 十二、A4 第二 + 三组：卡里的节奏和卡内行左缘（§21）

用户批复"做甲和乙"，接着上一节往里走一层。

**判据**（写进 `AppSpace.cardY` 注释）：相邻两行说的是同一件事吗——是则 `pair` 6
（「主题模式」和它的三选一、「字号」和它的滑块），不是则 `md` 12（三选一和「主题色」）；
卡顶卡底 `cardY` 14。左脚这只的旧值是 10 / 6 / 12 / 4 / 10 / 4，六种、零注释。

| 改动 | 位置 | 值 |
| --- | --- | --- |
| `AppSpace.cardY = 14` 立档 | `design_tokens.dart` | 说明"为什么比 card 少 2"以及"它只管卡边到第一行" |
| 七段一起收 | `appearance_settings_page.dart` | 见上一节表格；分段控件 `12,8,12,4` → `12,0,12,12` |
| 卡顶 14 收进 token | `about` / `cook_settings` / `cover_check`×2 / `appearance` | 5 处 |
| 卡内行左右 16 | `shopping_page` 350 / 413 / 452 | 12/8 → 16/16，452 行首的 `SizedBox(4)` 删掉 |
| 步骤卡左缘 | `recipe_edit_widgets` 287 | 左 12→16，右 8 保留 |

**没改的**：`app_selects` 51 `14,6,8,6`（右给箭头）、`cook_mode_page` 108 `20,0,12,8`
（弹层标题行给 dense 按钮）、`recipe_list_page` 707（渐隐带盖滚动条）——三处都写进了注释，
不是漏改。

**测试**：新增 `test/ui_a4_rhythm_test.dart` 3 条（token 值锁 / 外观页卡内垂直四档 /
shopping 与编辑页禁裸 12）。第一次跑抓到一个坑：token 展开顺序，
`AppSpace.card` 先替换会把 `AppSpace.cardY` 吃成 `16Y`，断言里长名排前面。
`flutter test` **845 绿**，`analyze` 干净。
出包 210.6s / 32.3MB，浅深各 19 页实拍在 `1212-A4b-light` / `1212-A4b-dark`。

**实拍差分**（与 A4 甲基线逐页比，跳过 y<130、步长 4、阈值 12）：

| 页 | 浅 | 深 | 说明 |
| --- | --- | --- | --- |
| `02-外观与列表` | 6.03% | 5.80% | 七段全改，变化都在这一张卡里 |
| `13-采购清单` | 4.14% | 4.13% | 三行左缘 12→16、右缘 8→16 |
| `12b-今天吃什么` | 1.69% | 2.17% | 随机推荐抽到不同的菜（数据差异） |
| 其余 16 页 | 0.000% | 0.000% | 一像素没动 |

**没拍到的一处**：编辑页首屏是菜名/菜系/口味/用时，步骤卡在下方，所以
`11-编辑菜谱` 也是 0.000%——步骤卡那 4dp 左移只有代码与测试锁着，实拍没入镜，
补拍要滚到步骤区，留下一轮。

## 十三、A5：卡片外面的三层间距（§22）

A4 收"卡里面"，这一节收"卡外面"。测绘见 `docs/a5-plan.md`。

前提：`AppCard` 没有默认 margin，卡与卡的距离全由调用点写。于是长出三种值：

| 关系 | 原来 | 现在 |
| --- | --- | --- |
| 卡 ↔ 卡 | 12（数据页 / 关于页 / 复核页）、16（识别页 / 统计页） | `cardGap` 12 |
| 卡 → 大段标题 | 详情页 20（食材 / 小贴士）、32（步骤 / 记录） | `section` 32 |
| 卡 → 灰标签 | 设置主页 24（现算）、外观页 20（裸数） | 新立 `groupTop` 24 |

详情页那两处 20 是 **1.8.90 的漏改**——那条注释写着"模块之间统一 32"，当时
只改了「步骤」和「做过的记录」。补上之后详情页长约 +24dp，是这批唯一看得出变化的。
外观页 20→24 与设置主页对齐；识别页、统计页 16→12。

标签**之下**不归这三档：小标签（11.5）8、大标签（16 号 `titleMedium`）4 ——
写进 `groupTop` 注释。

**测试**：新增 `test/ui_a5_gap_test.dart` 3 条；`flutter test` **848 绿**，`analyze` 干净。
出包 184.9s / 32.3MB，浅深各 19 页实拍在 `1212-A5-light` / `1212-A5-dark`。

**实拍差分**（与 A4b 逐页比，跳过 y<130、步长 4、阈值 12）：

| 页 | 浅 | 深 | 说明 |
| --- | --- | --- | --- |
| `07-识别` | 6.98% | 7.59% | 卡间距 16→12，三处累积上移 12dp |
| `10-详情` | 4.75% | 4.74% | 「食材」前 +12，下面整块下移 |
| `14-统计` | 3.45% | 3.45% | 矩阵卡 → 承诺卡 16→12 |
| `12b-今天吃什么` | 1.12% | 1.63% | 随机推荐抽到不同的菜 |
| 其余 15 页 | 0.000% | 0.000% | 一像素没动 |

**没入镜的一处**：外观页「菜谱列表」那个组标题在首屏之外（首屏拍到「液态玻璃」），
所以 `02-外观与列表` 是 0.000%，20→24 那 4dp 没有实拍。

**不在这一批**：表单字段之间的节奏（编辑页那串输入框 8/12/16）、卡内标题与副标题的 2/4、
弹层内部、卡片圆角与内边的同心关系。

## 十四、A6：编辑页表单字段间距（§23）

十一个字段（封面 / 菜名 / 说明 / 小贴士 / 菜系 / 口味 / 类型 / 难度 / 用时 / 份量 / 标签），
字段之间 16 与 12 混着，**只有中间两个是 12**，没有注释。

- 字段 ↔ 字段 16（`AppSpace.lg`）
- 标签 ↔ 控件 6（`AppSpace.pair`）
- 分组标题（「食材」「步骤」）之上 24（`AppSpace.groupTop`）——它们是带图标的小标题，
  与外观页「菜谱列表」同档，不是详情页那种大段标题（32）

落地：两处 `12 → 16`（唯一看得出的变化，整页 +8dp）、七处裸 `16 → lg`、
两处 `xl → groupTop`。弹层 `_askChoice` 里两处裸值不动。

**测试**：`test/ui_a6_form_test.dart` 2 条；`flutter test` **850 绿**，`analyze` 干净。
出包 209.3s / 32.3MB，浅深各 19 页在 `1212-A6-light` / `1212-A6-dark`。

**补拍两个旧缺口**（前两轮都困在"首屏之外"）：

| 缺口 | 取证 |
| --- | --- |
| A4 乙 步骤卡左缘 | `1212-A6-edit-steps.png`：卡左缘 x=52、序号圆 ~x=94，差 16dp |
| A5 外观页组标题 | `1212-A6-appearance-lower.png`：卡底 → 24 → 标签 → 4 → 卡 |

手法：`uiautomator dump` 拿坐标 → `input tap` 进页 → `input swipe` 滚到位 → `screencap`。
只在深色下拍。

**浅深差分**（对 A5）：`11-编辑菜谱` 11.853% / 11.759%，`12b-今天吃什么`
1.155% / 2.799%（随机挑菜，非本批），其余 17 页含 `02-外观` 全 0.000%。
编辑页那 8dp 全落在首屏，「总用时」顶 y=1752 → 1773。

## 十五、A7：标题 ↔ 副标题、标签 ↔ 说明（§24）

18 处裸 2 / 4 逐个看上下文，是两个语义：**2** = 标题/数值 ↔ 它的副标题（7 处），
**4** = 标签/控件 ↔ 它下面那句完整说明（5 处）。另 3 处属别的语义（弹层正文、
关于页按钮行→段落、外观页组标题→卡），明确不动。

- 立 `AppSpace.titleGap = 2`、`AppSpace.noteGap = 4`，各带一段判据注释
- 12 处裸值收口；值不变，只换名字
- 2 为什么不挤：`Text` 行高 1.3–1.6，行盒比字形高 5–6dp，2 加两侧 leading
  的视觉空隙约 9dp（135% 实测 18px）；给 4 是 12dp、两行各说各话，
  给 0 则行盒重叠

**测试**：`test/ui_a7_text_gap_test.dart` 4 条；`flutter test` **854 绿**，
`analyze` 干净。出包 198s / 32.3MB。

**浅深差分**（对 A6）：`14-统计` 4.740% / 4.740%（§25 的改动），其余 17 页含
`01-设置`、`11-编辑菜谱`、`13-采购清单` 全 0.000%，`12b` 0.797% / 2.814%（随机页）。
两个承载 `titleGap` 的页面都是 0.000%，正好证明这一批只换了名字。

## 十六、统计页矩阵卡 ↔ 引导卡 12 → 24（§25）

A5 判成"卡与卡"，实拍是错的：矩阵卡给结果、虚线卡给下一步，两件事。
12 让虚线框贴着矩阵卡下沿（33px ≈ 12.6dp），看着像同一张卡的一部分。
改 24（`AppSpace.xl`），不取 32——这张引导卡外面没有组标题缓冲，
给满 32 会空出一片纸。

**实拍**：`14-统计` 4.740% / 4.740%（浅深同值），整页下移 21px（8dp）；这是本批
唯一看得出的变化。深色 `1212-A7-dark/14-统计.png`：矩阵卡底到虚线框上沿约 20dp，
两张卡现在读得出是两件事，不再是同一张卡的两截。

## 十七、A8 甲：用料行三个槽的横向内边（§26）

编辑页用料行四段的文字内边原来是 8 / 16 / 12 三个数（签 8、输入框 16 是 M3E 默认、
单位盒 12 手写）。135% 下「200」「克」比上面的「细面条」缩进 4dp，像窄了一截。

判据：输入类槽统一 16，chip 保持 8。

- `recipe_edit_widgets.dart`：单位盒 `horizontal: 12` → `AppSpace.lg`
- `recipe_detail_sections.dart`：用料行名称↔用量、步骤编号↔正文两处裸 12 → `md`
- 四个宽度魔数（58/96/86/150）补注释

实拍：单位盒里那个字 x=252 → 262（+10px = +4dp），框位置不变。

## 十八、A8 乙：字阶测绘（§27）

`AppType` 七档用量：caption 58、label 32、title 16、body 10、display 2、timer 1、
cardTitle 1；`textTheme.*` 37 处。M3E 基线十五档用探针打出真实字号做对照。

只有一处真问题：烹饪模式用料行的菜名裸 `Text` 继承 bodyLarge(16)、右边用量
bodyMedium(14)，同一行两种字号且靠继承。已改成两边显式 14。

另两条只记不改：`caption` 13 是自造档却是用量第一（13 是中文舒服位）；
`cardTitle` 一处且等于 `titleMedium`（注释写明可删条件）。

**差分**：A7 → A8，浅深各 19 页，18 页 0.000%，只有 `12b-今天吃什么`（随机页）
深 1.088% / 浅 1.827%。甲在编辑页首屏之外、乙在烹饪模式食材面板里，两处都拍不到，
所以各自手工补拍取证（见 §26 / §27）。

## 十九、A8 续 · 甲：回锅肉「食材 0 种」查清（§28）

上一节末尾那条"残行"判断是错的。真机启动清理返回 0 行，翻 OCR 留档
（`ocr_20261210_144430.json`，源图 `A5-纯文字-回锅肉.png`）确认：那张图上
只有标题、副标题和 8 个步骤，**没有食材段**。所以「食材 0 种」是如实反映。

代码层补防御：`AppDb.purgeNamelessIngredients()` 启动时清 `name.trim()` 为空的
用料行。判空放 Dart 里——SQLite 的 `trim()` 不认全角空格。

## 二十、A8 续 · 乙：烹饪模式用料行 14 → 15（§29）

上一版统一到 14 的结论推翻，两边都改成 `AppType.body`（15），与详情页一致。
实拍「细面条」墨迹 139px → 148px，行盒 92px → 95px。

## 二十一、巡检补页：烹饪食材面板（§32）

A8 乙改的那一行落在食材面板里，而 10b 拍的是步骤正文——两轮差分 0.000%
不是没改对，是没拍到。这一节把盲区补进脚本。

**脚本**（`tool/sweep-135.ps1`，`-Stage 2` 里 10b 之后）：

| 步骤 | 动作 | 失败时 |
| --- | --- | --- |
| 1 | dump 找「看食材」 | 没有 → 打印「没有食材，跳过 10c」，整段继续 |
| 2 | 点开，以「关闭」前缀等面板 | 超时即 throw（面板真的没起来，值得失败） |
| 3 | 拍 `10c-烹饪食材面板` | — |
| 4 | `keyevent 4` 关面板，等「退出烹饪」 | 等不到再按一次；**最多两次** |

两个细节是踩过的：等面板不能用「食材」做前缀（标题和正文里都有，会误命中
别的节点），用首行「关闭」才唯一；返回键多按一次就把 App 退出到桌面。

**配套**：`$CapOf` 加 `'10c-烹饪食材面板' = '烹饪食材面板（看食材）'`，
总览按 `$CapOf` 键数判缺失，页数 19 → 20 自动生效；
文件头「把九个页面拍下来」、段说明「2 = 10 详情、10b 烹饪、11 编辑」、
总览注释「全部 18 张」三句老文案一并改掉。

**实跑**：`D:\toolchains\sweep135\1212-A8c-light` 与 `1212-A8c-dark` 各 20 页 + 总览，
都是一次跑齐，单轮约 10 分钟（比 19 页多一步 dump + 一次开关面板）。

**差分（A8 → A8c）**：两轮都是 19 页对 20 页。除新增的 10c，其余 18 页里 13 页
0.000%；非零的 4 页与 1 个随机页全是数据侧：05（备份份数/时间文案）、
10（补料后「食材 8 种」）、13（清单多回锅肉 8 项）、12b（随机页）。
这一轮没动 Dart，差异符合预期。

**待办**：面板最后两行（回锅肉是「生抽」「料酒」）被系统手势条压住，
浅深两轮都复现，是真问题（疑 bottom sheet 没算底部安全区），不在补页范围内。

## 二十二、A8 续 · 第十批：看食材抽屉在 135% 下裁掉最后两行（§33）

补页（§32）照出来的第一个真问题，这一节把它修掉。

**不是安全区**。第一反应是「bottom sheet 没算底部内边」，量完 uiautomator 才发现
框架已经给了 `viewPadding.bottom`（24dp）；真正的问题是抽屉**高度不够还往下溢**：
M3E 只定抽屉的顶边，内容上限是屏高 − 顶部余量（842dp），而默认档位 collapsed
只有 0.5 屏（457dp）。内容 542dp 就整块排到屏外，最后一行被屏底截断，列表拿到
过大的高度也就不滚。

**两处改动**：

| 改动 | 为什么 |
| --- | --- |
| `initialValue: M3EBottomSheetValue.expanded` | 展开档 = min(内容高, 屏高 − 顶部余量)，与内容对齐后不再溢出 |
| `ListView(shrinkWrap: true)` | 只改档位会空 267dp：ScrollView 在 min-size 的 Column 里吃满父约束，必须先量内容 |

**实测**（同机同数据同字号）：

- 改前：把手 y≈1200、状态「已收起」、「生抽」bounds 2324–2400、「料酒」无节点
- 改后：把手 y≈909、状态「已展开」、「生抽」2033–2127、「料酒」2127–2222
- 末行离手势条 118px，8 条一屏看全，不用滚

**上限仍在**：0.7 屏的 `ConstrainedBox` 没动。用料真多到超过 0.7 屏时，展开档停在
上限、列表恢复滚动——这也是为什么不能直接 `shrinkWrap` 不设上限。

**测试**：`test/ui_a8_ing_sheet_test.dart` 3 条源码断言（expanded、0.7 上限、
SafeArea 保留），`flutter test` 873 绿。

**巡检与差分（A8c → A8d，20 页对 20 页）**：

| 页 | 浅色 | 深色 | 说明 |
| --- | --- | --- | --- |
| 10c-烹饪食材面板 | 16.949% | 16.381% | 本次改动，唯一预期变化 |
| 12b-今天吃什么 | 1.540% | 1.723% | 随机页，不计 |
| 15-裁切页 | 76.513% | 76.513% | 夹具源图换了（见下），不是 UI 变化 |
| 其余 17 页 | 0.000% | 0.000% | 一字不差 |

**夹具事故（记录）**：手拍取证时把 `screencap` 写到了 `/sdcard/` 根目录
（`now.png` / `s1.png` / `s2.png`），相册多出三张图，于是两轮 Stage 4 都取错格子
（浅色缺 15、深色缺 15 与 16）。清掉三张、从 `tool/fixtures/` 重 push
`cover16x9.png` + `recipe-shot.png` 后 Stage 4 恢复；但重 push 的时间戳比 A8c 那轮新，
所以 15-裁切页的源图从「高 669 px」变成「高 354 px」，这一页的差分百分比不能再用。
下次取证一律 `screencap` 写 `/sdcard/Download/` 或直接 `exec-out` 到本机。
## 二十三、全仓 7 处 M3E 抽屉复核（第十一批）

**动机**：§22 只修了「看食材」一处。修完必须回答：这是孤例，还是全站抽屉都有？
不回答就等于留了一个"下次谁改列表谁再踩一遍"的坑。

**方法**：把 7 个 `M3EBottomSheet.show` 调用点逐个拉到 135% 浅色真机上，
`uiautomator dump` 之后读两个数——把手节点的 y（判断开在哪个档）和最后一项的
bounds（判断有没有掉到屏外）。Flutter 文案在 `content-desc`，把手节点 desc 是
`已展开, 拖动把手` / `已收起, 拖动把手`。

**结果：6 处正常，1 处是 §22 已经修过的。**

| 弹层 | 内容形态 | 把手 y | 末项 bounds | 判定 |
| --- | --- | --- | --- | --- |
| 今天吃什么 | `SingleChildScrollView` + 0.86 屏上限 | 977 | 2117–2243 | 正常 |
| 按标签筛选 | `SingleChildScrollView` + 0.45 屏上限 | 1592 | 1912–2222 | 正常 |
| 发给附近设备 | `Column(mainAxisSize.min)` | 615 | 2022–2148 | 正常 |
| 卡片长按菜单 | `Column(mainAxisSize.min)` | 1699 | 2127–2274 | 正常 |
| 封面操作 | `Column(mainAxisSize.min)` | 1644 | 2127–2274 | 正常 |
| 编辑页输入弹层 | `SingleChildScrollView` + `viewInsets.bottom` | — | 内容短 | 正常 |
| 烹饪「看食材」 | `ListView` | 890（改后） | 2127–2222 | §22 已修 |

**归因**：M3E 抽屉只给顶边、不收紧高度，所以"内容比可视高度高"本身不会出事；
出事的前提是**内容自己不报内容高**。`SingleChildScrollView` 先量 child 再
constrain，`Column(mainAxisSize.min)` 直接取内容高，都报得出；只有 `ListView`
在 min-size 的 `Column` 里会吃满父约束（等于报"我要 842dp"），于是把抽屉撑爆。
一句话：不是每个抽屉都要 `expanded`，是**抽屉里用 `ListView` 就必须 `shrinkWrap`**。

**落地**：`test/ui_bottom_sheet_contract_test.dart` 3 条——

1. `show` 之后 4000 字符的参数块里出现 `ListView(` 就必须有 `shrinkWrap: true`
2. `cook_mode_page` / `random_pick_sheet` 必须显式 `expanded`
3. 全仓抽屉调用点数 = 7

第 1 条第一版按整文件扫，`recipe_list_page` 的页面本体列表被误报（它跟标签筛选
抽屉在同一个文件里），改成从 `M3EBottomSheet.show` 起切片才准。

**验证**：`flutter test` **876 绿**（873 + 3），`flutter analyze` 干净，无 Dart 改动，
不需要重新出包。取证截图 `D:\toolchains\sweep135\1212-A8e-random-light.png`
（今天吃什么，按钮距手势条 157px）。


**追加：这条经验进了巡检脚本。** `tool/sweep-135.ps1` 加 `Assert-SheetNotClipped`，
`-Stage 2` 拍完 10c、`-Stage 3` 拍完 12b 各量一次：

| 参数 | 作用 |
| --- | --- |
| 无 | 有「拖动把手」才查（不是抽屉态就跳过）；把手之下取 bottom 最大的 desc 节点 |
| `-ClipMargin 60`（默认） | 落进屏高 − 60px 就打 `[裁切告警]`，收尾汇总；缺页提前 return 也打 |
| `-ClipMargin 300` | 反向验证用：12b 的 2243 会被判成告警 |

屏高从全屏遮罩节点反推，不写死 2400，换机型不用改。实跑浅色一致：
10c「料酒」2222（离屏底 178px）、12b「就这些」2243（157px）。
不影响截图与差分，只多一次 dump，单段约多 2 秒。

**A+B 一起做（同一批收尾）。** 剩下五处也接进脚本，壳子 `Assert-SheetBy -Name -Open -BackTo`
管「打开 → 量末项 → 关掉 → 回到原页」，打开失败只跳过并记账（收尾打印「抽屉没测到 N 处」，
跳过不等于通过）：

| 断言名 | 段位 | 打开方式 | 末项 / 离屏底 |
| --- | --- | --- | --- |
| `lan-share` | Stage 2 | 详情「更多」→「发给附近设备」 | 2148 / 252px |
| `cover-actions` | Stage 2 | 编辑页点封面块（换一张 / 补一张都认） | 2274 / 126px |
| `choice-sheet` | Stage 2 | 滚到用料区点「用料分组」 | 2201 / 199px |
| `card-actions` | Stage 3 | 长按第一张通栏卡（`Get-FirstCardPoint`） | 2274 / 126px |
| `tag-sheet` | Stage 3 | 「按标签筛选」 | 2222 / 178px |

**B：浅深各跑一轮 20 页新基线** `1212-A8g-light` / `1212-A8g-dark`，两轮收尾都打印
「抽屉覆盖：7 处全测到」。差分 A8d → A8g：

| 页 | 浅色 | 深色 | 说明 |
| --- | --- | --- | --- |
| 12b-今天吃什么 | 1.729% | 3.545% | 随机结果不同，不计 |
| 15-裁切页 | 33.931% | 33.939% | 夹具源图换了一版（见 §22 夹具事故同因） |
| 16-检查配图 | 0.072% | 0.071% | 选图顺序差异 |
| 12-选菜 | 0.000% | 0.426% | 随机推荐位 |
| 09-关于 | 0.002% | 0.002% | 3 个像素的抗锯齿 |
| 其余 | 0.000% | ≤0.05% | — |

没动 Dart，所以这些差异全在数据/随机侧，符合预期。

**插曲**：模拟器跑的过程中崩了两次（`adb offline`，分别在拍完 08 和 10 之后），
重启 AVD、`am start` 拉起 App 后分段补页才跑齐。App 数据与 135% 字号都在，
`font_scale=1.35` 复核过。这正是分段跑的价值：崩一次只需补那一段。

**掉线自愈（A 的延伸）。** `Invoke-Adb` / `Get-UiXml` 命中三句掉线报错
（`no devices/emulators found` / `device offline` / `error: closed`）就调
`Initialize-Emulator`：杀该 AVD 的进程 → `adb kill-server`+`start-server` → 等 5554 消失
→ `-no-snapshot` 冷启动 → 等 `get-state=device` 且 `boot_completed=1` → `am start`。
五个拍图段各自包在 `Invoke-Stage` 里，重启后整段重跑（最多 4 次），收尾打印重启次数。

踩到的两个坑（都写进函数注释了）：

| 坑 | 现象 | 处理 |
| --- | --- | --- |
| `adb emu kill` 是异步的 | 命令回 OK 后 `devices` 仍挂十几秒，此时 `am start` 会"成功在正在关机的机器上" | 改成按命令行 `Stop-Process -Force`，并 `adb kill-server` 后等它从列表消失 |
| 残留 qemu 抢 5554 | 新实例"已开机"然后立刻又掉线 | 启动前按 `*AVD名*` 过滤清残留；重试上限提到 4 |

演练：无设备起跑 → 自己开机跑完；中途 `emu kill` → 重启两次、第 3 次重跑跑完 5 页 + 3 处断言。
局限：重跑是整段重来，不是增量。
