import 'package:flutter/widgets.dart';

import '../../../foundations/foundations.dart';

/// Theme values for `M3ESwitch`.
@immutable
class M3ESwitchTheme extends M3EThemeExtension<M3ESwitchTheme> {
  /// M3ESwitchTheme.
  const M3ESwitchTheme({
    this.trackWidth = 52,
    this.trackHeight = 32,
    this.trackPadding = 4,
    this.thumbSizePressed = 28,
    this.thumbSizeSelected = 24,
    this.thumbSizeUnselected = 16,
    this.thumbSizeWithIcon = 24,
    this.stateLayerSize = 40,
    this.targetSize = 48,
    this.iconSize = 16,
    this.borderWidth = 2,
    this.disabledTrackOpacity = 0.12,
    this.disabledThumbOpacity = 0.38,
    this.disabledSelectedHandleOpacity = 1,
    this.disabledOutlineOpacity = 0.12,
    this.hoverStateLayerOpacity = 0.08,
    this.focusStateLayerOpacity = 0.1,
    this.pressedStateLayerOpacity = 0.1,
    this.focusIndicatorThickness = 3,
    this.focusIndicatorOffset = 2,
    this.focusIndicatorColor,
    this.positionSpring = const M3ESpring(stiffness: 380, damping: 0.55),
    this.sizeSpring = const M3ESpring(stiffness: 380, damping: 0.7),
    this.selectedTrackColor,
    this.unselectedTrackColor,
  });

  /// 本仓库补丁（1.9.132 · 纯黑巡检）：开启态轨道色覆写。null 走默认逻辑
  /// （深色 primaryContainer / 浅色 onSurfaceVariant）。纯黑纸下
  /// primaryContainer（#2A2320）与关闭态 surfaceContainerHighest（#2B251E）
  /// 几乎同色，开关是开是关只能靠滑块认；由 theme.dart 在纯黑主题里传一档
  /// 明显更亮的暖褐，其余纸面保持原值。
  final Color? selectedTrackColor;

  /// 关闭态轨道色覆写。null 走默认 surfaceContainerHighest（纯黑下 #2B251E，
  /// 压在卡片 #17140F 上偏暗，同样由 theme.dart 在纯黑主题里抬一档）。
  final Color? unselectedTrackColor;

  /// defaults.

  static const M3ESwitchTheme defaults = M3ESwitchTheme();

  /// trackWidth.

  final double trackWidth;

  /// trackHeight.
  final double trackHeight;

  /// Inset that keeps the 24dp handle inside the track.
  ///
  /// The 28dp pressed handle then stops 2dp short of the track edge.
  final double trackPadding;

  /// thumbSizePressed.
  final double thumbSizePressed;

  /// thumbSizeSelected.
  final double thumbSizeSelected;

  /// thumbSizeUnselected.
  final double thumbSizeUnselected;

  /// Handle size when the current state shows an icon.
  final double thumbSizeWithIcon;

  /// Diameter of the handle-centered hover/focus/press state layer.
  final double stateLayerSize;

  /// Minimum control slot. The track stays centered inside it.
  final double targetSize;

  /// iconSize.
  final double iconSize;

  /// borderWidth.
  final double borderWidth;

  /// disabledTrackOpacity.
  final double disabledTrackOpacity;

  /// Opacity for the disabled unselected handle and disabled icons.
  final double disabledThumbOpacity;

  /// Opacity for the disabled selected handle.
  final double disabledSelectedHandleOpacity;

  /// disabledOutlineOpacity.
  final double disabledOutlineOpacity;

  /// Hover state-layer opacity.
  final double hoverStateLayerOpacity;

  /// Focus state-layer opacity.
  final double focusStateLayerOpacity;

  /// Pressed state-layer opacity.
  final double pressedStateLayerOpacity;

  /// Keyboard focus-ring stroke width.
  final double focusIndicatorThickness;

  /// Gap between the state layer and the focus ring.
  final double focusIndicatorOffset;

  /// Focus-ring color. Null resolves to [M3EColorScheme.secondary].
  final Color? focusIndicatorColor;

