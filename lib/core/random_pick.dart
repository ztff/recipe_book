import 'dart:math';

import '../data/db.dart';
import 'dish_kind.dart';

/// 随机挑菜的权重：想吃到的更常出现，刚吃过的少出现。
///
/// 纯随机会连着三天推同一道菜。这里按「多久没做」和「上次评分」加权：
/// - 三天内做过：× 0.2，两周内：× 0.55
/// - 评分 4 分以上：× 1.8，1~2 分：× 0.7
/// 权重恒大于 0，所以候选池非空时一定能挑到菜。
double _weight(RecipeRow r, DateTime now) {
  var w = 1.0;
  final last = r.lastCookedAt;
  if (last != null) {
    final days = now.difference(last).inDays;
    if (days < 3) {
      w *= 0.2;
    } else if (days < 14) {
      w *= 0.55;
    }
  }
  final rating = r.lastRating ?? 0;
  if (rating >= 4) {
    w *= 1.8;
  } else if (rating > 0 && rating <= 2) {
    w *= 0.7;
  }
  return w;
}

/// 一桌菜怎么分荤素。null 表示「随便是什么」。
///
/// 2 道 1 荤 1 素；3 道 1 荤 1 素 + 1 道随意；4 道 2 荤 1 素 + 随意；
/// 5 道 2 荤 2 素 + 随意。其它道数（1 道、6 道以上）不做配比。
List<DishKind?> balancedSlots(int count) => switch (count) {
      2 => const [DishKind.meat, DishKind.veg],
      3 => const [DishKind.meat, DishKind.veg, null],
      4 => const [DishKind.meat, DishKind.meat, DishKind.veg, null],
      5 => const [DishKind.meat, DishKind.meat, DishKind.veg, DishKind.veg, null],
      _ => const [],
    };

int _rollIndex(
  List<RecipeRow> cand,
  DateTime at,
  Set<String> cuisines,
  Random rng,
) {
  if (cand.isEmpty) return -1;
  final weights = [
    for (final r in cand)
      _weight(r, at) * (cuisines.contains(r.cuisine) ? 0.35 : 1.0),
  ];
  final total = weights.fold<double>(0, (a, b) => a + b);
  var x = rng.nextDouble() * total;
  var idx = 0;
  for (; idx < weights.length; idx++) {
    x -= weights[idx];
    if (x <= 0) break;
  }
  return idx >= cand.length ? cand.length - 1 : idx;
}

/// 从 [pool] 里按权重随机挑 [count] 道不重复的菜。
///
/// [kindOf] 给了就按荤素配比挑（见 [balancedSlots]）：先补这一格该有的荤/素，
/// 那一类不够就退回全池，不硬凑；同类菜系已经挑过的降到 0.35 倍，
/// 尽量凑成一桌有荤有素的搭配，而不是三道排骨。
/// 挑不满（池子比 [count] 小）就有几道给几道。
///
/// [exclude] 里的菜不参与（比如「换一批」时排除刚看过的那几道）；
/// 如果排除后什么都不剩，就忽略排除、照常从池子里挑。
List<RecipeRow> pickRandomDishes(
  List<RecipeRow> pool,
  int count, {
  Random? random,
  DateTime? now,
  Set<int> exclude = const {},
  DishKind Function(RecipeRow recipe)? kindOf,
  bool balanced = true,
}) {
  if (count <= 0 || pool.isEmpty) return const [];
  final rng = random ?? Random();
  final at = now ?? DateTime.now();
  var candidates = pool.where((r) => !exclude.contains(r.id)).toList();
  if (candidates.isEmpty) candidates = pool.toList();

  final slots = (balanced && kindOf != null)
      ? balancedSlots(count)
      : const <DishKind?>[];

  final out = <RecipeRow>[];
  final cuisines = <String>{};
  while (out.length < count && candidates.isNotEmpty) {
    final want = out.length < slots.length ? slots[out.length] : null;
    List<RecipeRow> bucket = candidates;
    if (want != null) {
      final same = candidates.where((r) => kindOf!(r) == want).toList();
      if (same.isNotEmpty) bucket = same;
    }
    final i = _rollIndex(bucket, at, cuisines, rng);
    if (i < 0) break;
    final pick = bucket[i];
    candidates.remove(pick);
    out.add(pick);
    cuisines.add(pick.cuisine);
  }
  return out;
}
