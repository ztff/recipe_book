import 'package:material_ui/material_ui.dart';

/// 底部导航的四个页面。顺序存在设置里（存的是枚举的 name），
/// 手机上按 NavigationBar 摆，宽屏按 NavigationRail 摆，两边同一份顺序。
enum NavPage { recipes, pick, stats, settings }

const List<NavPage> kDefaultNavOrder = [
  NavPage.recipes,
  NavPage.pick,
  NavPage.stats,
  NavPage.settings,
];

String navPageLabel(NavPage p) => switch (p) {
      NavPage.recipes => '菜谱',
      NavPage.pick => '选菜',
      NavPage.stats => '统计',
      NavPage.settings => '设置',
    };

/// 设置里调序时给的一句说明，顺便让用户知道点进去是什么。
String navPageHint(NavPage p) => switch (p) {
      NavPage.recipes => '菜谱列表、搜索、记一道新菜',
      NavPage.pick => '挑菜、生成采购清单',
      NavPage.stats => '做过多少、最常做什么',
      NavPage.settings => '外观、数据备份、导航栏',
    };

IconData navPageIcon(NavPage p) => switch (p) {
      NavPage.recipes => Icons.restaurant_menu,
      NavPage.pick => Icons.shopping_basket_outlined,
      NavPage.stats => Icons.insights_outlined,
      NavPage.settings => Icons.settings_outlined,
    };

/// 选中态用实心图标，和 Material 3 的 NavigationBar 习惯一致。
IconData navPageSelectedIcon(NavPage p) => switch (p) {
      NavPage.recipes => Icons.restaurant_menu,
      NavPage.pick => Icons.shopping_basket,
      NavPage.stats => Icons.insights,
      NavPage.settings => Icons.settings,
    };

/// 把存下来的字符串还原成顺序：认不出的丢掉，缺的补在最后。
///
/// 补最后这一步是为了「以后加了新页面」不会因为老数据里没它就不显示。
List<NavPage> parseNavOrder(String? raw) {
  final out = <NavPage>[];
  for (final part in (raw ?? '').split(',')) {
    final name = part.trim();
    if (name.isEmpty) continue;
    for (final p in NavPage.values) {
      if (p.name == name && !out.contains(p)) out.add(p);
    }
  }
  for (final p in NavPage.values) {
    if (!out.contains(p)) out.add(p);
  }
  return out;
}

/// 存进 app_settings 的字符串形式。
String encodeNavOrder(List<NavPage> order) =>
    [for (final p in order) p.name].join(',');
