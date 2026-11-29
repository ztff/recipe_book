import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design_tokens.dart';

/// 输入框与分段按钮的统一出口。

/// 单行/多行输入框（Material 的 TextField）。
///
/// M3E 的输入框不要 `InputDecoration`：标签、占位符、前后图标都是一等参数，
/// 所以这里把原来 `InputDecoration(...)` 里的东西摊平成具名参数。原来靠
/// `enabledBorder` 之类做的逐点边框在 M3E 里没有对应物，那几处保持了
/// Material 的实现（见 recipe_edit_page 里的用料名和步骤正文）。
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.leading,
    this.trailing,
    this.supportingText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.textInputAction,
    this.variant = M3ETextFieldVariant.filled,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Material 的 labelText。
  final String? label;

  /// Material 的 hintText。
  final String? hint;
  final Widget? leading;
  final Widget? trailing;
  final String? supportingText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final TextInputAction? textInputAction;
  final M3ETextFieldVariant variant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 默认的 filled 是「上方两角圆 + 底下一根激活线」，那是 Material 的样子；
    // 跟旁边的 AppSelectField（圆角 12 的填充块）摆一起显得两套东西
    // （1.7.42 实测）。这里统一成圆角方块、去掉底部激活线。
    final theme = M3ETextFieldTheme(
      filledShape: BorderRadius.circular(AppRadius.control),
      outlinedShape: BorderRadius.circular(AppRadius.control),
      activeIndicatorWidth: 0,
      focusActiveIndicatorWidth: 0,
      colors: M3ETextFieldColorTheme(
        containerColor: WidgetStatePropertyAll<Color?>(
          scheme.surfaceContainerHighest,
        ),
        activeIndicatorColor: const WidgetStatePropertyAll<Color?>(
          Colors.transparent,
        ),
      ),
    );
    return M3ETextField(
      theme: theme,
      controller: controller,
      focusNode: focusNode,
      label: label,
      placeholder: hint,
      leading: leading,
      trailing: trailing,
      supportingText: supportingText,
      errorText: errorText,
      maxLines: maxLines,
      minLines: minLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: obscureText,
      textInputAction: textInputAction,
      variant: variant,
    );
  }
}

/// 分段选择（Material 的 SegmentedButton）。
///
/// 段数 M3E 也限制在 2~5 段，正好和我们的用法一致。
class AppSegmentedButton<T> extends StatelessWidget {
  const AppSegmentedButton({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.showSelectedIcon = false,
    this.multiSelect = false,
  });

  final List<M3ESegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>> onSelectionChanged;
  final bool showSelectedIcon;
  final bool multiSelect;

  @override
  Widget build(BuildContext context) {
    return M3ESegmentedButton<T>(
      segments: segments,
      selected: selected,
      onSelectionChanged: onSelectionChanged,
      showSelectedIcon: showSelectedIcon,
      multiSelect: multiSelect,
    );
  }
}
