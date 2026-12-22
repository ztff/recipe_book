import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import 'smooth.dart';

/// 输入框与分段按钮的统一出口。

/// 输入框的实际高度（跟着 textScaler 走）。旁边如果要摆同样高的自绘方块
/// （比如编辑页用料行的「单位」盒子），用这个值对齐，别写死 56。
double appFieldHeight(BuildContext context) {
  final double scale = MediaQuery.textScalerOf(context)
      .scale(1.0)
      .clamp(1.0, 2.0);
  return 56 + (scale - 1) * 28;
}

/// 单行/多行输入框（Material 的 TextField）。
///
/// M3E 的输入框不要 `InputDecoration`：标签、占位符、前后图标都是一等参数，
/// 所以这里把原来 `InputDecoration(...)` 里的东西摊平成具名参数。
/// 1.7.43 起「识别没把握」那种逐点提示改成了换整块底色（[tint]），不再走
/// Material 的 `enabledBorder`。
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
    this.tint,
    this.borderless = false,
    this.textStyle,
    this.horizontalPadding,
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

  /// null = 不限行数（多行正文）。
  final int? maxLines;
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

  /// 整块底色，用来标「这行识别得没把握」这类状态；不传就走默认。
  final Color? tint;

  /// 不要底色也不要边框（编辑页步骤正文那种「直接写在卡片上」的场合）。
  final bool borderless;

  /// 输入文字的样式（字号 / 行高 / 字重 / 字距）。不传沿用 M3E 基线 bodyLarge（16/24/0.5）。
  final TextStyle? textStyle;

  /// 输入文字左右各让出多少（M3E 默认 16）。1.9.135：编辑页步骤正文要跟
  /// 详情页步骤正文同宽同折行，由调用方按「屏宽 − 72」反推出补偿值。
  final double? horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // M3E 的容器是写死的 56dp 高、上下各 8dp 内边距，字号放大后它不跟着长：
    // 135% 下「标签 + 值」两行塞不进 56dp，字就贴着底边（1.7.44 实拍）。
    // 这里按 textScaler 把高度和内边距一起顶上去。
    final double scale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 2.0);
    // 默认的 filled 是「上方两角圆 + 底下一根激活线」，那是 Material 的样子；
    // 跟旁边的 AppSelectField（圆角 12 的填充块）摆一起显得两套东西
    // （1.7.42 实测）。这里统一成圆角方块、去掉底部激活线。
    final theme = M3ETextFieldTheme(
      containerHeight: appFieldHeight(context),
      verticalPadding: 8 * scale,
      horizontalPadding: horizontalPadding ?? 16,
      inputTextStyle: textStyle,
      // 1.8.7：圆角从 12 放到 16。
      filledShape: BorderRadius.circular(AppRadius.field),
      outlinedShape: BorderRadius.circular(AppRadius.field),
      activeIndicatorWidth: 0,
      focusActiveIndicatorWidth: 0,
      colors: M3ETextFieldColorTheme(
        // 底色不再由输入框自己画：统一交给外面那层「白纸 + 发丝边」，
        // 输入框这层保持透明，看起来才和卡片是同一套材质。
        containerColor: const WidgetStatePropertyAll<Color?>(
          Colors.transparent,
        ),
        activeIndicatorColor: const WidgetStatePropertyAll<Color?>(
          Colors.transparent,
        ),
      ),
    );
    final field = M3ETextField(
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
    if (borderless) return field;
    return Container(
      // 1.8.94：外壳用平滑圆角（squircle）。M3E 的内胆只收圆弧，好在它底色
      // 是全透明的，真正被看见的圆角就是外面这一层，两者不冲突。
      decoration: smoothDecoration(
        // 1.9.124（批二 U07 修正）：这一档原来写的是 surfaceContainerLowest，
        // 是六档里的最低一级——深色下比纸面（#14100C）还暗（#0E0B08），
        // 页面上看着像"挖下去的一块"。M3 的 filled 文本框规定用
        // surfaceContainerHighest（浅色下比纸暗一档、深色下比纸亮一档，
        // 方向随主题翻），M3E 自己的 m3e_text_field_color_theme 也是这一档。
        // 回到容器档后，这块才和卡片一样是"贴在纸上的"，不再是坑。
        color: tint ?? scheme.surfaceContainerHighest,
        radius: AppRadius.field,
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.9),
          width: 1,
        ),
      ),
      child: field,
    );
  }
}

/// 带初始值、自己管控制器的输入框。
///
/// 以前这些位置用的是 Material 的 `TextFormField`（`initialValue:`）：它替我们
/// 管控制器，所以弹窗退场动画期间重建也不会「used after dispose」。M3E 的
/// `M3ETextField` 只收 controller，这里就用一个 StatefulWidget 把 controller
/// 的生命周期绑到自己的 State 上，效果一样，样式回到统一的那一套。
class AppFormField extends StatefulWidget {
  const AppFormField({
    super.key,
    this.initialValue = '',
    this.label,
    this.hint,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.tint,
    this.borderless = false,
  });

  final String initialValue;
  final String? label;
  final String? hint;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final Color? tint;
  final bool borderless;

  @override
  State<AppFormField> createState() => _AppFormFieldState();
}

class _AppFormFieldState extends State<AppFormField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: _controller,
      label: widget.label,
      hint: widget.hint,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      autofocus: widget.autofocus,
      tint: widget.tint,
      borderless: widget.borderless,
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
