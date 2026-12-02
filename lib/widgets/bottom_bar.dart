import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

/// 浮起来的底栏（1.9.85 A3）。
///
/// 1.8.7 把底栏刷成"纸面同色 + 一根发丝顶线"，解决的是颜色：米色带把屏幕
/// 切成上下两块。可它仍然贴着屏幕下沿，左右下三边都没有留白，读起来还是
/// "页面被切了一刀"。这一版让它浮起来：四周各留 [AppSpace.barFloat]，
/// 圆角 [AppRadius.bar]，底色抬一档到 `surfaceContainerHigh`，外面一根
/// `outlineVariant` 发丝。
///
/// 为什么不加阴影、不做模糊：底下是纯色和字，模糊出来是一层灰雾；
/// 阴影在这一档底色上几乎看不见，反而把发丝线糊掉。浮起来靠"底色高一档 +
/// 四周留白"，这也是全站唯一允许的层次手段（见 `docs/ui-framework.md` §7.33）。
///
/// 底部留白要额外加上系统手势条（[MediaQuery.viewPaddingOf]），否则胶囊会
/// 压到 home indicator 上——底部安全区在曲面屏 / 手势导航机上是实打实的高度。
class AppFloatingBottomBar extends StatelessWidget {
  const AppFloatingBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.barFloat,
        0,
        AppSpace.barFloat,
        AppSpace.barFloat + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Container(
        // 测试用：整枚胶囊的几何、圆角、底色都按这个 key 取。
        key: const ValueKey('bottom-nav-float'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadius.bar),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.9),
            width: 1,
          ),
        ),
        child: child,
      ),
    );
  }
}
