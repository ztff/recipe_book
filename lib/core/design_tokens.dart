/// 1.7.39 起的设计基线：界面里所有间距、圆角、字号只允许从这里取值。
///
/// 之前全项目用到了 11 种圆角和 12 种间距组合（`fromLTRB(16,8,16,32)`
/// 写过 7 遍），改一个地方要翻十几个文件。收成有限的几档之后，
/// 新页面只能"挑一档"，没法再随手写 magic number。
library;

import '../platform/material_bridge.dart';

/// 间距：只留 6 档，全部是 4 的倍数。
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// 页面左右留白统一用它，别再用 12 或 20。
  ///
  /// 1.8.7 从 16 收到 20：16 的时候左右两条边距和内容之间的缝隙一样宽，
  /// 整页看不出「边界」，加宽到 20 之后正文才明显被"放进纸上"。
  static const double page = 20;

  /// 列表最后一项离底栏的距离（原来各处 24/32 混用）。
  static const double pageBottom = 32;
}

/// 圆角：3 档 + 胶囊。Material 3 Expressive 整体比原来的 16 更圆。
abstract final class AppRadius {
  /// 输入框、按钮、chip 这类控件。
  static const double control = 12;

  /// 输入框专用：比控件再圆一点，摸起来像一块软底的输入槽。
  static const double field = 16;

  /// 卡片、列表项容器。
  static const double card = 20;

  /// 底部弹层（随机挑菜、改清单项）。
  static const double sheet = 28;

  /// 胶囊形（人数、标签）。
  static const double pill = 999;
}

/// 字阶：固定五级。中文不靠字号拉开层级，靠字重。
abstract final class AppType {
  static const double display = 28;
  static const double title = 20;
  static const double body = 15;
  static const double caption = 13;
  static const double label = 12;

  /// 中文在各家系统字体上的字重映射不一致，标题至少隔两级用。
  static const FontWeight titleWeight = FontWeight.w600;
  static const FontWeight bodyWeight = FontWeight.w400;
}

/// 主题开关：1.7.39 期间保留一键退回旧观感的能力。
///
/// 换主题这种事最怕"改完发现某页崩了又退不回去"，留这个常量，
/// 出问题把它置 false 就回到 1.7.38 的观感，其余代码不用动。
const bool kUseExpressiveTheme = true;
