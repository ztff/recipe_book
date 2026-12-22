import 'package:material_3_expressive/material_3_expressive.dart';
import '../platform/material_bridge.dart';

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

/// 一处可点的普通区域（Material 的 InkWell）。
///
/// 1.7.43 起界面上不再出现 Material 的涟漪：按压/悬停反馈换成 M3E 的状态层
/// （[M3ETappable] 的 `pressed/hovered/focused` → 半透明 onSurface 覆盖），
/// 形状跟外面容器的圆角对齐。
class AppTappable extends StatelessWidget {
  const AppTappable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.semanticLabel,
    this.semanticButton = false,
    this.semanticToggled,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 状态层的圆角；不传就是直角。
  final BorderRadius? borderRadius;
  final String? semanticLabel;

  /// 卡片这种「整块可点」的容器不要报成按钮，读屏会重复。
  final bool semanticButton;

  /// 选没选中（1.9.114）。筛选胶囊这类"按下去会变成另一个状态"的控件，
  /// 以前读屏只报得出名字，报不出现在是不是选中——加了这条才有「已开启/已关闭」。
  final bool? semanticToggled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ETappable(
      onTap: onTap,
      onLongPress: onLongPress,
      pressedScale: 1,
      semanticLabel: semanticLabel,
      semanticButton: semanticButton,
      semanticToggled: semanticToggled,
      builder: (context, state) {
        if (state.opacity <= 0) return child;
        return Stack(
          children: [
            child,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: state.opacity),
                    borderRadius: borderRadius,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 横向滚动条右边缘的渐隐遮罩。
///
/// 一排胶囊滑到边界时是硬切的，看起来像被裁掉半个（1.7.42 实测）。
/// 这里在最右边压一条「透明 → 页面底色」的渐变，把被裁掉的一半吃掉，
/// 暗示「还能往右滑」。左侧不做渐隐：列表从左边对齐开始，露头反而奇怪。
class AppEdgeFade extends StatelessWidget {
  const AppEdgeFade({
    super.key,
    required this.child,
    this.width = defaultWidth,
  });

  /// 渐隐带宽度。
  ///
  /// 1.9.127（B1）：横向列表的**尾部内边距必须大于它**。此前首页菜系那一排
  /// 尾 padding 是 20、渐隐带 40——滚到最右时最后一项仍有 20dp 落在渐隐带里，
  /// 永远是半透明的半个字，看起来像切坏的。现在调用点多给一档呼吸，取 48。
  static const double defaultWidth = 40;

  final Widget child;

  /// 渐隐带宽度。
  final double width;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          right: 0,
          bottom: 0,
          width: width,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [surface.withValues(alpha: 0), surface],
                ),
              ),
            ),
          ),
        ),
      ],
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
    this.trackColor,
  }) : _linear = false,
       height = null;

  const AppProgress.linear({
    super.key,
    this.value,
    this.height,
    this.strokeWidth,
    this.color,
    this.trackColor,
  }) : _linear = true,
       size = null;

  final double? value;
  final double? size;
  final double? strokeWidth;
  final Color? color;

  /// 轨道色。M3E 默认用 secondaryContainer，在彩色 scheme 下会跟进度的
  /// primary 打成两截颜色；需要「只剩一根灰轨道」的场合传 surfaceContainerHighest。
  final Color? trackColor;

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
        trackColor: trackColor,
      );
    }
    return M3EProgressIndicator.circular(
      value: value,
      size: size,
      strokeWidth: strokeWidth,
      color: color,
      trackColor: trackColor,
    );
  }
}
