import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A7：卡里那两行字之间的缝，2 和 4 各管一种关系。
///
/// A4 收"卡的左右上下"、A5 收"卡与卡之间"、A6 收"字段与字段之间"，
/// 这一批收的是**一行标题与它下面那行字**——最小的一层，也是唯一一处
/// 会比 4 网格还小的缝。
///
/// 测绘（1.9.127 全仓）发现裸值分布恰好对应两种关系，不是混乱：
///
/// - `2`：标题 / 数值 ↔ 它的副标题（设置页行标题、统计格数值、选菜卡菜名、
///   编辑页「自动判定」、封面体检卡、随机挑菜卡）——**同一条信息的两半**
/// - `4`：标签 / 控件 ↔ 它下面那句完整说明（复核页「封面」「第 N 步」、
///   裁切页提示、份量控件后的「追加：…」、编辑页分段后的提示）
///
/// 所以这一批不是改数值，是给这两档立名字，并把 11 处裸值收口。
/// 预期实拍差分全 0.000%（除 12b 随机页）。
void main() {
  test('A7 字缝：token 值锁', () {
    final src = File('lib/core/design_tokens.dart').readAsStringSync();
    double? valueOf(String name) {
      final m = RegExp('static const double $name = ([\\d.]+);').firstMatch(src);
      return m == null ? null : double.tryParse(m.group(1)!);
    }

    expect(valueOf('titleGap'), 2, reason: '标题 ↔ 副标题');
    expect(valueOf('noteGap'), 4, reason: '标签/控件 ↔ 它的说明');
  });

  test('A7 字缝：副标题不再有裸 2', () {
    // 只查确实有"标题 + 副标题"这层关系的文件，别把弹层/段落里的 2 也算进来。
    const files = [
      'lib/features/settings/settings_page.dart',
      'lib/features/settings/cover_check_page.dart',
      'lib/features/shopping/pick_tab_page.dart',
      'lib/features/shopping/random_pick_sheet.dart',
      'lib/features/shopping/shopping_page.dart',
      'lib/features/recipes/recipe_edit_page.dart',
    ];
    final bad = <String>[];
    for (final path in files) {
      final src = File(path).readAsStringSync();
      for (final m in RegExp(
        r'SizedBox\(\s*height:\s*2\s*\)',
      ).allMatches(src)) {
        final line = src.substring(0, m.start).split('\n').length;
        bad.add('${path.split('/').last}:$line  ${m.group(0)}');
      }
    }
    expect(
      bad,
      isEmpty,
      reason: '标题与副标题之间请用 AppSpace.titleGap：$bad',
    );
  });

  test('A7 字缝：标签与它的说明不再有裸 4', () {
    const files = [
      'lib/features/recipes/step_crop_page.dart',
      'lib/features/recipes/step_crop_review_page.dart',
      'lib/features/shopping/shopping_actions.dart',
      'lib/features/recipes/recipe_edit_page.dart',
    ];
    final bad = <String>[];
    for (final path in files) {
      final src = File(path).readAsStringSync();
      for (final m in RegExp(
        r'SizedBox\(\s*height:\s*4\s*\)',
      ).allMatches(src)) {
        final line = src.substring(0, m.start).split('\n').length;
        bad.add('${path.split('/').last}:$line  ${m.group(0)}');
      }
    }
    expect(
      bad,
      isEmpty,
      reason: '标签/控件与说明之间请用 AppSpace.noteGap：$bad',
    );
  });

  test('A7 字缝：走 appRowSubtitle 的地方必须配 titleGap', () {
    // 这个函数是"行副标题"的唯一口径（1.9.67 立的）。用了它却没配 titleGap
    // 的地方只有两处 trailing（行尾那个值，不是副标题），排除掉。
    const files = [
      'lib/features/settings/settings_page.dart',
      'lib/features/recipes/recipe_edit_page.dart',
    ];
    for (final path in files) {
      final src = File(path).readAsStringSync();
      final hasSubtitle = src.contains('appRowSubtitle(context)');
      final hasGap = src.contains('AppSpace.titleGap');
      expect(
        hasSubtitle && !hasGap,
        isFalse,
        reason: '$path 用了 appRowSubtitle 却没有 titleGap',
      );
    }
  });
}
