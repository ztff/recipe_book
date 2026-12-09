import '../core/constants.dart';
import '../core/units.dart';
import 'db.dart';

/// 「3 汤匙」「适量」这种短句：副标题和撤销提示共用一处写法。
///
/// 没量又没模糊单位的行（老数据里「步骤 克」这种脏行）返回空串，
/// 上层据此跳过，别在副标题里写出「另有 克」。
String _qtyPhrase(double? qty, String? unit) {
  final u = (unit ?? '').trim();
  if (kVagueUnits.contains(u)) return u;
  if (qty == null) return '';
  final n = formatQtyCoarse(qty, u.isEmpty ? null : u);
  return u.isEmpty ? n : n + ' ' + u;
}

/// 同名不同单位并成一条（1.9.113）：主量取先出现的那条，其余记进 note。
///
/// 以前合并键是「名称 + 单位」，食用油一道菜写 60 毫升、另一道写 3 汤匙，
/// 清单上就是并排两行，逛超市得自己判断是不是同一瓶。单位之间没有换算
/// 关系（毫升 ↔ 汤匙），硬加会得出一个买不到的数，所以只并成一行，
/// 量各说各的：主行「食用油 60 毫升」，名字下面小字「另有 3 汤匙」。
List<({String name, double? qty, String? unit, int group, String? note})>
    mergeSameName(
  List<({String name, double? qty, String? unit, int group})> items,
) {
  final acc = <String,
      ({String name, double? qty, String? unit, int group, String? note})>{};
  for (final i in items) {
    final old = acc[i.name];
    if (old == null) {
      acc[i.name] = (
        name: i.name,
        qty: i.qty,
        unit: i.unit,
        group: i.group,
        note: null,
      );
      continue;
    }
    if (i.unit == old.unit) {
      // 同单位直接相加：planShopping 已经合过，这里兜的是直接传进来的调用方。
      acc[i.name] = (
        name: old.name,
        qty: i.qty == null ? old.qty : (old.qty ?? 0) + i.qty!,
        unit: old.unit,
        group: old.group,
        note: old.note,
      );
      continue;
    }
    final extra = _qtyPhrase(i.qty, i.unit);
    if (extra.isEmpty) continue;
    acc[i.name] = (
      name: old.name,
      qty: old.qty,
      unit: old.unit,
      group: old.group,
      note: old.note == null ? '另有 ' + extra : old.note! + '、' + extra,
    );
  }
  return acc.values.toList();
}

