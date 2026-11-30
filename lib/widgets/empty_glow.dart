import '../platform/material_bridge.dart';

/// 空态底光：一层极淡的暖色径向渐变，给"什么都没有"的页面一点温度（1.8.93）。
///
/// 来自网页上的「极光背景」，但那版是紫青绿大光斑 12 秒一周期漂移——在这个
/// 暖纸色板里既突兀，也违反"不做循环动画"。只留下它的一半：一个不动的
/// 暖色光心，从页面中上方往下淡出。
///
/// 透明度 12%（深色 16%）：实机对过——6% 只有 4/255 的色差，肉眼基本看不出，
/// 等于白写；12% 是一层"纸被灯照到"的暖光，还不到背景图的程度。
///
/// 1.8.97：半径从 1.1 收到 0.62。半径是**短边的倍数**，1.1 等于 1188px，
/// 比整块空态区域还大——实机量下来整片亮度差不到 8/255，读起来是"整页泛黄"
/// 而不是"光落在图标上"。收到 0.62 之后光才真正聚在图标和那句话背后，
/// 边缘能看出淡出，中心 −20/255。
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
          radius: 0.62,
          colors: [
            scheme.primary.withValues(alpha: dark ? 0.16 : 0.12),
            scheme.primary.withValues(alpha: 0),
          ],
          stops: const [0, 0.82],
        ),
      ),
      child: child,
    );
  }
}
