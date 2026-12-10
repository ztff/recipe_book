import 'dart:ui' as ui;

import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

import 'glass.dart';

/// 浮起来的底栏（1.9.85 A3，1.9.120 收成真正的胶囊 + 可选磨砂）。
///
/// 1.8.7 把底栏刷成"纸面同色 + 一根发丝顶线"，解决的是颜色：米色带把屏幕
/// 切成上下两块。可它仍然贴着屏幕下沿，左右下三边都没有留白，读起来还是
/// "页面被切了一刀"。1.9.85 让它浮起来（四周各留 8、圆角 24）；1.9.120 再把
/// 它收窄压矮：左右各留 [AppSpace.barInsetX]=28、底边 [AppSpace.barInsetBottom]=12、
/// 内容高 [AppSpace.navBarHeight]=72、圆角 [AppRadius.bar]=36（= 高的一半）。
///
/// 为什么 1.9.120 又要加阴影：1.9.85 的判断是"这一档底色上的 5% 投影看不见，
/// 只会把描边糊掉"——那条判断在**宽 395 的通栏带**上成立，因为两侧没有留白，
/// 投影没有落下去的地方。收窄到 355 之后，两侧各有 28 的纸面，投影落在那片纸上，
/// 才真的读成"浮起来的一片"。全站仍然只有这一条阴影（[AppShadows.card]）。
///
/// **磨砂**（1.9.120 · U19d，[frosted]）：开启时在胶囊内部做高斯模糊，
/// 底色降到 70% 半透明，下面滑过的封面和标题会变成一层模糊的色块。
/// 三条边界：
/// - 只在底栏做。整屏铺玻璃是另一件事（U19c 液体玻璃），它要把每个页面的
///   滚动层都改成 RepaintBoundary，代价远不止一个组件；
/// - 默认关。`reduceEffects` 打开时由调用点传 `false` 降级成纯色——
///   BackdropFilter 每帧重绘，老机器上是实打实的掉帧；
/// - 模糊半径在纯黑纸上凭空加 4：黑底上同样的 sigma 几乎看不出模糊。
///
/// 底部留白要额外加上系统手势条（[MediaQuery.viewPaddingOf]），否则胶囊会
/// 压到 home indicator 上——底部安全区在曲面屏 / 手势导航机上是实打实的高度。
class AppFloatingBottomBar extends StatelessWidget {
  const AppFloatingBottomBar({
    super.key,
    required this.child,
    this.frosted = false,
    this.onBlackPaper = false,
  });

  final Widget child;

  /// 要不要磨砂。调用点传的是 `settings.frostedGlassActive`，不要再自己算一遍。
  final bool frosted;

  /// 当前纸面是不是纯黑——只用来把模糊半径调大一档。
  final bool onBlackPaper;

  /// 模糊半径。纯黑底上要更狠，否则"糊"和"没糊"看不出区别。
  double get _sigma => onBlackPaper ? 24 : 20;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppRadius.bar);
    final body = frosted
        // 顺序不能反：模糊必须在半透明底色**下面**（即先对着后面的页面糊，
        // 再盖一层色），否则糊的是自己那层不透明底色，白花一次全屏重绘。
        ? BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma),
            child: ColoredBox(
              // 0.70 是实测值：再高就是纯色，再低底栏上的图标会和背后的封面
              // 抢读——导航是"随时要按"的东西，不能糊到看不清。
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.70),
              child: child,
            ),
          )
        : ColoredBox(color: scheme.surfaceContainerHigh, child: child);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.barInsetX,
        0,
        AppSpace.barInsetX,
        AppSpace.barInsetBottom + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Container(
        // 测试用：整枚胶囊的几何、圆角、底色都按这个 key 取。
        key: const ValueKey('bottom-nav-float'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // 磨砂时这一层必须透明：颜色在上面那个 ColoredBox 里，带 alpha。
          // 这里若仍铺不透明色，模糊结果会被完全盖掉（看着像开关没生效）。
          color: frosted ? null : scheme.surfaceContainerHigh,
          borderRadius: radius,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.9),
            width: 1,
          ),
          boxShadow: AppShadows.card,
        ),
        child: frosted
            // 1.9.124（U19c c1）：玻璃面上再叠一层"厚度"——内沿一圈细亮边 +
            // 顶部内光 + 底边弱反光，见 AppGlassSheen。
            //
            // **必须包 IgnorePointer**：BoxDecoration 的 hitTest 会按形状判点，
            // DecoratedBox 于是真的会吃掉点击（实测：叠上之后底栏四个 tab 全点
            // 不动，界面毫无反应）。不是"透明就不拦"，得显式让出去。
            //
            // 不开磨砂时整条是实底面色，叠光只会变成一道莫名其妙的亮边，所以不给。
            ? Stack(
                children: [
                  body,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AppGlassSheen(borderRadius: radius),
                    ),
                  ),
                ],
              )
            : body,
      ),
    );
  }
}
