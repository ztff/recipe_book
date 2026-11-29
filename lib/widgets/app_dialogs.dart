import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_text.dart';

/// 弹窗的统一出口。
///
/// `showAppDialog` 的参数跟 Flutter 的 `showDialog` 一样（`context:` +
/// `builder:` + `barrierDismissible:`），所以调用点只改函数名；里面换成
/// M3E 的弹窗：标题固定在上方、内容区自己滚、按钮排在底部。

/// 打开一个 M3E 弹窗。
Future<T?> showAppDialog<T>({
  required BuildContext context,
  bool barrierDismissible = true,
  required WidgetBuilder builder,
}) {
  return M3EDialog.show<T>(
    context,
    barrierDismissible: barrierDismissible,
    dialog: Builder(builder: builder),
  );
}

/// 弹窗本体（Material 的 AlertDialog）。
///
/// M3E 的标题只收纯文字，所以 [title] 里传的 `Text` 会被取出字符串 ——
/// 标题上的自定义样式会丢，这是 1.7.40 里唯一必须接受的降级。
class AppAlertDialog extends StatelessWidget {
  const AppAlertDialog({
    super.key,
    required this.title,
    this.content,
    this.actions = const <Widget>[],
    this.icon,
  });

  final Widget title;
  final Widget? content;
  final List<Widget> actions;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    return M3EDialog(
      title: plainTextOf(title),
      icon: icon,
      content: content,
      actions: actions,
    );
  }
}
