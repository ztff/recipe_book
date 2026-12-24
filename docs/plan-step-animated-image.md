# 步骤配图动图支持方案（1.9.151，未发布）

> 状态：已按本方案落地（2026-12-24），验证结果见文末。

## 1. 背景

改造前步骤配图在 Android 端选图后统一经 `ImageTool.toJpeg` 重编码为长边 1600 的静态 JPEG；GIF / 动态 WebP 即使选进来也会只剩第一帧。`README.md` 与 `FEATURE_MAP.md` 当时把它列为已知限制。

## 2. 范围

- **支持**：步骤配图（编辑页「加图片 / 换一张」、识别检查页「从相册另选一张」、链接导入的远程步骤图）。
- **不支持**：封面图仍按 16:9 裁剪并保存静态 JPEG；本次不改封面链路。

## 3. 保存策略

- 按文件内容识别动图，不依赖扩展名：
  - GIF：`GIF87a` / `GIF89a` 文件头。
  - 动态 WebP：RIFF/WEBP 容器内 `VP8X` 的 animation 位或出现 `ANIM` / `ANMF` 块。
- **动图原样保留字节**：不缩放、不重编码，直接复制进 `appImageDir`，文件名保持 `step_<时间戳>.<gif|webp>`，保证图片迁移仍能按 `step_` 前缀识别。
- **静态图保持现有链路**：步骤图选图时不再让 `image_picker` 预先压缩（避免把动图压成静态 JPEG），随后对静态图仍走 `shrinkToJpeg(maxSide: 1600)`；原生缩图不可用时退回原样复制。
- 链接导入的远程字节写入临时文件后走同一条判定链，避免临时文件名 `.jpg` 误导扩展名。

## 4. 裁剪规则

- 动图不支持「调整这张图」裁剪：`ui` 画布裁剪会只留下第一帧。
- 编辑页点击动图弹出菜单时隐藏「调整这张图」，并提示「动图不支持裁剪，可换一张或移除」；保留「换一张」「移除图片」。
- `recropStepImage` 增加动图保护：即使被误调也直接返回原文件名，不覆盖已有动图。

## 5. 显示与备份

- 详情页步骤图、做菜页步骤图、编辑页缩略图与大图查看器继续使用 `Image.file`，由 Flutter 解码器直接播放 GIF / 动态 WebP，无需改存储格式。
- 整库备份与恢复按文件原样打包/复制，动图文件字节不变；数据库 schema 无变化。

## 6. 验证

1. 单测覆盖 `isAnimatedImageBytes`：GIF、带 animation 位的 WebP、`ANIM` 块、普通静态 WebP/PNG 误判为 false。
2. 存储单测：动图步骤图原样复制、字节一致、扩展名正确、带 `step_` 前缀；静态图仍走原链路。
3. 裁剪保护单测：`recropStepImage` 对动图不进入裁剪页并返回原文件名；编辑页动图操作菜单不显示「调整这张图」。
4. 全量 `flutter analyze` 0 issue、`flutter test` 全绿；同步 `FEATURE_MAP.md`、`README.md`、`CHANGELOG.md`、`NEXT.md` 与基线计数。

## 7. 落地结果（2026-12-24）

- 改动：`lib/core/pick_image.dart`（动图内容识别 + 步骤图原样保存 + 选图不预压缩）、`lib/features/recipes/cover_pick.dart`（`recropStepImage` 动图保护）、`lib/widgets/cover_actions.dart`（菜单可隐藏裁剪并提示）、`lib/features/recipes/recipe_edit_page.dart`（点动图时隐藏「调整这张图」）。
- 测试：`test/fixtures/step_anim.gif`、`step_anim.webp`、`step_static.webp` 夹具；`test/step_image_store_test.dart` 新增 5 条、`test/cover_actions_test.dart` 新增 2 条，共 7 条。
- 验证：`flutter analyze` 0 issue；全量 `flutter test` 999 条通过（日志 `build/test_full_anim.log`）；GIF / 动态 WebP 夹具均被 Flutter 解码器识别为多帧。
- Android 16（API 36，x86_64）模拟器手动验收（release x64 APK，`build/app/outputs/flutter-apk/app-release.apk`，34,191,042 字节）：
  1. 用系统照片选择器分别选入 2 帧 GIF 与动态 WebP（琥珀色 ↔ 蓝色，400ms/帧）；logcat 记录 `step_*.gif` / `step_*.webp`，说明未被 `image_picker` 或原生缩图重编码。
  2. 编辑页缩略图连续截图颜色交替；点动图只出现「换一张 / 移除图片」与「动图会原样保留，不支持裁剪…」提示，没有「调整这张图」。
  3. 保存后详情页步骤图、做菜页步骤图、点开的大图查看器均连续交替出现两种颜色，确认 `Image.file` 在播放动画。
  4. 导出整库备份到 `Download/recipe_book_backup`，解包后 `images/step_1798095688741.webp` 为 478 字节，与原始 `anim_verify.webp` 字节完全一致。
  5. 从该恢复点导入并重启应用后，详情页步骤图仍交替变色。
  6. 测试中确认模拟器原先三个动画缩放为 0 会暂停 Flutter 动图播放，置为 1 后恢复（非应用问题）；验收后已还原模拟器设置并关闭无窗口模拟器。