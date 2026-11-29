import 'package:material_ui/material_ui.dart';

/// 从一个 Widget 里取出纯文字。
///
/// M3E 的 chip、列表项只收 `String`，不像 Material 收 `Widget`。界面上写的
/// 基本都是一个 `Text`，所以这里统一拆一下；遇到真不是 Text 的情况（比如
/// 里面塞了 Slider）就明确报错，别把布局问题藏成静默的变形。
String plainTextOf(Widget widget) {
  if (widget is Text) {
    final data = widget.data;
    if (data != null) return data;
    final span = widget.textSpan;
    if (span != null) return span.toPlainText();
  }
  throw ArgumentError(
    '这里只收 Text：M3E 的 chip / 列表项只认纯文字，别塞 Slider 之类的控件',
  );
}
