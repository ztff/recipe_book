import '../../core/constants.dart';
import '../../core/servings_scale.dart';
import '../../data/db.dart';

/// 一次「选菜」的结果：选了哪些菜、各自按几人份做。
class PickedDish {
  const PickedDish({
    required this.recipeId,
    required this.name,
    required this.servings,
  });

  final int recipeId;
  final String name;
  final int servings;
}

/// 清单里一条待采购的料（还没落库）。
typedef PlannedItem = ({String name, double? qty, String? unit, int group});

/// 分组名 → 排序用的组号；不认识的分组统一排到最后。
int ingredientGroupIndex(String group) {
  final i = kIngredientGroups.indexOf(group);
  return i < 0 ? kIngredientGroups.length : i;
}

/// 把选中的菜摊成一张采购清单：同名同单位合并成一条，数量按份量缩放。
///
/// 选菜页和「今天吃什么」都走这里，保证从哪个入口生成的清单都一样。
List<PlannedItem> planShopping({
  required List<RecipeRow> recipes,
  required Map<int, int> servings,
  required List<IngredientRow> Function(int recipeId) ingredientsOf,
}) {
  final acc = <String, PlannedItem>{};
  for (final r in recipes) {
    final base = r.servings <= 0 ? kMinServings : r.servings;
    final target = (servings[r.id] ?? base).clamp(kMinServings, kMaxServings);
    for (final i in ingredientsOf(r.id)) {
      final name = i.name.trim();
      if (name.isEmpty) continue;
      final unit = (i.unit ?? '').trim();
      final key = name + '|' + unit;
      final qty = scaleQty(i.qty, base, target);
      final old = acc[key];
      if (old == null) {
        acc[key] = (
          name: name,
          qty: qty,
          unit: unit.isEmpty ? null : unit,
          group: ingredientGroupIndex(i.grp),
        );
      } else if (qty != null) {
        acc[key] = (
          name: old.name,
          qty: (old.qty ?? 0) + qty,
          unit: old.unit,
          group: old.group,
        );
      }
    }
  }
  final items = acc.values.toList()
    ..sort((a, b) {
      final g = a.group.compareTo(b.group);
      return g != 0 ? g : a.name.compareTo(b.name);
    });
  return items;
}