  /// Thumb position spring (overshoot toward resting side).
  final M3ESpring positionSpring;

  /// Thumb size spring (follows the slide, more damped).
  final M3ESpring sizeSpring;

  /// thumbSize.

  double thumbSize({
    required bool pressed,
    required bool grown,
    bool hasIcon = false,
  }) {
    if (pressed) {
      return thumbSizePressed;
    }
    if (hasIcon) {
      return thumbSizeWithIcon;
    }
    return grown ? thumbSizeSelected : thumbSizeUnselected;
  }

  /// Focus-ring color for [scheme].
  Color resolveFocusIndicatorColor(M3EColorScheme scheme) =>
      focusIndicatorColor ?? scheme.secondary;

  /// Opacity for the active hover, focus, or pressed state layer.
  double stateLayerOpacity(M3EInteractionState state) {
    if (state.pressed) {
      return pressedStateLayerOpacity;
    }
    if (state.focused) {
      return focusStateLayerOpacity;
    }
    if (state.hovered) {
      return hoverStateLayerOpacity;
    }
    return 0;
  }

  /// trackColor.

  Color trackColor(
    M3EColorScheme scheme, {
    required bool enabled,
    required bool value,
  }) {
    if (!enabled) {
      return M3EColorUtils.withOpacity(
        value ? scheme.onSurface : scheme.surfaceContainerHighest,
        disabledTrackOpacity,
      );
    }
    // 1.9.132：主题给了覆写就先用覆写（纯黑纸下开/关两档默认值几乎同色）。
    final override = value ? selectedTrackColor : unselectedTrackColor;
    if (override != null) return override;
    // 本仓库补丁（1.9.124，批二 U06）：打开态轨道由 primary 换成 primaryContainer。
    // 识别规则页一屏 9 个、烹饪模式页 4 个开关，primary 那档浅桃一屏 13 块饱和色，
    // 读起来像满屏警示。primaryContainer 是同一色相的深一档，开关仍然读得出"开着"，
    // 但不再抢眼睛。上面 disabled 分支和下面 thumbColor 跟着一起改，三处是一套。
    //
    // 本仓库补丁（1.9.127，浅色巡检 §18.2）：浅色下 `primaryContainer` **不是**
    // 深一档，它是墨 `ink`（#241A13，见 theme.dart 的 selectedContainer）——
    // 那是给底栏指示器、筛选胶囊、分段控件、选中行用的"我选了它"实底，一屏最多
    // 三五块。开关接上它以后，识别规则页一屏 9 个近纯黑胶囊，对纸面 15:1，
    // 比深色下的同一档（#453930，2.3:1）重了一个量级，两套主题的"开"读成了
    // 两种强度。浅色下改用 `onSurfaceVariant`（#7A6A5C），对比降到约 4.8:1：
    // 仍是"明显的实心轨 + 亮滑块"，但不再当路标。深色维持原值。
    final onTrack = scheme.brightness == Brightness.light
        ? scheme.onSurfaceVariant
        : scheme.primaryContainer;
    return value ? onTrack : scheme.surfaceContainerHighest;
  }

  /// thumbColor.
  ///
  /// Hover, focus, and press use primary container when selected and
  /// on surface variant when not.
  Color thumbColor(
    M3EColorScheme scheme, {
    required bool enabled,
    required bool value,
    bool hovered = false,
    bool focused = false,
    bool pressed = false,
  }) {
    if (!enabled) {
      if (value) {
        return M3EColorUtils.withOpacity(
          scheme.surface,
          disabledSelectedHandleOpacity,
        );
      }
      return M3EColorUtils.withOpacity(scheme.onSurface, disabledThumbOpacity);
    }
    if (hovered || focused || pressed) {
      // 轨道已经是 primaryContainer，交互态的滑块要"点亮"才有反馈，
      // 所以这两档与静止态互换（本仓库补丁 1.9.124，见 trackColor 那段注释）。
      //
      // 1.9.127：浅色下轨道换成了中褐 `onSurfaceVariant`，`primary` 那支焦糖
      // 压在它上面只有 1.2:1，按下去滑块等于消失。浅色改走 `onSurface`——
      // 静止态是米白点、按下变墨点，深浅反转，一按就看得见；仍不引入第三种色相。
      if (value && scheme.brightness == Brightness.light) {
        return scheme.onSurface;
      }
      return value ? scheme.primary : scheme.onSurfaceVariant;
    }
    return value ? scheme.onPrimaryContainer : scheme.outline;
  }

