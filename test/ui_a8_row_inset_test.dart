import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A8：编辑页用料行里那三个"填什么"的槽，内边收成同一个数。
///
/// 这一行（135% 下是两行）由四段组成：分组签 / 名称 / 数量 / 单位。改之前
/// 三个槽的文字左起点是三个数——
///
/// - 分组签 `8`：chip 的脚垫
/// - 名称、数量 `16`：`M3ETextFieldTheme.horizontalPadding` 的默认，我们没覆盖
/// - 单位 `12`：这个盒子是自绘的，内边手写
///
/// 8 / 16 / 12 并排在同一行，135% 下「200」「克」比上面的「细面条」往里缩
/// 4dp，读起来像单位盒窄了一截（`a8-edit-ing.png`）。
///
/// 口径：**输入类的槽统一 `AppSpace.lg`（= M3E 的 16），chip 不跟**。
/// chip 是标签不是槽，8 是它的标准脚垫；改 16 会让「调料」两个字在 135%
/// 下把整行宽度吃掉。
void main() {
  const widgets = 'lib/features/recipes/recipe_edit_widgets.dart';
  const sections = 'lib/features/recipes/recipe_detail_sections.dart';

  test('A8 用料行：单位盒内边走 AppSpace.lg', () {
    final src = File(widgets).readAsStringSync();
    expect(
      src.contains('padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg)'),
      isTrue,
      reason: '单位盒的横向内边要跟 M3E 输入框的 16 对齐',
    );
    expect(
      RegExp(r'EdgeInsets\.symmetric\(horizontal: 12\)').hasMatch(src),
      isFalse,
      reason: '单位盒不许再写裸 12',
    );
  });

  test('A8 用料行：分组签保持 chip 脚垫 8', () {
    final src = File(widgets).readAsStringSync();
    expect(
      src.contains('EdgeInsets.symmetric(horizontal: 8, vertical: 6)'),
      isTrue,
      reason: '分组签是 chip，8 是它的脚垫；跟 16 会让它吃掉整行',
    );
  });

  test('A8 详情页用料行：名称与用量之间走 token', () {
    final src = File(sections).readAsStringSync();
    expect(
      RegExp(r'SizedBox\(width: 12\)').hasMatch(src),
      isFalse,
      reason: '详情页用料行的段间缝要写 AppSpace.md',
    );
  });

  test('A8 字阶（乙）：烹饪模式用料行两边同字号，且与详情页一致', () {
    final src = File('lib/features/cook/cook_mode_page.dart').readAsStringSync();
    // 左边菜名与右边用量都必须显式写字号；菜名那处以前是裸 Text。
    expect(
      RegExp(r'Expanded\(child: Text\(i\.name\)\)').hasMatch(src),
      isFalse,
      reason: '菜名不许靠继承主题（继承的是 bodyLarge 16）',
    );
    // 1.9.127 A8 乙·续：两边都改成 AppType.body（15），与详情页用料行同一档。
    // 上一版统一到 bodyMedium（14），和详情页对不上，这一版不再允许出现。
    expect(
      src.contains('textTheme.bodyMedium'),
      isFalse,
      reason: '用料行两处都取 AppType.body(15)，不再用 bodyMedium(14)',
    );
    expect(
      RegExp(r'fontSize: AppType\.body').allMatches(src).length,
      greaterThanOrEqualTo(2),
      reason: '菜名与用量各写一次 AppType.body',
    );
  });
}
