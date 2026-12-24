import 'dart:io';
import 'dart:ui' as ui;

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/image_tool.dart';
import '../../core/ocr.dart';
import '../../core/paths.dart';
import '../../core/pick_image.dart';
import '../../core/screenshot_guess.dart';
import '../../data/image_store.dart';
import '../../widgets/cover_actions.dart';
import '../../widgets/app_feedback.dart';
import '../../data/db_holder.dart';
import 'step_crop_page.dart';

/// 从一个「本来就没有封面」的空位直接补一张，返回写库成功没有。
///
/// 这条链 1.9.48 在「封面缺失」页、1.9.49 在详情页各写了一份：弹菜单 → 选图 →
/// 裁成 16:9 → 写回 → 提示一句。1.9.88 要让首页那块色卡也能就地补图，第三份
/// 就没必要了——三处各自处理"库写失败"最容易长歪，收成一处之后，调用方只负责
/// 刷新自己那一屏。
///
/// 只在「没有封面」的入口用：不给「移除图片」，也不接 [pickAndCropCover] 的
/// `''`（裁剪页点了「不要这张」）——本来就没图，空串按取消处理。
Future<bool> addCoverInline(BuildContext context, int recipeId) async {
  final action = await showCoverActions(
    context,
    allowCamera: Platform.isAndroid || Platform.isIOS,
    hasImage: false,
  );
  if (action == null || !context.mounted) return false;
  if (action == CoverAction.remove || action == CoverAction.edit) return false;

  final name = await pickAndCropCover(
    context,
    camera: action == CoverAction.camera,
  );
  if (!context.mounted || name == null) return false;
  if (name.isEmpty) return false;

  try {
    appDb.setRecipeCover(recipeId, name);
  } catch (_) {
    if (context.mounted) appSnack('封面没存上，再试一次', context: context);
    return false;
  }
  // 1.9.126：补完图当场判一次「是不是截图裁的」，写进 `recipes.cover_kind`。
  // 刚选的多半是照片，这一判之后首页那张卡就从色卡长成真图；万一选的还是
  // 截图（用户对提示点过「还是要用」），它继续是色卡。
  try {
    final g = await guessCoverPatchOfFile(imageFile(name));
    appDb.setCoverKind(recipeId, g?.likely ?? false);
  } catch (_) {}
  if (context.mounted) appSnack('封面补上了', context: context);
  return true;
}

/// 选一张图、裁成封面，返回落盘后的文件名（1.9.48 从编辑页抽出来）。
///
/// 以前这段只活在编辑页的 `_pickImage` 里。1.9.47 的「封面缺失」页把名单摆出来了，
/// 但"修"还得走「点开这道菜 → 右上角铅笔 → 点封面」三步；抽成函数之后，
/// 名单里直接一枚按钮就能补图，两处走的是同一条链：
/// 选图 → 等比缩到长边 1400 当裁剪源 → 16:9 框 → 裁 → 存 JPEG。
///
/// 返回值三种，调用方要分清楚：
/// - `null`：用户没选图 / 页面中途被关掉，保持原样；
/// - `''`：用户明确点了「不要这张」，应把封面清掉；
/// - 其它：可用文件名，已经落在 `appImageDir` 里。
Future<String?> pickAndCropCover(
  BuildContext context, {
  bool camera = false,
  String title = '封面图',
}) async {
  final name = await pickAndStoreImage(fromCamera: camera);
  if (name == null) return null;
  final file = imageFile(name);

  // 裁剪页要知道原图尺寸才能算显示比例
  double w = 0;
  double h = 0;
  try {
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final img = (await codec.getNextFrame()).image;
    w = img.width.toDouble();
    h = img.height.toDouble();
    img.dispose();
    try {
      codec.dispose();
    } catch (_) {}
  } catch (e) {
    // 解不出来就直接用原图当封面，别让用户白选一次
    debugPrint('cover decode failed: ' + e.toString());
    return name;
  }
  if (!context.mounted) return null;

  // 1.9.53：选到一张手机截图时先问一句。封面是 16:9 的横条，
  // 截图塞进去只能留中段那一条，状态栏和底部导航会一起进场；
  // 真出现过"列表卡里能看见另一页菜名"的封面。只提醒，不拦。
  final guess = await guessScreenshotOfFile(file);
  if (!context.mounted) return null;
  if (guess != null && guess.likely) {
    final keep = await showScreenshotHint(context);
    if (keep != true) {
      deleteImage(name);
      return null;
    }
    if (!context.mounted) return null;
  }

  final r = await Navigator.of(context).push<Rect?>(
    MaterialPageRoute(
      builder: (_) => StepCropPage(
        source: file,
        imageWidth: w,
        imageHeight: h,
        initial: null,
        stepIndex: 0,
        stepText: '',
        // 框默认就按列表卡的样子（16:9）摆好：列表、今日卡、详情头图
        // 三处都是这一条比例，用户框什么，列表里就是什么。
        initialAspect: kCoverAspect,
        title: title,
      ),
    ),
  );

  // 返回键退出：什么都没决定，原图留着当封面
  if (r == null) return name;
  // 明确点了「不要这张」：这次不设封面
  if (r == Rect.zero) {
    deleteImage(name);
    return '';
  }
  final cropped = await _cropCover(file, r, h.round());
  if (cropped == null) {
    // 裁失败就用原图，别把用户选的图弄丢
    return name;
  }
  deleteImage(name);
  return cropped;
}

