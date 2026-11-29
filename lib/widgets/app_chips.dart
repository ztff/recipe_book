import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

/// 标签/筛选用的小胶囊（Material 的 ChoiceChip / FilterChip / InputChip /
/// ActionChip）。
///
/// 对外仍然收 `Widget label`，跟 Material 一致，所以调用点不用把
/// `Text(...)` 拆开改写；进去之前取一下纯文字 —— M3E 的 chip 只认
/// `String`，也不支持 visualDensity / labelStyle 这类逐点微调。
/// 代价是标签字号统一走 M3E 的 labelLarge（14），比原来那些
/// `fontSize: 12` 的胶囊大一号，高度统一 32dp。
class AppChoiceChip extends StatelessWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.leading,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final onSelected = this.onSelected;
    return M3EChip(
      type: M3EChipType.filter,
      label: _chipText(label),
      selected: selected,
      leading: leading,
      onPressed: onSelected == null ? null : () => onSelected(!selected),
    );
  }
}

/// 多选筛选用的胶囊。跟 [AppChoiceChip] 在 M3E 里是同一个组件（filter），
/// 分开只是为了调用点读起来仍然是"筛选"。
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.leading,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final onSelected = this.onSelected;
    return M3EChip(
      type: M3EChipType.filter,
      label: _chipText(label),
      selected: selected,
      leading: leading,
      onPressed: onSelected == null ? null : () => onSelected(!selected),
    );
  }
}

/// 可以点掉的小胶囊（Material 的 InputChip），比如编辑页里的标签。
class AppInputChip extends StatelessWidget {
  const AppInputChip({
    super.key,
    required this.label,
    this.onDeleted,
    this.onPressed,
    this.selected = false,
    this.leading,
  });

  final Widget label;
  final VoidCallback? onDeleted;
  final VoidCallback? onPressed;
  final bool selected;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return M3EChip(
      type: M3EChipType.input,
      label: _chipText(label),
      selected: selected,
      leading: leading,
      onPressed: onPressed,
      onDeleted: onDeleted,
    );
  }
}

/// 触发一个动作的小胶囊（Material 的 ActionChip）。
class AppAssistChip extends StatelessWidget {
  const AppAssistChip({
    super.key,
    required this.label,
    this.onPressed,
    this.leading,
  });

  final Widget label;
  final VoidCallback? onPressed;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return M3EChip(
      type: M3EChipType.assist,
      label: _chipText(label),
      leading: leading,
      onPressed: onPressed,
    );
  }
}

/// 从 Text 里取纯文字。M3E 的 chip 不收 Widget，只能退一步。
String _chipText(Widget label) {
  if (label is Text) {
    final data = label.data;
    if (data != null) return data;
    final span = label.textSpan;
    if (span != null) return span.toPlainText();
  }
  throw ArgumentError(
    'App*Chip 的 label 只能是 Text：M3E 的 chip 只收纯文字',
  );
}
