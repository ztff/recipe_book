import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

/// 根导航的 key，挂在 `MaterialApp.navigatorKey` 上。
///
/// 提示条（M3E 的 Snackbar）要在 Overlay 上弹，而 `Overlay.of` 是从**下面**
/// 往上找的——拿 Overlay 自己的 context 去找会报「No Overlay widget found」。
/// 所以这里另外留一个「一定在 Overlay 下面」的 key（挂在常驻的主框架上）。
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// 常驻主框架的 key，见 [rootNavigatorKey] 的说明。它一直是挂着的，
/// 后台线程收菜谱时没有页面 context 也能借它弹提示。
final GlobalKey appHomeKey = GlobalKey(debugLabel: 'appHome');

/// 弹一条提示。
///
/// 和原来 `ScaffoldMessenger.showSnackBar` 的行为对齐：
/// - 新的提示会顶掉正在显示的旧提示（M3E 的 controller 一次只留一条）；
/// - 默认 4 秒，带「撤销」这种操作的由调用方自己给足够的时间（通常 8 秒）；
/// - 后台线程（比如收到别人发来的菜谱）也能弹，不一定要有页面 context。
///
/// [context] 只在拿不到根导航时兜底用（比如单页测试里只 pump 了一个
/// `MaterialApp`，没有挂 [rootNavigatorKey]）。
void appSnack(
  String message, {
  BuildContext? context,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final BuildContext? host = _snackHostContext(context);
  if (host == null) return;
  M3ESnackbar.show(
    host,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
  );
}

/// 收掉正在显示的提示（页面销毁时用，免得提示条跟着活到别的页面）。
void appSnackClear() {
  M3ESnackbar.defaultController.dismiss();
}

BuildContext? _snackHostContext(BuildContext? preferred) {
  if (preferred != null && preferred.mounted) return preferred;
  final BuildContext? home = appHomeKey.currentContext;
  if (home != null && home.mounted) return home;
  return null;
}
