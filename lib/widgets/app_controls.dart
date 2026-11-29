import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

/// 小控件（图标按钮、FAB、进度条）的统一出口。
///
/// 和 app_buttons.dart 一样：界面只认这里的名字，底下换成什么由这里决定。
/// 1.7.39 起底层是 Material 3 Expressive，按压时容器形状会收缩再回弹。

/// 图标按钮的视觉变体。
enum AppIconButtonVariant { standard, filled, tonal, outlined }

/// 图标按钮（Material 的 IconButton）。
///
/// M3E 的尺寸是一套 xs/sm/md/lg/xl 档位，跟 Material 的 48dp + iconSize
/// 对不上，所以这里只暴露两档：
/// - 默认：icon 24 / 容器 40 / 点按区域 48，最接近 Material 的默认按钮；
/// - [dense]：icon 20 / 容器 32 / 点按区域不额外放大，给份量加减、清单行尾
///   这种挤在文字旁边的场合用（原来是 visualDensity: compact + 34~48 的
///   constraints）。
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.dense = false,
    this.variant = AppIconButtonVariant.standard,
    this.autofocus = false,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool dense;
  final AppIconButtonVariant variant;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final button = M3EIconButton(
      icon: icon,
      onPressed: onPressed,
      // tooltip 不传给 M3E：见下面 M3ETooltip 的说明。
      semanticLabel: tooltip,
      autofocus: autofocus,
      variant: switch (variant) {
        AppIconButtonVariant.standard => M3EIconButtonVariant.standard,
        AppIconButtonVariant.filled => M3EIconButtonVariant.filled,
        AppIconButtonVariant.tonal => M3EIconButtonVariant.tonal,
        AppIconButtonVariant.outlined => M3EIconButtonVariant.outlined,
      },
      size: dense ? M3EIconButtonSize.xs : M3EIconButtonSize.sm,
      // dense 的场合不放大热区，否则一行里三四个按钮会把行宽撑爆。
      inflateHitTarget: !dense,
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    // M3E 自己的 tooltip 默认往**上**弹；放在顶栏、列表首行这种贴着屏幕上沿
    // 的位置就会被挤到 y=0，压在状态栏上还被裁一半（1.7.42 实测）。所以这里
    // 不用 `M3EIconButton.tooltip`，改成自己包一层、强制往下弹。
    return M3ETooltip(
      message: tooltip!,
      preferredPlacement: M3ETooltipPlacement.below,
      child: button,
    );
  }
}

/// 圆形 FAB（Material 的 FloatingActionButton）。
///
/// M3E 默认是 80dp 的 medium，界面上会显得很大；这里固定用 56dp 的
/// regular，接着原来的体量。
class AppFab extends StatelessWidget {
  const AppFab({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color = M3EFabColor.primary,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final M3EFabColor color;

  @override
  Widget build(BuildContext context) {
    return M3EFab(
      icon: icon,
      onPressed: onPressed,
      tooltip: tooltip,
      color: color,
      size: M3EFabSize.regular,
    );
  }
}

/// 带文字的细长 FAB（Material 的 FloatingActionButton.extended）。
class AppExtendedFab extends StatelessWidget {
  const AppExtendedFab({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.color = M3EFabColor.primary,
  });

  /// M3E 只收纯文字，不收 Widget。
  final String label;
  final Widget icon;
  final VoidCallback? onPressed;
  final M3EFabColor color;

  @override
  Widget build(BuildContext context) {
    return M3EExtendedFab(
      label: label,
      icon: icon,
      onPressed: onPressed,
      color: color,
      size: M3EExtendedFabSize.small,
    );
  }
}

/// 进度条（Material 的 Circular/LinearProgressIndicator）。
///
/// M3E 的圆环默认 48dp，放在原先 18×18 的小方框里会溢出，所以小尺寸的
/// 场合把 [size] 一起传进来。
class AppProgress extends StatelessWidget {
  const AppProgress.circular({
    super.key,
    this.value,
    this.size,
    this.strokeWidth,
    this.color,
  })  : _linear = false,
        height = null;

  const AppProgress.linear({
    super.key,
    this.value,
    this.height,
    this.strokeWidth,
    this.color,
  })  : _linear = true,
        size = null;

  final double? value;
  final double? size;
  final double? strokeWidth;
  final Color? color;

  /// 线性进度条的粗细（Material 的 minHeight）。
  final double? height;
  final bool _linear;

  @override
  Widget build(BuildContext context) {
    if (_linear) {
      return M3EProgressIndicator.linear(
        value: value,
        strokeWidth: strokeWidth ?? height,
        color: color,
      );
    }
    return M3EProgressIndicator.circular(
      value: value,
      size: size,
      strokeWidth: strokeWidth,
      color: color,
    );
  }
}
