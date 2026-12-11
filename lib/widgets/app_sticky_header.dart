import '../core/app_settings.dart';
import '../platform/material_bridge.dart';

/// 顶部吸顶的总开关（1.9.125，外观页可关）。
///
/// 管两处：首页「搜索 + 筛选胶囊」、设置页四个分组标题。关掉就是
/// "跟着内容一起滚走"——和 1.8.7 之前那版行为一致。
bool stickyHeadersOf(BuildContext context) => appSettings.value.stickyHeaders;

/// 一块"钉在顶栏下面"的内容。
///
/// 1.8.7 试过一次首页吸顶，撤掉的原因是**没有底色**：卡片从胶囊底下露
/// 半截，切口边缘很脏。这里补的就是那一刀——
///
/// 1. 整块铺 `surface` 实色，滚过来的东西被干净地压住；
/// 2. 底部再挂 8dp 从 `surface` 到透明的渐隐，让切口是"化开"的，
///    不是硬边（和 `ScrollShade` 同一个手法，只是这里朝下）。
///
/// 高度必须自己给死：`SliverPersistentHeader` 没法问子组件要高度，
/// 写小了会直接裁掉输入框的下半截。调用点用 `appFieldHeight(context)`
/// 这类会跟着字号走的值来算，不要写死 56。
class AppStickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const AppStickyHeaderDelegate({
    required this.minExtent,
    required this.maxExtent,
    required this.surface,
    required this.child,
    this.fade = true,
    this.fadeHeight = 8,
    this.hairline = false,
    this.hairlineColor,
  });

  /// 钉住之后的高度（只留内容本身）。
  ///
  /// 两档相等 = 不折叠（首页搜索条要一直保持整块，折起来输入框会被裁）；
  /// 两档不等 = 折叠（设置页分组标题，滚动中把上面的 24dp 白吃掉）。
  @override
  final double minExtent;

  /// 还没滚动时的高度。含 [_fadeHeight]。
  @override
  final double maxExtent;

  final Color surface;

  final Widget child;

  /// 底部渐隐。设置页的分组标题用 false——那一条下面紧跟的是自己的行，
  /// 渐隐会把第一行标题漂白。
  final bool fade;

  /// 渐隐高度。8 只够"软一档"；被压住的是**带文字的行**时要给到 20
  /// （1.9.125 实拍：8dp 时列表第一行的标题像被刀切，20dp 才读成"淡出"）。
  final double fadeHeight;

  /// 底部再补一条 1px 发丝线（1.9.126）。
  ///
  /// 渐隐只能把"滚到这一层底下被压住的东西"化开一点，压不住的场景是
  /// **内容不够长、滚到底之后第一行还卡在这一层下面**：那时没有滚动量，
  /// 渐隐始终是一张不透明的面子，第一行的标题就从这一层的下沿被生生截断
  /// （「番茄牛腩汤」只剩半截，实拍）。补一条 1px 线，这一段就读成
  /// "固定的条到底了"，而不是"字被切了"。
  final bool hairline;

  /// 发丝线颜色。不给就用 `surface` 混一点自身的墨色，深浅两档都不刺眼。
  final Color? hairlineColor;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final h = (maxExtent - shrinkOffset).clamp(minExtent, maxExtent);
    // 线和渐隐都从 h 里扣，调用点不用为了这 1px 再改高度。
    final lineH = hairline ? 1.0 : 0.0;
    return Column(
      children: [
        SizedBox(
          height: h - (fade ? fadeHeight : 0) - lineH,
          child: ColoredBox(color: surface, child: child),
        ),
        if (fade)
          SizedBox(
            height: fadeHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [surface, surface.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        if (hairline)
          SizedBox(
            height: lineH,
            width: double.infinity,
            child: ColoredBox(
              color: hairlineColor ?? surface.withValues(alpha: 0.08),
            ),
          ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant AppStickyHeaderDelegate old) =>
      old.minExtent != minExtent ||
      old.maxExtent != maxExtent ||
      old.surface != surface ||
      old.fade != fade ||
      old.fadeHeight != fadeHeight ||
      old.hairline != hairline ||
      old.hairlineColor != hairlineColor ||
      old.child != child;
}
