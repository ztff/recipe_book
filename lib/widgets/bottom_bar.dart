import 'dart:ui' as ui;

import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

import 'glass.dart';

/// 底部导航两种形态（1.9.85 A3 悬浮，1.9.120 收成胶囊 + 磨砂，1.9.125 可切回贴底）。
///
/// **悬浮**（[floating] = true，默认，= 1.9.85 起的现状）：
/// 1.8.7 把底栏刷成"纸面同色 + 一根发丝顶线"，解决的是颜色：米色带把屏幕
/// 切成上下两块。可它仍然贴着屏幕下沿，左右下三边都没有留白，读起来还是
/// "页面被切了一刀"。1.9.85 让它浮起来（四周各留 8、圆角 24）；1.9.120 再把
/// 它收窄压矮：左右各留 [AppSpace.barInsetX]=28、底边 [AppSpace.barInsetBottom]=12、
/// 内容高 [AppSpace.navBarHeight]=64、圆角 [AppRadius.bar]=36（= 高的一半）。
///
/// 为什么 1.9.120 又要加阴影：1.9.85 的判断是"这一档底色上的 5% 投影看不见，
/// 只会把描边糊掉"——那条判断在**宽 395 的通栏带**上成立，因为两侧没有留白，
/// 投影没有落下去的地方。收窄到 355 之后，两侧各有 28 的纸面，投影落在那片纸上，
/// 才真的读成"浮起来的一片"。全站仍然只有这一条阴影（[AppShadows.card]）。
///
/// **贴底通栏**（[floating] = false，1.9.125 新增的出口）：回到 M3 的标准形态——
/// 全宽、方角、无阴影、无四边描边，只在顶边压一条发丝线把"纸面"和"导航带"
/// 分开（纸色底上不画线，两条米色会连成一片，看不出边界）。底色降一档到
/// `surfaceContainer`，跟 M3 NavigationBar 的默认档一致。高度档由调用点切到
/// `M3ENavBarSize.medium`（80），这一层不重复处理。
///
/// **磨砂**（1.9.120 · U19d，[frosted]）：开启时在底栏内部做高斯模糊，
/// 底色降到 70% 半透明，下面滑过的封面和标题会变成一层模糊的色块。
/// 三条边界：
/// - 只在底栏做。整屏铺玻璃是另一件事（U19c 液体玻璃），它要把每个页面的
///   滚动层都改成 RepaintBoundary，代价远不止一个组件；
/// - 默认关。`reduceEffects` 打开时由调用点传 `false` 降级成纯色——
///   BackdropFilter 每帧重绘，老机器上是实打实的掉帧；
/// - 模糊半径在纯黑纸上凭空加 4：黑底上同样的 sigma 几乎看不出模糊。
///
/// **强度**（1.9.125，[sigma]）：从写死的 20 改成外观页的无极滑块传进来，
/// 1~100。这个组件只负责"加 4"和"传给 ImageFilter"，不自己钳范围。
///
/// 底部留白要额外加上系统手势条（[MediaQuery.viewPaddingOf]），否则胶囊会
/// 压到 home indicator 上——底部安全区在曲面屏 / 手势导航机上是实打实的高度。
class AppFloatingBottomBar extends StatelessWidget {
  const AppFloatingBottomBar({
    super.key,
    required this.child,
    this.frosted = false,
    this.liquid = true,
    this.sigma = 20,
    this.floating = true,
    this.onBlackPaper = false,
  });

  final Widget child;

  /// 要不要磨砂。调用点传的是 `settings.frostedGlassActive`，不要再自己算一遍。
  final bool frosted;

  /// 要不要那层"厚度"光（1.9.125 从磨砂里拆出来的独立开关）。
  ///
  /// 默认 true 是为了不改 1.9.124 的观感：那一版光本来就跟着磨砂一起出。
  /// 但它**不依赖** [frosted]——磨砂关着时也照画，只是那时底栏是实底，
  /// 光只能读成一圈亮边 + 顶部白光。外观页的副标题据实写这一条。
  final bool liquid;

  /// 模糊强度。缺省 20 = 1.9.124 写死的那一档，让不带参数的测试和老调用点
  /// 保持原样。
  final double sigma;

  /// true = 悬浮胶囊；false = 贴底通栏（普通 M3）。
  final bool floating;

  /// 当前纸面是不是纯黑——只用来把模糊半径调大一档。
  final bool onBlackPaper;

  /// 实际模糊半径。纯黑底上要更狠，否则"糊"和"没糊"看不出区别。
  double get _sigma => sigma + (onBlackPaper ? 4 : 0);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = floating
        ? BorderRadius.circular(AppRadius.bar)
        : BorderRadius.zero;
    // 悬浮态用高一档的纸（要从页面底色上"浮"起来）；贴底态用 M3 标准档，
    // 跟通栏 NavigationBar 的默认底色对齐。
    final base = floating
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainer;

    final surface = frosted
        // 顺序不能反：模糊必须在半透明底色**下面**（即先对着后面的页面糊，
        // 再盖一层色），否则糊的是自己那层不透明底色，白花一次全屏重绘。
        ? BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma),
            child: ColoredBox(
              // 0.70 是实测值：再高就是纯色，再低底栏上的图标会和背后的封面
              // 抢读——导航是"随时要按"的东西，不能糊到看不清。
              color: base.withValues(alpha: 0.70),
              child: child,
            ),
          )
        : ColoredBox(color: base, child: child);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        floating ? AppSpace.barInsetX : 0,
        0,
        floating ? AppSpace.barInsetX : 0,
        (floating ? AppSpace.barInsetBottom : 0) +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Container(
        // 测试用：形状、几何、底色都按这两个 key 取——两种形态的断言完全不同，
        // 共用一个 key 会让"是不是真的切过去了"测不出来。
        key: ValueKey(floating ? 'bottom-nav-float' : 'bottom-nav-plain'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // 磨砂时这一层必须透明：颜色在上面那个 ColoredBox 里，带 alpha。
          // 这里若仍铺不透明色，模糊结果会被完全盖掉（看着像开关没生效）。
          color: frosted ? null : base,
          borderRadius: radius,
          // 悬浮：四边一圈发丝描边 + 投影，才有"一片东西压在纸上"的读法。
          // 贴底：只留顶边一条线——通栏两边贴屏幕，左右描边会顶到边框，
          // 而纸色底上不画线，导航带和内容会连成一片。
          border: floating
              ? Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.9),
                  width: 1,
                )
              : Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.9),
                  ),
                ),
          boxShadow: floating ? AppShadows.card : null,
        ),
        child: liquid
            // 1.9.124（U19c c1）：玻璃面上再叠一层"厚度"——内沿一圈细亮边 +
            // 顶部内光 + 底边弱反光，见 AppGlassSheen。
            //
            // **必须包 IgnorePointer**：BoxDecoration 的 hitTest 会按形状判点，
            // DecoratedBox 于是真的会吃掉点击（实测：叠上之后底栏四个 tab 全点
            // 不动，界面毫无反应）。不是"透明就不拦"，得显式让出去。
            //
            // 1.9.125：这层光的开合从"跟着磨砂"改成 [liquid] 自己判，磨砂关着
            // 也照画（实底上只剩亮边，外观页副标题写明）。贴底态方角，不传
            // borderRadius，免得给一条通栏画圆角光。
            ? Stack(
                children: [
                  surface,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AppGlassSheen(
                        borderRadius: floating ? radius : null,
                      ),
                    ),
                  ),
                ],
              )
            : surface,
      ),
    );
  }
}
