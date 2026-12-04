/// 1.9 起的动效基线：时长、曲线、缩放幅度只从这里取值。
///
/// 动效最常见的坏味道不是"没有动画"，而是每个动效各有一组时长——按下去 80ms、
/// 松手 300ms、选中 400ms，看起来像三个不同的人做的。这里只留五档，页面里
/// 只能"挑一档"，和 [design_tokens] 的间距、圆角同一套思路。
///
/// 另一条硬规则：所有时长都要过一遍 [AppMotion.enabled]。系统开了「移除动画」
/// （无障碍或开发者选项里的动画缩放 0）时，动效全部归零，不能靠动画来传达
/// "操作成功了"——那种设计对这类用户就是不可用的。
library;

import '../platform/material_bridge.dart';

abstract final class AppMotion {
  /// 按下：快，100ms。按下去要是慢了，手感就是"软"。
  static const Duration pressIn = Duration(milliseconds: 100);

  /// 松手：比按下慢一点，160ms，回弹感来自这里。
  static const Duration pressOut = Duration(milliseconds: 160);

  /// 状态切换（选中、开关、变色）：190ms。
  static const Duration state = Duration(milliseconds: 190);

  /// 元素进出（入场、提示、抽屉）：220ms。
  static const Duration enter = Duration(milliseconds: 220);

  /// 通用曲线：减速收尾，最不容易出错的一档。
  static const Curve standard = Curves.easeOutCubic;

  /// 状态切换曲线：两头都缓，选中/取消选中用它。
  static const Curve emphasize = Curves.easeInOutCubic;

  /// 位移曲线：元素"落位"的那一段（M3 emphasized decelerate）。
  ///
  /// 和 [standard] 的差别全在收尾：easeOutCubic 到 80% 就把位移走完了，
  /// 最后 20% 几乎是"停住等透明度"，看起来是先卡一下再显影。
  /// `Cubic(0.05, 0.7, 0.1, 1.0)` 前段更急、尾巴更长，位移和透明度
  /// 几乎同时收住，落位干净。1.9.86 起进场改用它，[standard] 仍留给
  /// 不涉及位移的淡入淡出。
  static const Curve slide = Cubic(0.05, 0.7, 0.1, 1.0);

  /// 按钮按下缩到 0.97。再小会有"陷进屏幕"的错觉。
  static const double pressScale = 0.97;

  /// 卡片按下的缩放。卡片面积大，幅度必须比按钮小，否则整块在晃。
  static const double cardPressScale = 0.99;

  /// 胶囊按下的缩放。
  static const double chipPressScale = 0.96;

  /// 选中时"弹一下"的峰值。
  static const double selectionPop = 1.045;

  /// 列表缩略图 → 详情大封面共用的 Hero tag。
  ///
  /// 必须带 id：同名菜可以存在两道（复制粘贴出来的），只按菜名做 tag 会在
  /// 转场时抢同一个 Hero，Flutter 直接抛 "multiple heroes that share the
  /// same tag"。只留一处生成，两边写法就不可能对不上。
  static String coverTag(int recipeId) => 'recipe-cover-' + recipeId.toString();

  /// 是否允许动效。系统「移除动画」打开时必须返回 false。
  static bool enabled(BuildContext context) =>
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
}
