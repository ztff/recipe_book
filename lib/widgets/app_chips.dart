import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../core/motion.dart';
import 'app_controls.dart';
import 'press_scale.dart';
import 'widget_text.dart';

/// 「实底选中 / 纯文字未选中」的筛选胶囊（1.9 P1）。
///
/// 为什么不用 M3EChip：M3E 的 chip 未选中时也带一圈 tonal 面和描边，一行里
/// 排十个胶囊就像一排按钮，视觉噪音很重。调研里 Kitchen Stories / Crouton
/// 的分段器都是「选中的那一个才是物体，其余都是字」——一行读完只剩一个焦点。
///
/// 选中态用「墨色实底」（[ColorScheme.secondaryContainer]），不再是焦糖
/// ——1.9.61 统一了颜色，1.9.63 换成选中容器这一支。
///
/// 原来这里是 `scheme.primary`：首页菜系「全部」是焦糖实底，而选菜页那两排
/// 份量/排序胶囊（M3E chip）选中是墨色，编辑页的分段也是墨色。同一个「我选了
/// 它」在同一个 App 里两种颜色，而且焦糖还被「补一张封面」「加一项」这类文字
/// 动作零星用掉，一屏里橙色点能到四五个，强调色自己把自己稀释了。
///
/// 现在规矩是：**选中/切换一律墨色，焦糖只留给"要你按的那一个"**（主按钮、
/// 今天标记）。墨色在暖纸底上是"压下去的那块"，不抢焦距，选中的东西反而更稳。
///
/// 1.9.61 时这里写的是 `onSurface`——浅色下它和 M3E chip 用的
/// `secondaryContainer` 恰好同色，看不出区别；深色下 `onSurface` 是近白，
/// 这个胶囊会变成一块白底黑字的贴纸（1.9.63 深色巡检实拍），和底栏、
/// 分段控件一起在深色页面上亮成一片。所以改成直接取 `secondaryContainer`：
/// 浅色下颜色一字不变，深色下跟着主题走那一档暖灰。
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final pill = AnimatedContainer(
      duration: AppMotion.state,
      curve: AppMotion.standard,
      height: 34,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: selected ? scheme.secondaryContainer : const Color(0x00000000),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        maxLines: 1,
        // 1.9.100：以前没写 overflow，`maxLines: 1` 默认是 clip —— 标签一长
        // （「30分钟以上 · 家常 · 快手」这类拼接标签）右边直接被切掉半个字，
        // 读起来像排版坏了。给省略号，至少看得出"这里还有"。
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppType.caption,
          height: 1.2,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
    if (!enabled) return pill;
    return PressScale(
      scale: AppMotion.chipPressScale,
      child: AppTappable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        // 1.9.114：以前这里传 `semanticLabel: label`，胶囊里又排了一遍同样的
        // 字 → 读屏念「全部\n全部」。去掉 label，让胶囊把里面那行字合成一句；
        // 选中态改用 toggled 报出来（以前只报名字，听不出选没选中）。
        semanticButton: true,
        semanticToggled: selected,
        child: pill,
      ),
    );
  }
}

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
