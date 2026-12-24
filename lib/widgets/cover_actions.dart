import '../platform/material_bridge.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_dialogs.dart';
import '../widgets/app_surfaces.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 封面图能做的三件事。详情页不提供，只在编辑页点封面时弹出。
enum CoverAction { edit, camera, gallery, remove }

/// 「这张看着像手机截图」的那一问（1.9.53）。
///
/// 返回 true = 就用这张，false = 换一张，null = 弹窗被点掉（当换一张处理）。
/// 文案只讲后果，不讲算法：用户不需要知道我们是怎么猜出来的。
Future<bool?> showScreenshotHint(BuildContext context) {
  return showAppDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AppAlertDialog(
      title: const Text('这张像是手机截图'),
      icon: const Icon(Icons.screenshot_monitor_outlined),
      content: Text(
        '封面是 16:9 的横条，截屏里的状态栏和底部按钮会跟着裁进去。'
        '如果相册里有直接拍的照片，换一张会好看很多。',
        style: Theme.of(c).textTheme.bodyMedium?.copyWith(height: 1.4),
      ),
      actions: [
        AppTextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text('换一张'),
        ),
        AppFilledButton(
          onPressed: () => Navigator.of(c).pop(true),
          child: const Text('就用这张'),
        ),
      ],
    ),
  );
}

/// 点封面弹出的操作菜单，返回 null 表示用户什么都没选（点遮罩或返回键）。
///
/// [allowCamera] 桌面端传 false——桌面没有相机，别摆个按不动的选项；
/// [hasImage] 为 false 时不显示「移除图片」，没有图可移除。
Future<CoverAction?> showCoverActions(
  BuildContext context, {
  required bool allowCamera,
  required bool hasImage,
}) {
  return M3EBottomSheet.show<CoverAction>(
    context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1.9.132：已有图时第一项是「调整这张图」——对当前封面重新框 16:9，
          // 换图/移除还是原来那两项。
          if (hasImage)
            AppListTile(
              leading: const Icon(Icons.crop),
              title: const Text('调整这张图'),
              onTap: () => Navigator.pop(c, CoverAction.edit),
            ),
          if (allowCamera)
            AppListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍一张'),
              onTap: () => Navigator.pop(c, CoverAction.camera),
            ),
          AppListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('从相册/文件选'),
            onTap: () => Navigator.pop(c, CoverAction.gallery),
          ),
          if (hasImage)
            AppListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('移除图片'),
              onTap: () => Navigator.pop(c, CoverAction.remove),
            ),
        ],
      ),
    ),
  );
}

/// 1.9.132：步骤配图已有图时，点图片弹出的菜单：调整这张图 / 换一张 / 移除图片。
enum StepImageAction { edit, replace, remove }

Future<StepImageAction?> showStepImageActions(
  BuildContext context, {
  bool allowEdit = true,
}) {
  return M3EBottomSheet.show<StepImageAction>(
    context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (allowEdit)
            AppListTile(
              leading: const Icon(Icons.crop),
              title: const Text('调整这张图'),
              onTap: () => Navigator.pop(c, StepImageAction.edit),
            ),
          AppListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('换一张'),
            onTap: () => Navigator.pop(c, StepImageAction.replace),
          ),
          AppListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('移除图片'),
            onTap: () => Navigator.pop(c, StepImageAction.remove),
          ),
          if (!allowEdit)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                '动图会原样保留，不支持裁剪；可换一张或移除。',
                style: Theme.of(c).textTheme.bodySmall?.copyWith(
                      color: Theme.of(c).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
        ],
      ),
    ),
  );
}