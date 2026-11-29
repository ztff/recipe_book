import 'dart:math';

import '../data/db.dart';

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

/// 从 [pool] 里按权重随机挑 [count] 道不重复的菜。
///
/// 已经挑过的菜系会被降到 0.35 倍，尽量凑成一桌有荤有素的搭配，
/// 而不是三道排骨。挑不满（池子比 [count] 小）就有几道给几道。
///
/// [exclude] 里的菜不参与（比如「换一批」时排除刚看过的那几道）；
/// 如果排除后什么都不剩，就忽略排除、照常从池子里挑。
List<RecipeRow> pickRandomDishes(
  List<RecipeRow> pool,
  int count, {
  Random? random,
  DateTime? now,
  Set<int> exclude = const {},
}) {
  if (count <= 0 || pool.isEmpty) return const [];
  final rng = random ?? Random();
  final at = now ?? DateTime.now();
  var candidates = pool.where((r) => !exclude.contains(r.id)).toList();
  if (candidates.isEmpty) candidates = pool.toList();

  final out = <RecipeRow>[];
  final cuisines = <String>{};
  while (out.length < count && candidates.isNotEmpty) {
    final weights = [
      for (final r in candidates)
        _weight(r, at) * (cuisines.contains(r.cuisine) ? 0.35 : 1.0),
    ];
    final total = weights.fold<double>(0, (a, b) => a + b);
    var x = rng.nextDouble() * total;
    var idx = 0;
    for (; idx < weights.length; idx++) {
      x -= weights[idx];
      if (x <= 0) break;
    }
    if (idx >= candidates.length) idx = candidates.length - 1;
    final pick = candidates.removeAt(idx);
    out.add(pick);
    cuisines.add(pick.cuisine);
  }
  return out;
}
