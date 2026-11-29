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
/// [bottomInset] 用来把提示条抬起来。原来的 `ScaffoldMessenger` 会自动避开
/// `Scaffold.bottomNavigationBar`，M3E 的提示条直接贴在 Overlay 底部，页面
/// 自己有底部操作栏时会被压住（1.7.42 实测：菜谱页的「加清单 / 开始烹饪」）。
///
/// [context] 只在拿不到根导航时兜底用（比如单页测试里只 pump 了一个
/// `MaterialApp`，没有挂 [rootNavigatorKey]）。
void appSnack(
  String message, {
  BuildContext? context,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
  double bottomInset = 0,
}) {
  final BuildContext? host = _snackHostContext(context);
  if (host == null) return;
  final double inset = bottomInset > 0 ? bottomInset : appBottomBarInset;
  Widget bar = M3EComponentTheme(
    builder: (BuildContext context) => M3ESnackbar(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    ),
  );
  if (inset > 0) {
    // 提示条是 overlay 里的 Positioned + Align(bottom)，包一层下内边距
    // 就能把它整体抬起来。底栏高度是「内容高度」，而提示条自己已经离屏幕
    // 底有一段（主题的 overlayBottomInset + 系统手势区），所以这里只要补
    // 「底栏高度 - 已有那段」再多留 8 的缝，否则会飘得比底栏高出一大截
    // （1.7.42 实测：直接加满 72，提示条离按钮空了 45dp）。
    final double base = M3ETheme.of(host).snackBarTheme.overlayBottomInset +
        M3ESafeArea.overlayBottomOf(host);
    final double extra = inset + 8 - base;
    if (extra > 0) {
      bar = Padding(padding: EdgeInsets.only(bottom: extra), child: bar);
    }
  }
  M3ESnackbar.defaultController.present(
    host,
    duration: duration,
    child: bar,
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

/// 页面自带底部操作栏时，把栏高登记给提示条。
///
/// Material 的 `ScaffoldMessenger` 会自动避开 `bottomNavigationBar`，M3E 的
/// 提示条直接贴在 Overlay 底部，页面自己有底栏时会被压住。页面把 `Scaffold`
/// 包一层这个（高度填底栏的内容高度，不含系统手势区——那块提示条自己会算），
/// [appSnack] 就会把提示条抬上去。
///
/// 这里不用 `InheritedWidget`：提示条是从按钮回调里弹的，回调拿到的 context
/// 是页面自己的（在 `build` 返回的这层**上面**），`dependOnInheritedWidgetOfExactType`
/// 永远找不到自己 build 出来的继承组件 —— 1.7.42 实测 inset 一直是 0，
/// 提示条照样压按钮。改成挂载时全局登记、卸载时撤销，按挂载顺序取最上层那个。
class AppBottomBarInset extends StatefulWidget {
  const AppBottomBarInset({
    super.key,
    required this.height,
    required this.child,
  });

  /// 底部操作栏的内容高度（dp）。
  final double height;

  final Widget child;

  @override
  State<AppBottomBarInset> createState() => _AppBottomBarInsetState();
}

class _AppBottomBarInsetState extends State<AppBottomBarInset> {
  @override
  void initState() {
    super.initState();
    _barInsets[this] = widget.height;
  }

  @override
  void didUpdateWidget(AppBottomBarInset oldWidget) {
    super.didUpdateWidget(oldWidget);
    _barInsets[this] = widget.height;
  }

  @override
  void dispose() {
    _barInsets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 已挂载的底栏高度，按挂载顺序排（Map 保插入序），最后一个是最上层页面。
final Map<Object, double> _barInsets = <Object, double>{};

/// 当前最上层页面的底栏高度；没有底栏就是 0。
double get appBottomBarInset =>
    _barInsets.isEmpty ? 0 : _barInsets.values.last;
