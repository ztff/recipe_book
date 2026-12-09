import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../core/motion.dart';
import 'press_scale.dart';
import 'widget_text.dart';

/// 卡片、列表项这类"容器"的统一出口。
///
/// 1.7.40 起底层是 M3E：卡片是 filled 面色 + 20 圆角，列表项自带
/// headline / supportingText / leading / trailing 的排版和按压反馈。
/// 和 chip 一样，M3E 的列表项只收纯文字，wrapper 内部从 `Text` 里取。

/// 卡片（Material 的 Card）。原来那些 `color: surfaceContainerLow` +
/// `elevation: 0` 的用法，换成 M3E 的 filled 面色，观感一致。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.child,
    this.color,
    this.margin,
    this.elevation,
    this.clipBehavior = Clip.antiAlias,
    this.onPressed,
    this.border,
    this.borderRadius,
  });

  final Widget? child;
  final Color? color;

  /// Material 的 margin 在 M3E 里没有对应参数，外面套一层 Padding。
  final EdgeInsetsGeometry? margin;
  final double? elevation;
  final Clip clipBehavior;
  final VoidCallback? onPressed;

  /// 描边（Material 的 `shape: RoundedRectangleBorder(side: ...)`）。
  final BorderSide? border;

  /// 覆盖默认圆角（默认走 AppRadius.card）。
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 兼容层：全站有十几处历史上显式传了 `color: surfaceContainerLow`。
    // 1.8.7 把卡片默认色抬成「纸白」，这些旧值统一按默认处理——否则屏幕上
    // 一半是白纸卡、一半是米色卡，比原来的统一米色更难看。
    final Color? resolved = color == scheme.surfaceContainerLow ? null : color;
    final card = M3ECard(
      variant: M3ECardVariant.filled,
      color: resolved,
      elevation: elevation,
      clipBehavior: clipBehavior,
      borderRadius: BorderRadius.circular(borderRadius ?? AppRadius.card),
      // 1.8.7：卡片和纸面只差一点点明度，全靠这根发丝线立住边界。
      // 调用点自己传了描边就听调用点的。
      border:
          border ??
          BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.8),
            width: 1,
          ),
      // Material 的 Card 自己不占内边距，内容都是调用点自己套 Padding。
      // M3E 默认会加一圈内边距，这里归零，否则像选菜卡片这种算好高度的
      // 内容会溢出来。
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: child,
    );
    final margin = this.margin;
    // 可点的卡片补一层按下缩放（1.9 P1）。卡片面积大，幅度只能给到 0.99，
    // 再大就是整块在晃；真正的"厚度变化"由卡片的 pressed 高度负责（见 theme）。
    final Widget content = onPressed == null
        ? card
        : PressScale(scale: AppMotion.cardPressScale, child: card);
    return margin == null ? content : Padding(padding: margin, child: content);
  }
}

/// 列表项（Material 的 ListTile）。
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.enabled = true,
    this.contentPadding,
    this.dense = false,
    this.semanticLabel,
  });

  final Widget? title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final bool enabled;
  final EdgeInsetsGeometry? contentPadding;

  /// 紧凑档（原来 Material 的 `dense: true`）。M3E 没有 dense，对应的
  /// 是 baseline 观感：8dp 上下内边距、24dp 图标、方角，最接近原来的密度。
  final bool dense;

  /// 读屏用的整行标签（1.9.111）。
  ///
  /// 数据与备份页那五行以前在 TalkBack 里是空的：`M3EListItem` 把
  /// headline/supportingText 当普通文本画出来，没有往语义树上写，
  /// `uiautomator dump` 里整页只剩「清空全部数据」「接收附近设备」两个节点。
  /// 给了这个值才在外面补一层 `Semantics`，没给就保持原样。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final subtitle = this.subtitle;
    final item = M3EListItem(
      headline: title == null ? '' : plainTextOf(title),
      supportingText: subtitle == null ? null : plainTextOf(subtitle),
      leading: leading,
      trailing: trailing,
      onTap: onTap,
      selected: selected,
      enabled: enabled,
      appearance: dense ? M3EListAppearance.baseline : null,
    );
    final contentPadding = this.contentPadding;
    final body = contentPadding == null
        ? item
        : Padding(padding: contentPadding, child: item);
    final semanticLabel = this.semanticLabel;
    if (semanticLabel == null) return body;
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      container: true,
      // 子节点自己也会报一次 headline/supportingText，不排掉的话 dump 里是
      // 两个同 bounds 的节点（读屏会念两遍）。这层只是"整行一个按钮"，
      // 里面的字已经拼进 label 了。
      excludeSemantics: true,
      child: body,
    );
  }
}

/// 带开关的列表项（Material 的 SwitchListTile）。开关换成了 M3E 的样式，
/// 但仍然是整行不响应、只有开关响应 —— 和原来一致。
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leading,
    this.contentPadding,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
      title: title,
      subtitle: subtitle,
      leading: leading,
      contentPadding: contentPadding,
      trailing: M3ESwitch(value: value, onChanged: onChanged),
    );
  }
}

/// 卡片下面那行小字。
///
/// 1.9.65 起：需要说满一整句的说明写在这里，不要塞进列表项的副标题。
/// M3E 的列表项把副标题写死在 `maxLines: 2`（`m3e_lists.dart` L517-527），
/// 135% 字号下列内只剩十来字的宽度，二十字以上的话必被省略号吃掉半句。
/// 卡片外面是整幅宽、自然换行，多长都放得下。
class AppNote extends StatelessWidget {
  const AppNote(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.only(left: 4, top: 8),
  });

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppType.caption,
          height: 1.6,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 卡片里自己拼的一行，第二行说明用它。
///
/// `AppListTile` 的说明由 M3E 列表给，是 bodyMedium（14）+ `onSurfaceVariant`；
/// 而自己拼的行（图标 + 标题 + 说明）一直手写 `bodySmall`（12）。同一张卡片里
/// 上下两行说明差两档，135% 下更显眼（1.9.67 外观页「减少视觉效果」那行）。
/// 自己拼行时用这个，不要再手写 bodySmall。
TextStyle appRowSubtitle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return Theme.of(context).textTheme.bodyMedium!.copyWith(
    color: scheme.onSurfaceVariant,
  );
}

/// 页面顶部那行说明（"这个页面在调什么"）。
///
/// 1.9.66 起：说明文字只有两种写法——页面顶部的 `AppIntro`、卡片下面的
/// `AppNote`。此前各页各写一套：字号从 11.5 到 15、颜色在 `outline` 和
/// `onSurfaceVariant` 之间、还有一处再乘 0.8 透明度，135% 下那几行灰得几乎看不见。
class AppIntro extends StatelessWidget {
  const AppIntro(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.only(left: 4, bottom: 12),
  });

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppType.body,
          height: 1.5,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
