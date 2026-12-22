import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A3：页面左边缘必须落在同一条竖线上。
///
/// 判据只认「页面最外层那一层内边距」——取源码里第一个
/// `EdgeInsets.fromLTRB(a, …)` 的第一个参数。
///
/// 这条规矩 1.8.7 就定了（`AppSpace.page` 的注释：页面左右留白统一用它），
/// 但当时只写了没回填：选菜一直 12、11 个二级页一直 16，
/// 于是三个主 tab 并排切换时内容整体跳 8dp。实测（1080 宽 / dpr 2.625，
/// 每 8 行扫一条横线找第一个与背景差 >8 的点）：首页 x=52、统计 x=52、
/// 选菜 x=31；`x / 2.625` 正好落回 20 / 20 / 12。
///
/// 批二之后全站一个答案：20。
const _tokens = <String, int>{
  'AppSpace.page': 20,
  'AppSpace.lg': 16,
  'AppSpace.md': 12,
  'AppSpace.sm': 8,
  'AppSpace.xl': 24,
  'AppSpace.xxl': 32,
};

String _expand(String path) {
  var src = File(path).readAsStringSync();
  _tokens.forEach((name, value) => src = src.replaceAll(name, '$value'));
  return src;
}

int _firstGutter(String path) {
  final m = RegExp(r'EdgeInsets\.fromLTRB\(\s*(\d+)').firstMatch(_expand(path));
  expect(m, isNotNull, reason: '$path 里没找到页面级的 EdgeInsets.fromLTRB');
  return int.parse(m!.group(1)!);
}

/// 一句话版：所有页面的第一层内边距。
const _pages = <String, String>{
  // 一级（三个主 tab + 设置 + 关于 + 统计）
  '菜谱列表': 'lib/features/recipes/recipe_list_page.dart',
  '选菜': 'lib/features/shopping/pick_tab_page.dart',
  '统计': 'lib/features/stats/stats_page.dart',
  // 二级
  '详情': 'lib/features/recipes/recipe_detail_page.dart',
  '编辑': 'lib/features/recipes/recipe_edit_page.dart',
  '采购清单': 'lib/features/shopping/shopping_page.dart',
  '外观': 'lib/features/settings/appearance_settings_page.dart',
  '烹饪模式': 'lib/features/settings/cook_settings_page.dart',
  '数据与备份': 'lib/features/settings/data_settings_page.dart',
  '识别': 'lib/features/settings/recognition_settings_page.dart',
  '识别规则': 'lib/features/settings/ingredient_rules_page.dart',
  '封面体检': 'lib/features/settings/cover_check_page.dart',
  '缺封面': 'lib/features/settings/missing_covers_page.dart',
  '导航排序': 'lib/features/settings/nav_order_settings_page.dart',
};

void main() {
  test('A3：所有页面的第一层左右留白都是 AppSpace.page', () {
    final got = _pages.map((name, path) => MapEntry(name, _firstGutter(path)));
    // 全表都是 20。值一起错（比如都改成 16）同样算失败——那是改规范，不是修不齐。
    expect(got, {for (final name in _pages.keys) name: 20});
  });

  test('A3：识别规则页的三档已经合一', () {
    // 这一页原来三档：搜索框 12、列表 16、标签行 20。批二都收到 20。
    // 唯一的例外是空态的 24——那是居中块，不参与左缘对齐。
    final all = RegExp(r'EdgeInsets\.fromLTRB\(\s*(\d+)')
        .allMatches(_expand('lib/features/settings/ingredient_rules_page.dart'))
        .map((m) => int.parse(m.group(1)!))
        .toSet();
    expect(all.difference(<int>{20, 24}), isEmpty, reason: '还有 12/16 的档位：$all');
    expect(all.contains(20), isTrue);
  });

  test('A3：批二补漏的三处也是 20', () {
    // 首轮 1440px 实测扫出来的漏项（12-12 二轮）：这三个文件里，
    // 页级那一层当时还是 16，实拍左缘 42px（16dp），比同页别处凸出 4dp。
    const leftovers = [
      'lib/features/recipes/step_crop_review_page.dart', // 检查配图
      'lib/features/recipes/recipe_edit_page.dart', // 步骤节 SliverPadding
      'lib/features/shopping/pick_tab_page.dart', // 底栏通栏纸条内的字
    ];
    for (final path in leftovers) {
      final src = _expand(path);
      expect(
        src.contains('fromLTRB(16,'),
        isFalse,
        reason: '$path 还有 16 的页级内边距',
      );
      expect(
        src.contains('horizontal: 16'),
        isFalse,
        reason: '$path 还有 16 的横向内边距',
      );
    }
    // 检查配图页两处页级内边距（顶部说明条 + 列表）都必须是 20。
    final review = RegExp(r'EdgeInsets\.fromLTRB\(\s*(\d+)')
        .allMatches(_expand('lib/features/recipes/step_crop_review_page.dart'))
        .map((m) => int.parse(m.group(1)!))
        .toSet();
    expect(review, <int>{20});
  });
}
