import 'package:material_3_expressive/material_3_expressive.dart';

import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import 'app_controls.dart';
import 'smooth.dart';

/// 一个「选一项」的入口：点开是 M3E 的弹出菜单。
///
/// 以前这些位置用的是 Material 的 `DropdownButton` / `DropdownButtonFormField`，
/// 换到 M3E 后有两个选择：用 M3E 自带的 dropdown（选中的项会变成一个 chip
/// 摆在字段里），或者像这里一样「字段/小按钮 + 弹出菜单」。选后者是因为
/// dropdown 的 chip 字段自带一整套宽度与间距，塞进列表项尾部或者一行 Wrap
/// 里都会把旁边的控件挤变形，而弹出菜单没有这个包袱。
///
/// 选项用 `(值, 显示文字)` 的列表给，跟项目里 `kSortOptions` 这类常量的写法一致。
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.hint,
    this.enabled = true,
  });

  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  /// 字段内的小标题（对齐 M3E 输入框：小字在上、正文在下）。
  final String? label;

  /// 没有任何匹配项时占位。
  final String? hint;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = _labelOf(value) ?? hint ?? '';
    return M3EMenu(
      anchorBuilder: (context, open) => AppTappable(
        borderRadius: BorderRadius.circular(AppRadius.field),
        onTap: enabled ? open : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          // 1.9.124（批二 U07，同日修正）：这里最初从 surfaceContainerHighest
          // 实底 + 圆角 12 改成"纸底 + 发丝边 + 圆角 16"，想和输入框讨同一套皮——
          // 但输入框那一档写的是 surfaceContainerLowest（六档最低，深色下比纸还暗），
          // 对齐过去等于把对的拉到错的一边。现在两处一起回到 M3 filled 规定的
          // surfaceContainerHighest：浅色下比纸暗一档、深色下比纸亮一档，
          // 边与圆角保留，读作"一张贴上去的容器"。
          decoration: smoothDecoration(
            color: scheme.surfaceContainerHighest,
            radius: AppRadius.field,
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.9),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label != null)
                      Text(
                        label!,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: enabled
                            ? scheme.onSurface
                            : scheme.onSurface.withValues(alpha: 0.38),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
      entries: _entries(),
      selectedValue: value,
      onSelected: (v) {
        if (v != null) onChanged(v as T);
      },
    );
  }

  String? _labelOf(T v) {
    for (final e in items) {
      if (e.$1 == v) return e.$2;
    }
    return null;
  }

  List<M3EMenuEntry> _entries() => [
    for (final e in items)
      M3EMenuEntry(
        label: e.$2,
        value: e.$1,
        enabled: enabled,
        // M3E 只会给选中项换一层很淡的底色，在浅色米底上看不出来
        // （1.7.42 实测），所以自己补一个勾。
        trailing: e.$1 == value ? const _SelectedCheck() : null,
      ),
  ];
}

/// 菜单里标记「当前值」的勾。
class _SelectedCheck extends StatelessWidget {
  const _SelectedCheck();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.check,
      size: 20,
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

/// 同上，但压成一行小字 + 箭头，用在列表项尾部、Wrap 里这种窄位置。
class AppSelectInline<T> extends StatelessWidget {
  const AppSelectInline({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.enabled = true,
  });

  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final String? hint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String? text;
    for (final e in items) {
      if (e.$1 == value) text = e.$2;
    }
    return M3EMenu(
      anchorBuilder: (context, open) => AppTappable(
        borderRadius: BorderRadius.circular(AppRadius.small),
        onTap: enabled ? open : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text ?? hint ?? '',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: enabled ? scheme.onSurface : scheme.outline,
                ),
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
      entries: [
        for (final e in items)
          M3EMenuEntry(
            label: e.$2,
            value: e.$1,
            enabled: enabled,
            trailing: e.$1 == value ? const _SelectedCheck() : null,
          ),
      ],
      selectedValue: value,
      onSelected: (v) {
        if (v != null) onChanged(v as T);
      },
    );
  }
}

/// 图标按钮 + 弹出菜单：替代 `PopupMenuButton`（顶栏的排序、识别规则的更多操作）。
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.items,
    required this.onSelected,
    this.selectedValue,
  });

  final Widget icon;
  final String tooltip;
  final List<(T, String)> items;
  final ValueChanged<T> onSelected;
  final T? selectedValue;

  @override
  Widget build(BuildContext context) {
    return M3EMenu(
      anchorBuilder: (context, open) =>
          AppIconButton(icon: icon, tooltip: tooltip, onPressed: open),
      entries: [
        for (final e in items)
          M3EMenuEntry(
            label: e.$2,
            value: e.$1,
            trailing: e.$1 == selectedValue ? const _SelectedCheck() : null,
          ),
      ],
      selectedValue: selectedValue,
      onSelected: (v) {
        if (v != null) onSelected(v as T);
      },
    );
  }
}
