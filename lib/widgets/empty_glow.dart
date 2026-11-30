import '../platform/material_bridge.dart';

/// 空态底光：一层极淡的暖色径向渐变，给"什么都没有"的页面一点温度（1.8.93）。
///
/// 来自网页上的「极光背景」，但那版是紫青绿大光斑 12 秒一周期漂移——在这个
/// 暖纸色板里既突兀，也违反"不做循环动画"。只留下它的一半：一个不动的
/// 暖色光心，从页面中上方往下淡出。
///
/// 透明度 12%（深色 16%）：实机对过——6% 只有 4/255 的色差，肉眼基本看不出，
/// 等于白写；12% 是一层"纸被灯照到"的暖光，还不到背景图的程度。
class EmptyGlow extends StatelessWidget {
  const EmptyGlow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 1.1,
          colors: [
            scheme.primary.withValues(alpha: dark ? 0.16 : 0.12),
            scheme.primary.withValues(alpha: 0),
          ],
          stops: const [0, 0.75],
        ),
      ),
      child: child,
    );
  }
}