/// 按框裁一张封面。流程和步骤图一样：先出 PNG，再让原生转 JPEG。
Future<String?> _cropCover(
  File src,
  Rect rect,
  int sourceHeight, {
  String prefix = 'cover_',
}) async {
  final name =
      prefix + DateTime.now().millisecondsSinceEpoch.toString() + '.jpg';
  final finalPath = imageFullPath(name);
  final tmp = finalPath + '.tmp.png';
  final ok = await cropRegionToFile(
    src,
    rect,
    tmp,
    sourceHeight: sourceHeight,
  );
  if (!ok) return null;
  final n = await shrinkToJpeg(tmp, finalPath);
  if (n == null) {
    promoteTempImage(tmp, name);
    return name;
  }
  deleteTempFile(tmp);
  return name;
}

/// 解码一张图的长宽（读不出来给 null）。
Future<(double, double)?> _decodeImageSize(File file) async {
  try {
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final img = (await codec.getNextFrame()).image;
    final w = img.width.toDouble();
    final h = img.height.toDouble();
    img.dispose();
    try {
      codec.dispose();
    } catch (_) {}
    return (w, h);
  } catch (_) {
    return null;
  }
}

/// 1.9.132：编辑页点已有封面 →「调整这张图」：对当前封面重新框一次 16:9。
///
/// 返回约定和 [pickAndCropCover] 一致：
/// - null：没改（返回键退出 / 解码失败 / 裁失败），旧图留着；
/// - ''：点了「不要这张」，旧图已删，调用方应把封面清空；
/// - 其它：新文件名（旧图已删）。
Future<String?> recropCover(
  BuildContext context,
  String existingName, {
  String title = '封面图',
}) async {
  final file = imageFile(existingName);
  final size = await _decodeImageSize(file);
  if (size == null) return null;
  if (!context.mounted) return null;
  final r = await Navigator.of(context).push<Rect?>(
    MaterialPageRoute(
      builder: (_) => StepCropPage(
        source: file,
        imageWidth: size.$1,
        imageHeight: size.$2,
        initial: null,
        stepIndex: 0,
        stepText: '',
        initialAspect: kCoverAspect,
        title: title,
      ),
    ),
  );
  if (r == null) return null;
  if (r == Rect.zero) {
    deleteImage(existingName);
    return '';
  }
  final cropped = await _cropCover(file, r, size.$2.round());
  if (cropped == null) return null;
  deleteImage(existingName);
  return cropped;
}

/// 1.9.132：编辑页点已有步骤配图 →「调整这张图」：对当前配图重新框一次（自由比例）。
/// 返回约定同 [recropCover]。
Future<String?> recropStepImage(
  BuildContext context,
  String existingName, {
  int stepIndex = 0,
}) async {
  final file = imageFile(existingName);
  // 动图裁不了：画布裁剪只会留下第一帧，误调时直接保留原图。
  if (isAnimatedImageFile(file)) return existingName;
  final size = await _decodeImageSize(file);
  if (size == null) return null;
  if (!context.mounted) return null;
  final r = await Navigator.of(context).push<Rect?>(
    MaterialPageRoute(
      builder: (_) => StepCropPage(
        source: file,
        imageWidth: size.$1,
        imageHeight: size.$2,
        initial: null,
        stepIndex: stepIndex,
        stepText: '',
        title: '第 ' + (stepIndex + 1).toString() + ' 步配图',
      ),
    ),
  );
  if (r == null) return null;
  if (r == Rect.zero) {
    deleteImage(existingName);
    return '';
  }
  final cropped = await _cropCover(file, r, size.$2.round(), prefix: 'step_');
  if (cropped == null) return null;
  deleteImage(existingName);
  return cropped;
}