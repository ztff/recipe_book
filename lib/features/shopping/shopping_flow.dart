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
  final kept = appDb.replaceShopping(items, dishes: planDishes);
  return '生成 ' +
      items.length.toString() +
      ' 条采购项' +
      (kept > 0 ? '，保住了 ' + kept.toString() + ' 条已买' : '');
}
