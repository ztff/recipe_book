import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import '../core/motion.dart';
import 'press_scale.dart';
import 'widget_text.dart';

/// M3E 没有「只展示、不能点」的胶囊：`onPressed` 为 null 就被当成 disabled，
/// 标签色直接压到 38% 白，米色底上基本看不清。所以展示用的胶囊走
/// 「给个空回调让它按正常态上色 + 外面包一层 IgnorePointer 让它点不动」——
/// 既不会画出按下去的水波纹，也不会骗人说这里能点。
void _noop() {}

Widget _chipSurface({required bool interactive, required Widget child}) {
  return interactive ? child : IgnorePointer(child: child);
}

/// 胶囊的按压与选中反馈（1.9 P1）。
///
/// M3E 的 chip 选中是直接换色、没有过渡，点起来像开关灯。外面补两层：
/// - [PressScale] 0.96：按下时缩一点，和按钮同一套手感；
/// - [SelectionPop]：选中那一瞬间顶到 1.045 再回来，把"被按了"和"变了"
///   连成同一个动作。
///
/// 纯展示的胶囊（`interactive == false`）两层都不生效，保持完全静止。
Widget _chipFeedback({
  required bool selected,
  required bool interactive,
  required Widget child,
}) {
  return SelectionPop(
    selected: selected,
    child: PressScale(
      scale: AppMotion.chipPressScale,
      enabled: interactive,
      child: child,
    ),
  );
}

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
    return _chipSurface(
      interactive: onSelected != null,
      child: _chipFeedback(
        selected: selected,
        interactive: onSelected != null,
        child: M3EChip(
          type: M3EChipType.filter,
          label: plainTextOf(label),
          selected: selected,
          leading: leading,
          onPressed: () => onSelected?.call(!selected),
        ),
      ),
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
    return _chipSurface(
      interactive: onSelected != null,
      child: _chipFeedback(
        selected: selected,
        interactive: onSelected != null,
        child: M3EChip(
          type: M3EChipType.filter,
          label: plainTextOf(label),
          selected: selected,
          leading: leading,
          onPressed: () => onSelected?.call(!selected),
        ),
      ),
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
    return _chipFeedback(
      selected: selected,
      interactive: onPressed != null || onDeleted != null,
      child: M3EChip(
        type: M3EChipType.input,
        label: plainTextOf(label),
        selected: selected,
        leading: leading,
        onPressed: onPressed,
        onDeleted: onDeleted,
      ),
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
    final onPressed = this.onPressed;
    return _chipSurface(
      interactive: onPressed != null,
      child: _chipFeedback(
        selected: false,
        interactive: onPressed != null,
        child: M3EChip(
          type: M3EChipType.assist,
          label: plainTextOf(label),
          leading: leading,
          onPressed: onPressed ?? _noop,
        ),
      ),
    );
  }
}