/// 采购清单相关的读写。
///
/// 1.7.51 从 `db.dart` 拆出来（那个文件 1359 行里塞了菜谱、清单、统计三套 SQL）。
/// 用 extension 而不是子类：`db.replaceShopping(...)` 这类调用点一行都不用改，
/// `db.dart` 里 `export` 这个文件，用的人只 import db.dart 就行。
///
/// 这里只用 [AppDb.raw] / [AppDb.ping] / [AppDb.watchRows] 三个公开入口，
/// 不碰 AppDb 的私有成员——扩展在别的库里，本来也碰不到。
extension ShoppingQueries on AppDb {
Stream<List<ShoppingRow>> watchShopping() => watchRows(shoppingItems);
List<ShoppingRow> shoppingItems() => raw
    .select('SELECT * FROM shopping_items ORDER BY sort_group, name')
    .map(ShoppingRow.fromRow)
    .toList();

/// 这份清单是哪几道菜算出来的（清单页顶部照着念的那条）。
Stream<List<PlanDish>> watchShoppingPlan() => watchRows(shoppingPlan);
List<PlanDish> shoppingPlan() => raw
    .select('SELECT * FROM shopping_plan_dishes ORDER BY position, id')
    .map(PlanDish.fromRow)
    .toList();

/// 用 [items] 重建清单，但「名称+单位」相同的项保留已买状态。
///
/// 以前是整表删了重插，买到一半回去多勾一道菜再点生成，已勾的全变回未勾，
/// 对着超市货架得重新勾一遍。返回保住了几条已买。
///
/// [dishes] 是这一单由哪几道菜算出来的，跟着一起换掉——菜名和料必须对得上，
/// 不能出现「清单里有排骨，顶上写着葱油拌面」。
int replaceShopping(
  List<({String name, double? qty, String? unit, int group})> items, {
  List<({int recipeId, String name, int servings})> dishes = const [],
}) {
  // 记住「这条买了多少」而不是只记住勾没勾：改了人数重新生成，
  // 需求量会涨，光留一个勾会显示成买够了，逛超市就少买。
  final byNameUnit = <String, ({bool checked, double? bought})>{};
  // 1.9.113：名字这层也建一份索引。同名不同单位并成一条之后，旧库里
  // 「食用油 3 汤匙」那行勾上了、新清单主行是「60 毫升」，只按 name|unit
  // 找会把勾丢掉；退一步按名字认领，本来也是同一瓶油。
  final byName = <String, ({bool checked, double? bought})>{};
  for (final r in shoppingItems()) {
    // 老数据只有勾没记量，就按「勾那一刻要的多少」当成已买量。
    final rec = (
      checked: r.checked,
      bought: r.boughtQty ?? (r.checked ? r.qty : null),
    );
    byNameUnit[r.name + '|' + (r.unit ?? '')] = rec;
    byName.putIfAbsent(r.name, () => rec);
  }
  final rows = mergeSameName(items);
  var kept = 0;
  raw.execute('BEGIN');
  try {
    raw.execute('DELETE FROM shopping_items');
    for (final i in rows) {
      final before =
          byNameUnit[i.name + '|' + (i.unit ?? '')] ?? byName[i.name];
      // 勾着，或者记过已买量，都算「买过一点」。只认 checked 的话，
      // 上一轮因为没买够被放开勾的那条，下一轮就会被当成从没买过。
      final wasBought = before != null &&
          (before.checked || before.bought != null);
      final bought = before?.bought;
      final need = i.qty;
      // 三种情况分开写，别挤成一个布尔表达式：
      // - 从来没买过 → 不勾
      // - 买过但没记量（「适量」这种模糊量）→ 照旧算已买
      // - 记过量：买够了才算已买，需求量涨了就放开勾，留着已买量算「还差」
      bool checked;
      if (!wasBought) {
        checked = false;
      } else if (bought == null || need == null) {
        checked = true;
      } else {
        checked = bought >= need;
      }
      if (checked) kept++;
      raw.execute(
        'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, bought_qty, note) '
        'VALUES (?,?,?,?,?,?,?)',
        [i.name, i.qty, i.unit, checked ? 1 : 0, i.group, bought, i.note],
      );
    }
    raw.execute('DELETE FROM shopping_plan_dishes');
    for (var i = 0; i < dishes.length; i++) {
      raw.execute(
        'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) VALUES (?,?,?,?)',
        [dishes[i].recipeId, dishes[i].name, dishes[i].servings, i],
      );
    }
    raw.execute('COMMIT');
  } catch (e) {
    raw.execute('ROLLBACK');
    rethrow;
  }
  ping();
  return kept;
}

/// 整份写回一份清单（连每条的已买状态和已买量），给「撤销替换」用。
///
/// [replaceShopping] 是按「名称+单位」推已买的，还原旧数据时会把勾丢掉，
/// 所以这里必须原样写回。
void restoreShopping(
  List<ShoppingRow> items,
  List<PlanDish> dishes,
) {
  raw.execute('BEGIN');
  try {
    raw.execute('DELETE FROM shopping_items');
    for (final i in items) {
      raw.execute(
        'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, bought_qty, note) '
        'VALUES (?,?,?,?,?,?,?)',
        [i.name, i.qty, i.unit, i.checked ? 1 : 0, i.sortGroup, i.boughtQty, i.note],
      );
    }
    raw.execute('DELETE FROM shopping_plan_dishes');
    for (var i = 0; i < dishes.length; i++) {
      raw.execute(
        'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) VALUES (?,?,?,?)',
        [dishes[i].recipeId, dishes[i].name, dishes[i].servings, i],
      );
    }
    raw.execute('COMMIT');
  } catch (e) {
    raw.execute('ROLLBACK');
    rethrow;
  }
  ping();
}

/// 把一批项并进现有清单（「追加」用的）。
///
/// 同名同单位的并成一条、数量相加，并把勾去掉——又添了量说明还得再买；
/// 数量有一方为空时保留原来的量，不然会把「盐 适量」这种算成 0。
/// 同名不同单位的（1.9.113）不新增行，把新那条的量并进原有的「另有 …」，
/// 否则追加一道用汤匙量油的菜，清单上又会多出一行食用油。
/// 返回（新增几条、合并了几条）。
///
/// [dishes] 里同一道菜再次追加时人份相加，菜名条不会出现两遍红烧排骨。
({int added, int merged}) appendShopping(
  List<({String name, double? qty, String? unit, int group})> items, {
  List<({int recipeId, String name, int servings})> dishes = const [],
}) {
  final existing = <String, ShoppingRow>{};
  for (final s in shoppingItems()) {
    existing[s.name + '|' + (s.unit ?? '')] = s;
  }
  // 同名兜底：库里这条是「毫升」，追加进来的是「汤匙」，也认成同一行。
  final byName = <String, ShoppingRow>{
    for (final s in existing.values) s.name: s,
  };
  final planned = <int, int>{
    for (final d in shoppingPlan()) d.recipeId: d.servings,
  };
  var added = 0;
  var merged = 0;
  raw.execute('BEGIN');
  try {
    for (final i in items) {
      final key = i.name + '|' + (i.unit ?? '');
      final old = existing[key] ?? byName[i.name];
      if (old == null) {
        raw.execute(
          'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, note) '
          'VALUES (?,?,?,0,?,?)',
          [i.name, i.qty, i.unit, i.group, null],
        );
        added++;
      } else if (old.name + '|' + (old.unit ?? '') != key) {
        // 同名不同单位：只把量写进副标题，主行的数和单位不动。
        final extra = _qtyPhrase(i.qty, i.unit);
        if (extra.isNotEmpty) {
          final note =
              old.note == null ? '另有 ' + extra : old.note! + '、' + extra;
          raw.execute(
            'UPDATE shopping_items SET note = ?, checked = 0, bought_qty = ? WHERE id = ?',
            [note, old.boughtQty ?? (old.checked ? old.qty : null), old.id],
          );
          final next = ShoppingRow(
            id: old.id,
            name: old.name,
            qty: old.qty,
            unit: old.unit,
            checked: false,
            sortGroup: old.sortGroup,
            boughtQty: old.boughtQty ?? (old.checked ? old.qty : null),
            note: note,
          );
          existing[key] = next;
          byName[old.name] = next;
          merged++;
        }
      } else {
        final qty = i.qty == null ? old.qty : (old.qty ?? 0) + i.qty!;
        // 已买量留着：又添了一份，之前买的那份仍然算数，
        // 界面据此显示「已买 500 克 · 还差 500 克」。
        final bought = old.boughtQty ?? (old.checked ? old.qty : null);
        raw.execute(
          'UPDATE shopping_items SET qty = ?, checked = 0, bought_qty = ? WHERE id = ?',
          [qty, bought, old.id],
        );
        merged++;
      }
    }
    var nextPos = planned.length;
    for (final d in dishes) {
      final same = raw.select(
        'SELECT id, servings FROM shopping_plan_dishes WHERE recipe_id = ?',
        [d.recipeId],
      );
      if (same.isEmpty) {
        raw.execute(
          'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) '
          'VALUES (?,?,?,?)',
          [d.recipeId, d.name, d.servings, nextPos],
        );
        nextPos++;
      } else {
        final row = same.first;
        raw.execute(
          'UPDATE shopping_plan_dishes SET servings = ? WHERE id = ?',
          [((row['servings'] as int?) ?? 2) + d.servings, row['id'] as int],
        );
      }
    }
    raw.execute('COMMIT');
  } catch (e) {
    raw.execute('ROLLBACK');
    rethrow;
  }
  ping();
  return (added: added, merged: merged);
}

/// 整组勾上 / 取消。点分组标题时用。
///
/// 别在界面里 for 循环逐条 toggleShopping：一组十几项就是十几次写库、
/// 十几次 `ping()`，清单那条流会跟着重建十几次，点了会卡一下。
void setShoppingChecked(List<int> ids, bool checked) {
  if (ids.isEmpty) return;
  final marks = List.filled(ids.length, '?').join(',');
  if (checked) {
    raw.execute(
      'UPDATE shopping_items SET checked = 1, '
      'bought_qty = COALESCE(bought_qty, qty) WHERE id IN ($marks)',
      ids,
    );
  } else {
    raw.execute(
      'UPDATE shopping_items SET checked = 0, bought_qty = NULL WHERE id IN ($marks)',
      ids,
    );
  }
  ping();
}

/// 手动加一条（清单里塞个「垃圾袋」这种）。
int addShoppingItem({
  required String name,
  double? qty,
  String? unit,
  int group = 0,
  /// 1.8.100：撤销删除时要把「勾了没」「买了多少」一起放回去，
  /// 只补名字和数量会把已经买过的那条变成没买。
  bool checked = false,
  double? boughtQty,
  /// 1.9.113：同名不同单位那条的副标题（「另有 3 汤匙」）。撤销删除时
  /// 也得原样带回来，否则删一下再撤销，两行又变回一行且丢了另一个单位。
  String? note,
}) {
  raw.execute(
    'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, bought_qty, note) '
    'VALUES (?,?,?,?,?,?,?)',
    [name, qty, unit, checked ? 1 : 0, group, boughtQty, note],
  );
  final id = raw.lastInsertRowId;
  ping();
  return id;
}

/// 改清单里的某一项。没传的字段保持原样。
///
/// 副标题（`note`）一律清掉：那一行是自动合并出来的摘录，用户既然手工
/// 改过名称或数量，就按手工的来——留着会显示「另有 3 汤匙」而主量已经
/// 不是原来那条。
void updateShoppingItem(
  int id, {
  String? name,
  double? qty,
  bool clearQty = false,
  String? unit,
  int? group,
}) {
  final old = raw.select('SELECT * FROM shopping_items WHERE id = ?', [id]);
  if (old.isEmpty) return;
  final r = ShoppingRow.fromRow(old.first);
  raw.execute(
    'UPDATE shopping_items SET name = ?, qty = ?, unit = ?, sort_group = ?, note = NULL '
    'WHERE id = ?',
    [
      (name ?? r.name).trim(),
      clearQty ? null : (qty ?? r.qty),
      unit ?? r.unit,
      group ?? r.sortGroup,
      id,
    ],
  );
  ping();
}

void deleteShoppingItem(int id) {
  raw.execute('DELETE FROM shopping_items WHERE id = ?', [id]);
  ping();
}

/// 勾上时顺手记下「这条当时要多少」，改了人数重新生成才分得清买够没买够。
/// 取消勾就把记录一并清掉，不然会显示「已买 500 克」但其实没买。
void toggleShopping(int id, bool checked) {
  if (checked) {
    raw.execute(
      'UPDATE shopping_items SET checked = 1, '
      'bought_qty = COALESCE(bought_qty, qty) WHERE id = ?',
      [id],
    );
  } else {
    raw.execute(
      'UPDATE shopping_items SET checked = 0, bought_qty = NULL WHERE id = ?',
      [id],
    );
  }
  ping();
}

void clearShopping() {
  raw.execute('DELETE FROM shopping_items');
  raw.execute('DELETE FROM shopping_plan_dishes');
  ping();
}
}
