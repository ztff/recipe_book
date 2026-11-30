import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import 'app_controls.dart';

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
