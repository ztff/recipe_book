import 'dart:ui' show ImageFilter;

import '../core/app_settings.dart';
import '../platform/material_bridge.dart';

/// 毛玻璃表面：把背后的内容模糊掉，再压一层半透明的面色。
///
/// 用在哪里有讲究——它只在「自己下面确实有内容在动」的时候才成立：
/// 长在页面背景上的卡片、按钮，背后是纯色，模糊了也看不出来，纯属白烧
/// 每帧一次全屏重绘。所以这个组件目前只给详情页那条会盖住封面的顶栏用。
///
/// 降级：设置里「减少视觉效果」打开时，退化成 97% 不透明的纯色——不是直接
/// 变透明，那样字会糊在图上；也不是完全不透明，那样切换时会闪一下。
class AppGlass extends StatelessWidget {
  const AppGlass({
    super.key,
    required this.child,
    this.sigma = 20,
    this.opacity,
    this.color,
    this.borderRadius,
  });

  final Widget child;

  /// 模糊半径。20 是「能看出来糊了、但还认得出是什么」的那一档。
  final double sigma;

  /// 面色不透明度。浅色 0.72、深色 0.78；深色必须更高，否则底下的字透上来
  /// 会让正文掉到 3:1 以下。
  final double? opacity;

  /// 面色，默认取主题的 surface。
  final Color? color;

  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool dark = theme.brightness == Brightness.dark;
    final bool reduce = appSettings.value.reduceEffects;
    final Color base = color ?? theme.colorScheme.surface;
    final double target = opacity ?? (dark ? 0.78 : 0.72);
    // 降级时没有模糊兜底，面色得压得更实；但仍然跟着 t 一起长，否则滑到
    // 1% 时整条栏会"啪"地变成实底，比有毛玻璃时还突兀。
    final double alpha =
        reduce ? (target * 1.35).clamp(0.0, 0.97) : target;

    final Widget surface = ColoredBox(
      color: base.withValues(alpha: alpha),
      child: child,
    );

    if (reduce) {
      return borderRadius == null
          ? surface
          : ClipRRect(borderRadius: borderRadius!, child: surface);
    }
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: surface,
      ),
    );
  }
}
