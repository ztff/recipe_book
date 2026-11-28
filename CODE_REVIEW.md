# 代码审查记录（recipe_book）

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
