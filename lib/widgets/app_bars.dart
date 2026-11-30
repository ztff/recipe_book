import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import 'app_controls.dart';

/// 四个 tab 根页共用的顶栏：宋体 30 的双行大标题、实色底、没有返回键。
///
/// 1.8.98（方案 B2）：此前只有首页是 30，另外三页走 M3E 默认的 22——而设置页
/// 那几行的行标题就是 20，22 只比它大 2 号，压不住行，整页读起来像表格。
/// 四个根页统一到 30 之后，"翻到哪一页都在同一本书里"。
///
/// 三个要点：
/// - 30 号塞进 64 的单行栏会顶到状态栏，所以 `large: true`（112dp 双行，滚动
///   自己收回单行）；
/// - 必须是实色底：M3E 默认透明，列表滚起来会从标题底下穿过去；
/// - tab 根页永远没有上一层可退，`back: false` 写死（1.7.42 实测出现过返回键）。
M3EAppBar appTabBar(
  BuildContext context, {
  required String title,
  List<Widget> actions = const <Widget>[],
}) {
  final scheme = Theme.of(context).colorScheme;
  // 收起之后是 64dp 的单行栏，上下内边距 8 + 12，只剩 44dp 给这一行。
  // 30 号在 135% 字号下光字面就有 40.5dp，行高按 1.1 会算成 44.55dp——
  // 320dp 窄屏 + 大字号实测溢出 1px（`pick_and_random_test.dart` 抓到）。
  // 所以行高按"还剩多少"倒推，封顶 1.1：字号一点没动，只是行盒收紧。
  final double scale = MediaQuery.textScalerOf(context).scale(1.0);
  final double lineHeight =
      (43 / (AppType.display * scale)).clamp(1.0, 1.1);
  return appTopBar(
    context,
    title: title,
    titleStyle: TextStyle(
      fontSize: AppType.display,
      height: lineHeight,
      // 1.8.92：全站唯一一处宋体，只给这四个根页的"书名"。
      // 'serif' 走系统字体族，Android 上落到 Noto Serif CJK，不额外打包字库。
      fontFamily: 'serif',
      fontWeight: FontWeight.w600,
      letterSpacing: -0.8,
      color: scheme.onSurface,
    ),
    large: true,
    backgroundColor: scheme.surface,
    back: false,
    actions: actions,
  );
}

/// 页面顶栏。
///
/// 内部是 [M3EAppBar.top]（实现了 `PreferredSizeWidget`，可以直接给
/// `Scaffold.appBar`）。跟 Material 的 `AppBar` 有两处行为不同，这里补齐：
///
/// - M3E 默认 **不** 自动加返回键（`automaticallyImplyLeading = false`），
///   所以要按「能否 pop」自己塞一个；
/// - 标题只收一行，长菜名会截断而不是把 actions 挤走。
M3EAppBar appTopBar(
  BuildContext context, {
  required String title,
  String? subtitle,
  List<Widget> actions = const <Widget>[],
  bool back = true,
  bool centerTitle = false,
  M3EAppBarVariant variant = M3EAppBarVariant.small,
  Widget? leading,
  double? toolbarHeight,
  TextStyle? titleStyle,
  /// 顶栏底色。M3E 默认是透明的（给"图上浮栏"那种用法留的），
  /// 列表页整页滚动时透明栏会让卡片从标题底下穿过去，必须给实色。
  Color? backgroundColor,
  /// 双行大标题栏（滚动时自己收回单行）。大标题要占的位置它自带，
  /// 调用点不用再折腾 toolbarHeight。
  bool large = false,
}) {
  final bool canPop = back && Navigator.of(context).canPop();
  return M3EAppBar.top(
    backgroundColor: backgroundColor,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: titleStyle,
    ),
    subtitleText: subtitle,
    actions: actions.isEmpty ? null : actions,
    centerTitle: centerTitle,
    variant: large ? M3EAppBarVariant.mediumFlexible : variant,
    toolbarHeight: toolbarHeight,
    leading: leading ??
        (canPop
            ? AppIconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: '返回',
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null),
  );
}
