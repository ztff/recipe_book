import '../../data/db.dart';
import '../../data/db_holder.dart';
import 'shopping_plan.dart';

/// 把选好的菜落成清单，返回给用户看的一句提示；全都没写用料时返回 null。
///
/// 选菜页的「生成清单 / 追加」和菜谱页的「加清单」都走这里，
/// 保证从哪个入口点进来，清单的算法和提示都一样。
String? applyPickedDishes(
  List<PickedDish> dishes, {
  required bool append,
}) {
  final rows = <RecipeRow>[];
  for (final d in dishes) {
    final r = appDb.recipeById(d.recipeId);
    if (r != null) rows.add(r);
  }
  final items = planShopping(
    recipes: rows,
    servings: {for (final d in dishes) d.recipeId: d.servings},
    ingredientsOf: appDb.ingredientsOf,
  );
  if (items.isEmpty) return null;

  // 菜名快照跟着落库：清单里只有合并后的料，不记下这单做过什么菜，
  // 清单页就没法告诉你「红烧排骨 3 人份」。
  final planDishes = [
    for (final d in dishes)
      (recipeId: d.recipeId, name: d.name, servings: d.servings),
  ];

  if (append) {
    final r = appDb.appendShopping(items, dishes: planDishes);
    return '往清单里加了 ' +
        r.added.toString() +
        ' 条' +
        (r.merged > 0 ? '，合并 ' + r.merged.toString() + ' 条' : '');
  }
  // 1.9.114：提示里的条数要用**落库之后**的条数。1.9.113 起 replaceShopping
  // 会按「名称+单位」并同名项，planShopping 出来 11 条、清单上只有 10 行，
  // 提示条说 11 而底栏说「已买 0/10」，同一页两个数对不上。
  final written = mergeSameName(items);
  final mergedCount = items.length - written.length;
  final kept = appDb.replaceShopping(items, dishes: planDishes);
  return '生成 ' +
      written.length.toString() +
      ' 条采购项' +
      (mergedCount > 0 ? '，合并 ' + mergedCount.toString() + ' 条' : '') +
      (kept > 0 ? '，保住了 ' + kept.toString() + ' 条已买' : '');
}
