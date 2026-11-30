// 平滑圆角（squircle）：把普通圆弧的 90° 拐点抹成连续曲率（1.8.94）。
//
// 普通 `BorderRadius.circular(16)` 在角上是四分之一圆，圆弧和直边交界处曲率
// 突然从 0 跳到 1/16，眼睛看得出一个"硬转折"；Figma 那种 smooth corner 用
// 三次贝塞尔把这段接上，拐角看起来更"肉"。差别在小圆角上很轻，但输入框、
// 缩略图这种成排重复的方块，一整屏下来手感确实不一样——这是这一版唯一
// 一个"纯观感、零动效、零交互"的改动。
//
// 用在哪、不用在哪（1.8.94 实测的边界）：
// - 用：我们自己画的方块——输入框外壳、下拉选择框、列表缩略图；
// - 不用：卡片、底部弹层、输入框内胆，这三样的形状由 M3E 自己画，它只收
//   `BorderRadius`（圆弧），塞不进 `ShapeBorder`。要统一得把 M3ECard 换掉，
//   那是重构不是换皮，不做。

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/widgets.dart';

import '../core/design_tokens.dart';

/// 通用的平滑程度。0 是普通圆弧，1 是极端的"胶囊化"；Figma 默认 0.6，
/// 再高会开始像被捏过。
const double kSmooth = 0.6;

/// 平滑圆角，直接喂给 `SmoothRectangleBorder`。
SmoothBorderRadius smoothRadius(double radius, [double smoothing = kSmooth]) {
  return SmoothBorderRadius(cornerRadius: radius, cornerSmoothing: smoothing);
}

/// 带平滑圆角的 `ShapeDecoration`，替代 `BoxDecoration(borderRadius: ...)`。
///
/// 只支持纯色底 + 描边：我们所有"纸片"都是这两样，渐变/阴影留在原来的
/// `BoxDecoration` 里。
ShapeDecoration smoothDecoration({
  required Color color,
  double radius = AppRadius.card,
  BorderSide? side,
}) {
  return ShapeDecoration(
    color: color,
    shape: SmoothRectangleBorder(
      borderRadius: smoothRadius(radius),
      side: side ?? BorderSide.none,
    ),
  );
}

/// 按平滑圆角裁切子节点（替代 `ClipRRect`）。
class SmoothClip extends StatelessWidget {
  const SmoothClip({
    super.key,
    required this.child,
    this.radius = AppRadius.control,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipSmoothRect(radius: smoothRadius(radius), child: child);
  }
}
