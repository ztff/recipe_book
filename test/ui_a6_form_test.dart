import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A6：编辑页表单字段之间的节奏。
///
/// 这一页是唯一一张长表单（封面、菜名、说明、小贴士、菜系、口味、类型、
/// 难度、用时、份量、标签），字段间距原本是 16 / 12 混着：只有「菜名 → 说明」
/// 和「说明 → 小贴士」两个是 12，其余全 16，且没有一行注释。
///
/// 定下来的口径：
/// - **字段之间一律 16**（`AppSpace.lg`）。三个纯文本输入框靠 12 糊在一起，
///   在 135% 下读成一整块大输入区；组与组的界线交给标签去说。
/// - **标签 ↔ 它的控件 6**（`AppSpace.pair`，与 A4 同一口径）。
/// - **分组标题之上 24**（`AppSpace.groupTop`）：「食材」「步骤」是带图标的
///   小标题，属分组，不是详情页那种大段标题（那个是 `section` 32）。
/// - 弹窗（`_askChoice`：标题 + 选项 + 新建输入）内部不归此测。
void main() {
  test('A6 表单：编辑页字段间距全走 AppSpace.lg', () {
    final src = File('lib/features/recipes/recipe_edit_page.dart')
        .readAsStringSync();

    // 主表单 9 处 16：封面、菜名、说明、小贴士、菜系行、类型、难度、用时、份量、标签
    final lg = RegExp('SizedBox\\(height: AppSpace\\.lg\\)')
        .allMatches(src)
        .length;
    expect(lg, greaterThanOrEqualTo(7), reason: '字段间距 token 比预期少：$lg');

    // 弹窗里那两处裸值留着（`_askChoice` 是独立的一小块，不跟表单同拍）
    final bare = RegExp(r'SizedBox\(height: (12|16|20|24)\)')
        .allMatches(src)
        .length;
    expect(bare, lessThanOrEqualTo(2), reason: '编辑页还有 $bare 处裸间距，表单里应该一处都没有');

    // 12 这个折中值在主表单里彻底消失（弹窗里最多留一处）
    final twelve = RegExp(r'SizedBox\(height: 12\)').allMatches(src).length;
    expect(twelve, lessThanOrEqualTo(1), reason: '字段之间不该再出现 12：$twelve');
  });

  test('A6 表单：「食材」「步骤」是分组标题，走 groupTop 不走 section', () {
    final src = File('lib/features/recipes/recipe_edit_page.dart')
        .readAsStringSync();

    final bad = <String>[];
    var checked = 0;
    for (final m in RegExp(r'EditSectionHeader\(').allMatches(src)) {
      checked++;
      final before = src.substring(
        (m.start - 200).clamp(0, src.length),
        m.start,
      );
      final line = src.substring(0, m.start).split('\n').length;
      if (before.contains('AppSpace.section')) {
        bad.add('recipe_edit_page.dart:$line 用 section 32 顶分组标题');
      }
      if (!before.contains('AppSpace.groupTop')) {
        bad.add('recipe_edit_page.dart:$line 分组标题前没有 groupTop');
      }
    }
    expect(checked, 2, reason: '编辑页的分组标题应该是「食材」「步骤」两个，实得 $checked');
    expect(bad, isEmpty, reason: '$bad');
  });
}
