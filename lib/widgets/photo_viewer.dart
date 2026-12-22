import 'dart:io';

import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

import './app_controls.dart';

/// 点开图片看大图，支持双指缩放。
///
/// 1.7.43 起不再用 Material 的 `Dialog`：这里要的是「整屏纯黑 + 图铺满」，
/// 带面色和留白的卡片套上去会把图挤小。改成 `showGeneralDialog` 起一页
/// 自己的黑底页面，里面的关闭按钮和按压反馈仍然走 M3E。
Future<void> showPhotoViewer(
  BuildContext context,
  String filePath, {
  String? caption,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: const Color(0xFF000000),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, __) =>
        _PhotoViewerPage(filePath: filePath, caption: caption),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _PhotoViewerPage extends StatelessWidget {
  const _PhotoViewerPage({required this.filePath, this.caption});

  final String filePath;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, top + 56, 12, 40),
              child: InteractiveViewer(
                maxScale: 5,
                child: Image.file(
                  File(filePath),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Center(
                    child: Text(
                      '图片打不开了',
                      style: TextStyle(color: Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: top + 4,
            right: 6,
            child: AppTappable(
              onTap: () => Navigator.of(context).maybePop(),
              // 1.9.127：24 只是 48 点击区的一半，不是"第五档圆角"，按语义写胶囊。
              borderRadius: BorderRadius.circular(AppRadius.pill),
              semanticLabel: '关闭',
              semanticButton: true,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.close, color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
          if (caption != null && caption!.isNotEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: SafeArea(
                top: false,
                child: Text(
                  caption!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xB3FFFFFF),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
