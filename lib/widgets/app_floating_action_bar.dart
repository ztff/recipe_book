import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

/// 独立页底部的操作条：浮起来是一枚胶囊，关掉就是贴着页尾的一组按钮。
///
/// 1.9.125 新增。管两处——详情页「加清单 / 开始烹饪」、烹饪模式
/// 「上一步 / 下一步」。它们共同点：**底部没有主导航栏**（那是 tab 页才有的），
/// 所以浮起来不会叠成两条。
///
/// 三条边界，都是踩过的：
/// - **tab 页不许用**。选菜 / 采购清单底下就是主壳胶囊，再浮一条就是
///   "双层下巴"（`ui-framework.md` §7.33 最后一条）。那两页继续走通栏 + 顶线。
/// - **不要给这层做玻璃**。详情页和烹饪模式的底条下方是空纸（`extendBody`
///   只把内容送到底条之下，底条自己是不透明的一枚），`BackdropFilter` 糊的
///   是一张空纸，看不出效果，白烧一次全屏重绘。要玻璃得先保证"底下真有东西
///   在动"——这条判据在 `bottom_bar.dart` 里写着。
/// - **圆角用 [AppRadius.pill]**，不用半高：内容高度由里面的按钮决定
///   （详情页 52、烹饪模式跟着字号长），写死半高会在 135% 字号下变成圆角矩形。
class AppFloatingActionBar extends StatelessWidget {
  const AppFloatingActionBar({
    super.key,
    required this.child,
    this.floating = true,
    this.insetX = AppSpace.page,
  });

  final Widget child;

  /// false = 退回裸按钮（无底色、无描边、无影），四周仍留同样的白。
  final bool floating;

  /// 左右留白。默认取页面边距 20，跟正文同一条竖线。
  final double insetX;

  /// 这一条实际占掉的高度（含底部手势条），页面据此给内容让位。
  static double clearanceOf(BuildContext context, {bool floating = true}) =>
      contentHeightOf(floating: floating) +
      MediaQuery.viewPaddingOf(context).bottom;

  /// 不含底部手势条的那一份高度（1.9.126）。
  ///
  /// 存在的理由：`AppBottomBarInset` 要的是"提示条往上让多少"，那一层
  /// 自己已经处理过 `viewPadding`，再含一次手势条就会多让一条。
  /// 1.9.125 之前详情页这里写的是字面量 88 / 72，两处各算各的，
  /// 改 [_kBodyHeight] 就漂。
  ///
  /// 悬浮态 = 上白 8 + 胶囊 68 + 下白 12 = 88；
  /// 贴底态 = 上白 8 + 裸按钮 52 + 下白 12 = 72。
  static double contentHeightOf({bool floating = true}) =>
      AppSpace.sm +
      (floating ? _kBodyHeight : _kButtonHeight) +
      AppSpace.barInsetBottom;

  /// 胶囊内容高：按钮 52 + 上下各 8。135% 字号下按钮会长，这里按"最小"
  /// 算——只是给页面留白用的下限，少了这一点不会把内容压住。
  static const double _kBodyHeight = 68;

  /// 关掉悬浮时里面那组裸按钮的高度（详情页 52，烹饪模式跟着字号长，
  /// 这里同样只取下限）。
  static const double _kButtonHeight = 52;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        insetX,
        AppSpace.sm,
        insetX,
        AppSpace.barInsetBottom + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: floating
          ? Container(
              // 测试用：整枚胶囊的几何 / 圆角 / 底色都按这个 key 取。
              key: const ValueKey('floating-action-bar'),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.9),
                  width: 1,
                ),
                // 全站第二条阴影（第一条是底栏胶囊）。1.9.125 之前写着
                // "全站只有一条阴影"，那条判断的前提是"只有一个东西浮在
                // 所有内容之上"；现在有三个（底栏 + 两个独立页的操作条），
                // 共同点是"它们都盖在内容上、随时可按"，判据没变、个数变了。
                boxShadow: AppShadows.card,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.sm,
                ),
                child: child,
              ),
            )
          : child,
    );
  }
}

/// 这一条要不要浮：读设置。
///
/// 单独抽出来是为了让调用点只写一行 `floatingActionBar(context)`，
/// 不在页面里再拼一次默认值。
bool floatingActionBarOf(BuildContext context) =>
    appSettings.value.floatActionBar;
