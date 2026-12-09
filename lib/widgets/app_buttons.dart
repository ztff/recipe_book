import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

import '../core/motion.dart';
import 'press_scale.dart';

/// 统一的按钮外壳：界面里只认这四个名字，底下换成什么由这里决定。
///
/// 1.7.39 起底层是 Material 3 Expressive 的 [M3EButton]（按压有形状和
/// 阴影的弹簧过渡）；将来若要换回 Material 或再换别的实现，只改这个文件，
/// 不碰 60 多处调用点。
///
/// 之所以包一层而不是直接写 `M3EButton(style: ...)`：M3E 的构造参数
/// （style 枚举、size、shape、decoration）和 Material 的（child、style:
/// ButtonStyle）对不上，逐个调用点改一遍既费事又容易漏。
/// 按钮外面统一套的一层按压反馈（1.9 P1）。
///
/// M3E 自己的按压是"形状弹簧"——圆角在按下时变一点、阴影加一点，但整体尺寸
/// 不动。补这层 0.97 的缩放之后，按钮真正像一块被按下去的实体：按下 100ms、
/// 松手 160ms，松手稍慢，手感才不"弹手"。
///
/// `onPressed` 为 null 的按钮不套——禁用的东西不该对按压有反应。
Widget _pressable(Widget button, {required bool enabled, double? height}) {
  final Widget sized =
      height == null ? button : SizedBox(height: height, child: button);
  return PressScale(scale: AppMotion.pressScale, enabled: enabled, child: sized);
}

class AppFilledButton extends StatelessWidget {
  const AppFilledButton({
    super.key,
    required this.onPressed,
    this.child,
    this.autofocus = false,
    this.height,
    this.danger = false,
  }) : _tonal = false;

  /// 次级强调（Material 的 FilledButton.tonal）。
  const AppFilledButton.tonal({
    super.key,
    required this.onPressed,
    this.child,
    this.autofocus = false,
    this.height,
    this.danger = false,
  }) : _tonal = true;

  /// 带图标的版本，对应 Material 的 `FilledButton.icon`。
  static Widget icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    bool tonal = false,
    double? height,
  }) =>
      _AppIconButton(
        key: key,
        onPressed: onPressed,
        icon: icon,
        label: label,
        style: tonal ? M3EButtonStyle.tonal : M3EButtonStyle.filled,
        height: height,
      );

  final VoidCallback? onPressed;
  final Widget? child;
  final bool autofocus;

  /// 固定高度。Material 里是 `style: ...styleFrom(minimumSize: Size(0, 52))`，
  /// M3E 的尺寸走 size 枚举（sm/md/lg），要精确到 52 就外面套一层。
  final double? height;

  /// 破坏性动作（清空、重置、删库）：底色换 error、文字换 onError。
  ///
  /// 1.9.112：全 App 只有这一类按钮允许出现第二种色相。此前「清空全部数据」
  /// 「清空整张清单」「重置为示例菜谱」三个确认框的主按钮都是焦糖——跟
  /// 「好」「生成清单」「继续加菜」一模一样，用户在确认框里看不到"这一下
  /// 不可逆"和"这一下是继续"的区别。入口卡已经把红底红字做到了，确认框
  /// 这一下才是真正按下去的，颜色必须跟着红。
  final bool danger;

  final bool _tonal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = M3EButton(
      onPressed: onPressed,
      style: _tonal ? M3EButtonStyle.tonal : M3EButtonStyle.filled,
      autofocus: autofocus,
      decoration: danger
          ? M3EButtonDecoration(
              backgroundColor: WidgetStatePropertyAll<Color?>(scheme.error),
              foregroundColor: WidgetStatePropertyAll<Color?>(scheme.onError),
            )
          : null,
      child: child,
    );
    return _pressable(button, enabled: onPressed != null, height: height);
  }
}

/// 低强调的文字按钮（Material 的 TextButton）。
class AppTextButton extends StatelessWidget {
  const AppTextButton({
    super.key,
    required this.onPressed,
    this.child,
    this.autofocus = false,
    this.height,
    this.color,
    this.muted = false,
  });

  /// 带图标的版本，对应 `TextButton.icon`。
  static Widget icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    double? height,
    Color? color,
  }) =>
      _AppIconButton(
        key: key,
        onPressed: onPressed,
        icon: icon,
        label: label,
        style: M3EButtonStyle.text,
        height: height,
        color: color,
      );

  final VoidCallback? onPressed;
  final Widget? child;
  final bool autofocus;
  final double? height;

  /// 文字与图标色。默认走主题的焦糖；1.9.62 起"橙色文字动作"要按屏数配额
  /// 收一收，需要的时候传墨色进来，别为了一处颜色另写一个按钮。
  final Color? color;

  /// 中性灰（1.9.113）：确认框里的「取消」用它。
  ///
  /// 以前确认框里两个按钮都吃焦糖——取消是焦糖文字、主按钮是实心焦糖，
  /// 一深一浅看着像两个并列选项，读屏念出来也没有主次。取消是退出去，
  /// 不该和"要你按的那一个"同一个色相。`color` 显式传值时以 `color` 为准。
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color =
        this.color ?? (muted ? Theme.of(context).colorScheme.onSurfaceVariant : null);
    final button = M3EButton(
      onPressed: onPressed,
      style: M3EButtonStyle.text,
      autofocus: autofocus,
      decoration: color == null
          ? null
          : M3EButtonDecoration(foregroundColor: WidgetStatePropertyAll(color)),
      child: child,
    );
    return _pressable(button, enabled: onPressed != null, height: height);
  }
}

/// 描边按钮（Material 的 OutlinedButton）。
class AppOutlinedButton extends StatelessWidget {
  const AppOutlinedButton({
    super.key,
    required this.onPressed,
    this.child,
    this.autofocus = false,
    this.height,
  });

  /// 带图标的版本，对应 `OutlinedButton.icon`。
  static Widget icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    double? height,
  }) =>
      _AppIconButton(
        key: key,
        onPressed: onPressed,
        icon: icon,
        label: label,
        style: M3EButtonStyle.outlined,
        height: height,
      );

  final VoidCallback? onPressed;
  final Widget? child;
  final bool autofocus;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final button = M3EButton(
      onPressed: onPressed,
      style: M3EButtonStyle.outlined,
      autofocus: autofocus,
      child: child,
    );
    return _pressable(button, enabled: onPressed != null, height: height);
  }
}

/// 图标 + 文字的共用实现。三个外壳的参数各写一遍太散，这里收一处。
class _AppIconButton extends StatelessWidget {
  const _AppIconButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    required this.style,
    this.height,
    this.color,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;
  final M3EButtonStyle style;
  final double? height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color;
    final button = M3EButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: label,
      style: style,
      decoration: color == null
          ? null
          : M3EButtonDecoration(foregroundColor: WidgetStatePropertyAll(color)),
    );
    return _pressable(button, enabled: onPressed != null, height: height);
  }
}