  /// outlineColor.

  Color outlineColor(M3EColorScheme scheme, {required bool enabled}) {
    if (!enabled) {
      return M3EColorUtils.withOpacity(
        scheme.onSurface,
        disabledOutlineOpacity,
      );
    }
    return scheme.outline;
  }

  /// iconColor.
  ///
  /// Selected icons use primary. Disabled icons use on surface or
  /// surface container highest at [disabledThumbOpacity].
  Color iconColor(
    M3EColorScheme scheme, {
    required bool value,
    bool enabled = true,
  }) {
    if (!enabled) {
      return M3EColorUtils.withOpacity(
        value ? scheme.onSurface : scheme.surfaceContainerHighest,
        disabledThumbOpacity,
      );
    }
    return value ? scheme.primary : scheme.surfaceContainerHighest;
  }

  /// stateLayerColor.

  Color stateLayerColor(M3EColorScheme scheme, {required bool value}) =>
      value ? scheme.primary : scheme.onSurface;

  @override
  M3ESwitchTheme copyWith({
    double? trackWidth,
    double? trackHeight,
    double? trackPadding,
    double? thumbSizePressed,
    double? thumbSizeSelected,
    double? thumbSizeUnselected,
    double? thumbSizeWithIcon,
    double? stateLayerSize,
    double? targetSize,
    double? iconSize,
    double? borderWidth,
    double? disabledTrackOpacity,
    double? disabledThumbOpacity,
    double? disabledSelectedHandleOpacity,
    double? disabledOutlineOpacity,
    double? hoverStateLayerOpacity,
    double? focusStateLayerOpacity,
    double? pressedStateLayerOpacity,
    double? focusIndicatorThickness,
    double? focusIndicatorOffset,
    Color? focusIndicatorColor,
    bool clearFocusIndicatorColor = false,
    M3ESpring? positionSpring,
    M3ESpring? sizeSpring,
    Color? selectedTrackColor,
    Color? unselectedTrackColor,
  }) {
    return M3ESwitchTheme(
      trackWidth: trackWidth ?? this.trackWidth,
      trackHeight: trackHeight ?? this.trackHeight,
      trackPadding: trackPadding ?? this.trackPadding,
      thumbSizePressed: thumbSizePressed ?? this.thumbSizePressed,
      thumbSizeSelected: thumbSizeSelected ?? this.thumbSizeSelected,
      thumbSizeUnselected: thumbSizeUnselected ?? this.thumbSizeUnselected,
      thumbSizeWithIcon: thumbSizeWithIcon ?? this.thumbSizeWithIcon,
      stateLayerSize: stateLayerSize ?? this.stateLayerSize,
      targetSize: targetSize ?? this.targetSize,
      iconSize: iconSize ?? this.iconSize,
      borderWidth: borderWidth ?? this.borderWidth,
      disabledTrackOpacity: disabledTrackOpacity ?? this.disabledTrackOpacity,
      disabledThumbOpacity: disabledThumbOpacity ?? this.disabledThumbOpacity,
      disabledSelectedHandleOpacity:
          disabledSelectedHandleOpacity ?? this.disabledSelectedHandleOpacity,
      disabledOutlineOpacity:
          disabledOutlineOpacity ?? this.disabledOutlineOpacity,
      hoverStateLayerOpacity:
          hoverStateLayerOpacity ?? this.hoverStateLayerOpacity,
      focusStateLayerOpacity:
          focusStateLayerOpacity ?? this.focusStateLayerOpacity,
      pressedStateLayerOpacity:
          pressedStateLayerOpacity ?? this.pressedStateLayerOpacity,
      focusIndicatorThickness:
          focusIndicatorThickness ?? this.focusIndicatorThickness,
      focusIndicatorOffset: focusIndicatorOffset ?? this.focusIndicatorOffset,
      focusIndicatorColor: clearFocusIndicatorColor
          ? null
          : (focusIndicatorColor ?? this.focusIndicatorColor),
      positionSpring: positionSpring ?? this.positionSpring,
      sizeSpring: sizeSpring ?? this.sizeSpring,
      selectedTrackColor: selectedTrackColor ?? this.selectedTrackColor,
      unselectedTrackColor: unselectedTrackColor ?? this.unselectedTrackColor,
    );
  }

