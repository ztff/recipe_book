import 'package:flutter/painting.dart' show TextStyle;

import 'design_tokens.dart';

/// 菜谱正文的字阶（1.9.133）：浏览（详情）页与编辑页共用同一组常量。
///
/// 1.9.132 只把编辑页输入框的样式写成和浏览页「同一个数字」，可浏览页的
/// `Text` 没写 `letterSpacing`，会从 DefaultTextStyle（bodyMedium）继承
/// 0.25 的字距；菜名更是走的 headlineSmall（24 / 32 / w400），和编辑框的
/// 20 / 1.3 / w600 根本不是一档。两边各写各的 TextStyle 就还会漂。
/// 现在两边都只引用这里的常量，改一处两边一起变。
abstract final class RecipeType {
  /// 菜名：20 / 1.3 / w600 / 字距 0。
  static const TextStyle name = TextStyle(
    fontSize: AppType.title,
    height: AppType.titleHeight,
    fontWeight: AppType.titleWeight,
    letterSpacing: 0,
  );

  /// 一句话说明与小贴士：15 / 1.55 / w400 / 字距 0。
  static const TextStyle prose = TextStyle(
    fontSize: AppType.body,
    height: AppType.bodyHeight,
    fontWeight: AppType.bodyWeight,
    letterSpacing: 0,
  );

  /// 用料行（名称 / 数量 / 单位）与编辑页用料输入框：15 / 1.4 / w400 / 字距 0。
  static const TextStyle ingredient = TextStyle(
    fontSize: AppType.body,
    height: 1.4,
    fontWeight: AppType.bodyWeight,
    letterSpacing: 0,
  );

  /// 步骤正文与编辑页步骤输入框：15 / 1.62 / w400 / 字距 0。
  static const TextStyle step = TextStyle(
    fontSize: AppType.body,
    height: AppType.stepHeight,
    fontWeight: AppType.bodyWeight,
    letterSpacing: 0,
  );

  /// 小节标题（「食材」「步骤」）：20 / 1.2 / w600 / 字距 -0.2。
  static const TextStyle sectionTitle = TextStyle(
    fontSize: AppType.title,
    height: 1.2,
    fontWeight: AppType.titleWeight,
    letterSpacing: -0.2,
  );
}