  @override
  M3ESwitchTheme lerp(M3ESwitchTheme? other, double t) {
    if (other is! M3ESwitchTheme) {
      return this;
    }
    return _lerpSwitchLayout(other, t);
  }

  M3ESwitchTheme _lerpSwitchLayout(M3ESwitchTheme other, double t) {
    return _lerpSwitchFeedback(other, t).copyWith(
      trackWidth: _lerpDouble(trackWidth, other.trackWidth, t),
      trackHeight: _lerpDouble(trackHeight, other.trackHeight, t),
      trackPadding: _lerpDouble(trackPadding, other.trackPadding, t),
      thumbSizePressed: _lerpDouble(
        thumbSizePressed,
        other.thumbSizePressed,
        t,
      ),
      thumbSizeSelected: _lerpDouble(
        thumbSizeSelected,
        other.thumbSizeSelected,
        t,
      ),
      thumbSizeUnselected: _lerpDouble(
        thumbSizeUnselected,
        other.thumbSizeUnselected,
        t,
      ),
      thumbSizeWithIcon: _lerpDouble(
        thumbSizeWithIcon,
        other.thumbSizeWithIcon,
        t,
      ),
      stateLayerSize: _lerpDouble(stateLayerSize, other.stateLayerSize, t),
      targetSize: _lerpDouble(targetSize, other.targetSize, t),
      iconSize: _lerpDouble(iconSize, other.iconSize, t),
    );
  }

  M3ESwitchTheme _lerpSwitchFeedback(M3ESwitchTheme other, double t) {
    return copyWith(
      borderWidth: _lerpDouble(borderWidth, other.borderWidth, t),
      disabledTrackOpacity: _lerpDouble(
        disabledTrackOpacity,
        other.disabledTrackOpacity,
        t,
      ),
      disabledThumbOpacity: _lerpDouble(
        disabledThumbOpacity,
        other.disabledThumbOpacity,
        t,
      ),
      disabledSelectedHandleOpacity: _lerpDouble(
        disabledSelectedHandleOpacity,
        other.disabledSelectedHandleOpacity,
        t,
      ),
      disabledOutlineOpacity: _lerpDouble(
        disabledOutlineOpacity,
        other.disabledOutlineOpacity,
        t,
      ),
      hoverStateLayerOpacity: _lerpDouble(
        hoverStateLayerOpacity,
        other.hoverStateLayerOpacity,
        t,
      ),
      focusStateLayerOpacity: _lerpDouble(
        focusStateLayerOpacity,
        other.focusStateLayerOpacity,
        t,
      ),
      pressedStateLayerOpacity: _lerpDouble(
        pressedStateLayerOpacity,
        other.pressedStateLayerOpacity,
        t,
      ),
      focusIndicatorThickness: _lerpDouble(
        focusIndicatorThickness,
        other.focusIndicatorThickness,
        t,
      ),
      focusIndicatorOffset: _lerpDouble(
        focusIndicatorOffset,
        other.focusIndicatorOffset,
        t,
      ),
      focusIndicatorColor: Color.lerp(
        focusIndicatorColor,
        other.focusIndicatorColor,
        t,
      ),
      positionSpring: t < 0.5 ? positionSpring : other.positionSpring,
      sizeSpring: t < 0.5 ? sizeSpring : other.sizeSpring,
      selectedTrackColor: Color.lerp(
        selectedTrackColor,
        other.selectedTrackColor,
        t,
      ),
      unselectedTrackColor: Color.lerp(
        unselectedTrackColor,
        other.unselectedTrackColor,
        t,
      ),
    );
  }

  double? _lerpDouble(double a, double b, double t) => a + (b - a) * t;
}
