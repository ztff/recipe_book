import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../core/constants.dart';
import '../core/ingredient_rules.dart';
import '../core/paths.dart';
import '../core/pinyin.dart';
import '../core/screenshot_parser.dart';
import 'image_store.dart';

/// 按业务拆出去的查询扩展（`db_shopping.dart`）。
/// 用的人只 import 这个文件，`db.replaceShopping(...)` 之类的调用不用改。
export 'db_shopping.dart';

class RecipeRow {
  RecipeRow({
    required this.id,
    required this.name,
    required this.searchKey,
    this.description,
    required this.cuisine,
    required this.taste,
    required this.difficulty,
    required this.minutes,
    required this.servings,
    this.imagePath,
    this.tips,
    required this.tagsText,
    required this.cookCount,
    this.lastCookedAt,
    this.lastRating,
    required this.createdAt,
    required this.updatedAt,
    this.kind = '',
    this.coverKind,
    this.isFavorite = false,
    this.wantToCook = false,
  });

  final int id;
  final String name;
  final String searchKey;
  final String? description;
  final String cuisine;
  final String taste;
  final int difficulty;
  final int minutes;
  final int servings;
  final String? imagePath;

  /// 小贴士：成品图下方的补充说明，可能有多行。
  final String? tips;
  final String tagsText;
  final int cookCount;
  final DateTime? lastCookedAt;
  final int? lastRating;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 手动选的荤/素/主食（DishKind 的 name）。空串表示没选过，
  /// 让 dish_kind 按菜名/用料自动判。
  final String kind;

  /// 这张封面是什么（1.9.126）。`photo` = 照片，`shot` = 从整屏截图裁出来的，
  /// null = 还没判过。
  ///
  /// 为什么入库而不是在卡片里判：判据要读文件、解一张 64 宽缩略图。列表一帧要
  /// build 四张卡，放进去就是滚动掉帧；而且判完再切会让卡片"先糊一下再变色"。
  /// 存成列之后渲染路径只读一个字符串，零成本，也没有闪。
  final String? coverKind;

  /// 收藏 / 想做（1.9.151）。两个独立标记：收藏是常做/爱做，想做是待尝试，
  /// 都不参与更新时间，切换时不会把菜顶到「最近更新」最前面。
  final bool isFavorite;
  final bool wantToCook;

  /// 这张封面是不是截图裁的——是的话不铺图，直接画菜系色卡。
  ///
  /// 没判过（null）一律当不是：宁可先照旧铺图，也不给一张正常照片平白变成
  /// 一块色。后台扫完会把结论写回来，下一次刷新就正了。
  bool get coverIsShot => coverKind == 'shot';

  /// 有没有一张**读得出来**的封面（1.9.99）。
  ///
  /// 列表页每帧都要问这件事：`placeholderIndexFor` 扫全表一遍、`itemBuilder`
  /// 对每项还要问两次「下一行是不是紧凑行」。而底层的 `hasCoverImage` 是
  /// `File.existsSync()`——同步文件 IO。50 道菜的一屏就是每帧几十次 stat。
  ///
  /// 这里按实例缓存一次。缓存不会过期得不是时候：图片的增删都会 `_ping()`
  /// 触发重新查询，拿到的是新的 RecipeRow 实例，缓存自然作废。
  bool get hasCover {
    final p = imagePath;
    if (p == null || p.isEmpty) return false;
    return _hasCover ??= imageExists(p);
  }

  bool? _hasCover;

  /// 就地补完封面后调用：让缓存重新问一次文件。
  ///
  /// 补图这条路只 `setState` 不换数据源，同一个 RecipeRow 实例还活着，
  /// 不清缓存的话色卡永远长不成真封面。
  void forgetCover() => _hasCover = null;

  List<String> get tags => tagsText
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  factory RecipeRow.fromRow(Row r) => RecipeRow(
    id: r['id'] as int,
    name: r['name'] as String,
    searchKey: (r['search_key'] as String?) ?? '',
    description: r['description'] as String?,
    cuisine: (r['cuisine'] as String?) ?? '家常',
    taste: (r['taste'] as String?) ?? '咸鲜',
    difficulty: (r['difficulty'] as int?) ?? 1,
    minutes: (r['minutes'] as int?) ?? 30,
    servings: (r['servings'] as int?) ?? 2,
    imagePath: r['image_path'] as String?,
    tips: r['tips'] as String?,
    tagsText: (r['tags_text'] as String?) ?? '',
    cookCount: (r['cook_count'] as int?) ?? 0,
    lastCookedAt: _dt(r['last_cooked_at']),
    lastRating: r['last_rating'] as int?,
    createdAt: _dt(r['created_at']) ?? DateTime.now(),
    updatedAt: _dt(r['updated_at']) ?? DateTime.now(),
    kind: (r['kind'] as String?) ?? '',
    coverKind: r['cover_kind'] as String?,
    isFavorite: ((r['favorite'] as int?) ?? 0) == 1,
    wantToCook: ((r['want_to_cook'] as int?) ?? 0) == 1,
  );
}

DateTime? _dt(Object? v) =>
    v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

class IngredientRow {
  IngredientRow({
    required this.id,
    required this.recipeId,
    required this.grp,
    required this.name,
    this.qty,
    this.unit,
    required this.position,
  });

  final int id;
  final int recipeId;
  final String grp;
  final String name;
  final double? qty;
  final String? unit;
  final int position;

  factory IngredientRow.fromRow(Row r) => IngredientRow(
    id: r['id'] as int,
    recipeId: r['recipe_id'] as int,
    grp: (r['grp'] as String?) ?? '主料',
    name: r['name'] as String,
    qty: (r['qty'] as num?)?.toDouble(),
    unit: r['unit'] as String?,
    position: (r['position'] as int?) ?? 0,
  );
}

class StepRow {
  StepRow({
    required this.id,
    required this.recipeId,
    required this.position,
    required this.text,
    this.timerSeconds,
    this.imagePath,
  });

  final int id;
  final int recipeId;
  final int position;
  final String text;
  final int? timerSeconds;
  final String? imagePath;

  factory StepRow.fromRow(Row r) => StepRow(
    id: r['id'] as int,
    recipeId: r['recipe_id'] as int,
    position: (r['position'] as int?) ?? 0,
    text: r['text'] as String,
    timerSeconds: r['timer_seconds'] as int?,
    imagePath: r['image_path'] as String?,
  );
}

class CookLogRow {
  CookLogRow({
    required this.id,
    required this.recipeId,
    required this.cookedAt,
    this.rating,
    this.note,
  });
  final int id;
  final int recipeId;
  final DateTime cookedAt;
  final int? rating;
  final String? note;

  factory CookLogRow.fromRow(Row r) => CookLogRow(
    id: r['id'] as int,
    recipeId: r['recipe_id'] as int,
    cookedAt: _dt(r['cooked_at']) ?? DateTime.now(),
    rating: r['rating'] as int?,
    note: r['note'] as String?,
  );
}

class ShoppingRow {
  ShoppingRow({
    required this.id,
    required this.name,
    this.qty,
    this.unit,
    required this.checked,
    required this.sortGroup,
    this.boughtQty,
    this.note,
  });
  final int id;
  final String name;
  final double? qty;
  final String? unit;
  final bool checked;
  final int sortGroup;

  /// 勾「已买」那一刻这条的需求量。改了人数重新生成、或者又追加了一份，
  /// 需求量会变大，这里留着就能算出「还差多少」，不至于显示成买够了。
  /// null 表示没记过（老数据、或者量是模糊的「适量」）。
  final double? boughtQty;

  /// 同名不同单位那条的量，写成「另有 3 汤匙」挂在名字下面（1.9.113）。
  ///
  /// 以前合并键是「名称 + 单位」，食用油在两道菜里一道按毫升、一道按汤匙量，
  /// 清单上就是并排两行「食用油 60 毫升」「食用油 3 汤匙」——逛超市时得自己
  /// 判断这是不是同一瓶。现在落库前并成一条：主量取先出现的，另一条记在这里。
  /// 单位不同不能直接相加，所以不做换算，原样留着。
  final String? note;

  factory ShoppingRow.fromRow(Row r) => ShoppingRow(
    id: r['id'] as int,
    name: r['name'] as String,
    qty: (r['qty'] as num?)?.toDouble(),
    unit: r['unit'] as String?,
    checked: ((r['checked'] as int?) ?? 0) == 1,
    sortGroup: (r['sort_group'] as int?) ?? 0,
    boughtQty: (r['bought_qty'] as num?)?.toDouble(),
    note: r['note'] as String?,
  );

  /// 已经买了，但后来需求量涨了：还差多少。
  double? get stillNeed {
    final b = boughtQty;
    final q = qty;
    if (b == null || q == null) return null;
    final left = q - b;
    return left > 0.0001 ? left : null;
  }
}

/// 清单里的一条菜来源：这份清单是用哪几道菜算出来的。
///
/// 料是合并过的（生抽只有一条），光看清单看不出做过什么菜，
/// 所以另存一份菜名快照，清单页顶部照着念。
class PlanDish {
  PlanDish({
    required this.id,
    required this.recipeId,
    required this.name,
    required this.servings,
  });
  final int id;
  final int recipeId;
  final String name;
  final int servings;

  /// 落库用的小结构：调用方不用关心自增 id。
  factory PlanDish.fromRow(Row r) => PlanDish(
    id: r['id'] as int,
    recipeId: r['recipe_id'] as int,
    name: r['name'] as String,
    servings: (r['servings'] as int?) ?? 2,
  );
}

class RecipeDetail {
  RecipeDetail({
    required this.recipe,
    required this.ingredients,
    required this.steps,
    required this.logs,
  });
  final RecipeRow recipe;
  final List<IngredientRow> ingredients;
  final List<StepRow> steps;
  final List<CookLogRow> logs;
}

class DraftIngredient {
  DraftIngredient({required this.name, this.grp = '主料', this.qty, this.unit});
  final String name;
  final String grp;
  final double? qty;
  final String? unit;
}

class DraftStep {
  DraftStep({required this.text, this.timerSeconds, this.imagePath});
  final String text;
  final int? timerSeconds;
  final String? imagePath;
}

class RecipeDraft {
  RecipeDraft({
    this.id,
    required this.name,
    this.description,
    this.cuisine = '家常',
    this.taste = '咸鲜',
    this.difficulty = 1,
    this.minutes = 30,
    this.servings = 2,
    this.imagePath,
    this.tips,
    this.tags = const [],
    this.kind = '',
    required this.ingredients,
    required this.steps,
  });

  final int? id;
  final String name;
  final String? description;
  final String cuisine;
  final String taste;
  final int difficulty;
  final int minutes;
  final int servings;
  final String? imagePath;
  final String? tips;
  final List<String> tags;

  /// 手动选的荤/素/主食；空串 = 交给自动判定。
  final String kind;
  final List<DraftIngredient> ingredients;
  final List<DraftStep> steps;
}

/// 一条可维护的识别规则：某个食材归哪一组、没写单位时补什么。
class IngredientRuleRow {
  IngredientRuleRow({
    required this.id,
    required this.name,
    required this.grp,
    required this.unit,
    required this.builtin,
    required this.enabled,
  });

  final int id;
  final String name;
  final String grp;
  final String unit;
  final bool builtin;
  final bool enabled;

  factory IngredientRuleRow.fromRow(Row r) => IngredientRuleRow(
    id: r['id'] as int,
    name: r['name'] as String,
    grp: (r['grp'] as String?) ?? '',
    unit: (r['unit'] as String?) ?? '',
    builtin: ((r['builtin'] as int?) ?? 0) == 1,
    enabled: ((r['enabled'] as int?) ?? 1) == 1,
  );
}

class StatsSummary {
  StatsSummary({
    required this.totalRecipes,
    required this.totalCooks,
    required this.averageRating,
    required this.cookedLast30Days,
    required this.cookedDays,
    required this.topRecipes,
    required this.recentCooks,
    required this.cuisineCounts,
  });

  final int totalRecipes;
  final int totalCooks;
  final double? averageRating;
  final int cookedLast30Days;

  /// 有做菜记录的天数（同一天做三道菜算一天）。1.8.92 统计页矩阵用。
  final int cookedDays;
  final List<({int id, String name, int count})> topRecipes;
  final List<({int at, int? rating, String name})> recentCooks;

  /// 按菜系分档的菜谱数，多的在前（1.9.43 统计页「菜谱构成」条用）。
  ///
  /// 直接用 `recipes.cuisine` 分组，不建表、不加字段。空字符串（老数据或
  /// 用户没选）归到「家常」，和建表时的默认值保持一致。
  final List<({String cuisine, int count})> cuisineCounts;
}

/// 数据库 schema 版本，记在 `PRAGMA user_version` 里。
///
/// 改表结构就 +1，并在 `_migrateOn` 里按版本补对应的迁移。
/// 1 = 1.7.49 之前实际已经在用的那套结构（这次只是把版本号补上并事务化）。
/// 2 = 1.9.111 给 `search_key` 补了全拼（`fqnnt|fanqieniunantang|番茄牛腩汤`），
///     老库要按这条规则把所有菜名重算一遍，否则搜全拼还是空。
/// 3 = 1.9.113 给 `shopping_items` 加 `note`：同名不同单位（食用油 60 毫升 +
///     3 汤匙）在清单上并成一条，另一条写成副标题，不再并排两行。
/// 4 = 1.9.126 给 `recipes` 加 `cover_kind`：这张封面是不是"截图裁的"。
///     NULL = 还没判过，`photo` = 照片，`shot` = 截图。判定要解一张缩略图，
///     放不进每帧布好的渲染路径里，所以判一次存下来，列表直接读列。
/// 5 = 1.9.151 给 `recipes` 加 `favorite` / `want_to_cook`：收藏与想做分开，
///     列表可按这两个标记筛选，详情页可直接切换；老库补两列默认 0。
const int kSchemaVersion = 5;

class AppDb {
  AppDb._(this._db) {
    _db.execute('PRAGMA foreign_keys = ON');
    _migrate();
  }

  Database _db;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  String? dbFilePath;

  /// 给同目录下按业务拆出去的扩展用（`db_shopping.dart` 等）。
  ///
  /// **页面别直接用**：绕过 [ping]，改完数据界面不刷新。
  Database get raw => _db;

  /// 通知所有 [watch] 流重新查一次。扩展文件用，页面用不到。
  void ping() => _ping();

  /// 按查询函数建一个「数据变了就重查」的流。给扩展文件包一层用。
  Stream<List<T>> watchRows<T>(List<T> Function() query) => _watch(query);

  /// 导出一份一致的库快照到 [path]。
  ///
  /// 现在库用的是默认的 rollback journal，单纯复制文件其实也拿不到坏数据；
  /// 但一旦以后开了 WAL，或者正好有并发写在跑，裸拷就可能拿到半截事务。
  /// 统一用 VACUUM INTO 先把库整理成单文件再写，备份才长期靠得住。
  ///
  /// 1.7.49：先写 `path.tmp`，成功了才顶替目标。VACUUM 中途失败（磁盘满）
  /// 时用户原来那份备份还在，不会被「先删后写」清掉。
  void snapshotTo(String path) {
    final tmp = File('$path.tmp');
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } catch (_) {}
    }
    _db.execute('VACUUM INTO ?', [tmp.path]);
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
    tmp.renameSync(path);
  }

  static Future<AppDb> open({Directory? dataDir}) async {
    final dir = dataDir ?? await resolveDataDir();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'recipe_book.sqlite'));
    final instance = AppDb._(sqlite3.open(file.path));
    instance.dbFilePath = file.path;
    return instance;
  }

  /// 测试/临时库用（内存）
  factory AppDb.memory() => AppDb._(sqlite3.openInMemory());

  /// 只关底层连接，保留 [watch] 的广播流。
  ///
  /// 导入备份要先关连接才能覆盖库文件，但页面上还挂着这些流，
  /// 所以不能走 [close]（那会把流也关掉）。
  void closeConnection() {
    try {
      _db.close();
    } catch (_) {
      // 已经关过就别再抛：导入流程里可能重复调用，
      // 这里抛错会盖掉真正的失败原因。
    }
  }

  /// 用磁盘上的库文件重新建连接，并让所有 [watch] 流重新查一次。
  ///
  /// 导入备份后调用，页面不用重启就换成新数据。
  /// 失败时不会把半开的连接留在 [_db] 上（会把文件锁住，连回滚都做不了）。
  ///
  /// [afterImport] 为 true 时（刚换上备份库）不往库里补内置规则：
  /// 备份是用户的完整快照，导入后再被塞进几十行内置数据、还改写
  /// `ingredient_rule_version`，就打破了「导入=完全还原」的预期。
  /// 只有备份里一条规则都没有（很老的库）才补，否则识别用料会没有规则可用。
  void reopen({bool afterImport = false}) {
    final path = dbFilePath;
    if (path == null) {
      throw StateError('数据库路径未知，无法重开');
    }
    final next = sqlite3.open(path);
    final old = _db;
    try {
      next.execute('PRAGMA foreign_keys = ON');
      // 1.7.49：迁移跑在新连接上，**成功之后**才把 _db 换过去。
      // 以前是先换再迁移，迁移一抛错，_db 就停在「看着正常、一查就抛
      // Database closed」的状态（导入流程虽能回滚，但别处调用没有这层保护）。
      _migrateOn(next);
      if (!afterImport || _ingredientRulesEmpty(next)) {
        _syncBuiltinIngredientRulesOn(next);
      }
      _db = next;
      if (!identical(old, next)) {
        try {
          old.close();
        } catch (_) {
          // 导入流程里外层已经关过了，这里再关一次会抛，忽略即可
        }
      }
      _ping();
    } catch (_) {
      try {
        next.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// 规则表里是不是空的。表还不存在（很老的库）也当成空。
  bool _ingredientRulesEmpty(Database db) {
    try {
      final rows = db.select('SELECT COUNT(*) AS c FROM ingredient_rules');
      return ((rows.first['c'] as int?) ?? 0) == 0;
    } catch (_) {
      return true;
    }
  }

  /// 把内置规则补进数据库。只插不存在的，用户改过的一律不碰。
  void syncBuiltinIngredientRules() => _syncBuiltinIngredientRulesOn(_db);

  void _syncBuiltinIngredientRulesOn(Database db) {
    _inTransactionOn(db, () {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final r in builtinIngredientRules()) {
        db.execute(
          'INSERT OR IGNORE INTO ingredient_rules (name, grp, unit, builtin, enabled, updated_at) '
          'VALUES (?,?,?,1,1,?)',
          [r.name, r.grp, r.unit, now],
        );
      }
      _migrateIngredientRuleValues(db);
    });
  }

  /// 内置规则本身改了口径（比如水从调料改主料）时，把还停在旧值的行跟一下。
  /// 用户手动改成别的分组的，一律不碰。
  void _migrateIngredientRuleValues(Database db) {
    final raw = db.select('SELECT value FROM app_settings WHERE key = ?', [
      'ingredient_rule_version',
    ]);
    final value = raw.isEmpty ? null : raw.first['value'] as String?;
    final version = value == null ? 0 : (int.tryParse(value) ?? 0);
    if (version >= 2) return;
    for (final w in kWaterNames) {
      db.execute(
        "UPDATE ingredient_rules SET grp = '主料' "
        "WHERE name = ? AND builtin = 1 AND grp = '调料'",
        [w],
      );
    }
    db.execute(
      'INSERT INTO app_settings(key, value) VALUES(?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      ['ingredient_rule_version', '2'],
    );
  }

  /// 在事务里跑一段。已经处在事务中就直接跑（SQLite 不支持嵌套 BEGIN）。
  void _inTransactionOn(Database db, void Function() body) {
    if (!db.autocommit) {
      body();
      return;
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      body();
      db.execute('COMMIT');
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      rethrow;
    }
  }

  /// 给外部用的事务（比如设置一次性写十条）。
  void runInTransaction(void Function() body) => _inTransactionOn(_db, body);

  /// 当前库的 schema 版本（`PRAGMA user_version`）。
  int get dbSchemaVersion => _db.userVersion;

  /// 代码期望的 schema 版本。
  static const int schemaVersion = kSchemaVersion;

  List<IngredientRuleRow> ingredientRules({String keyword = ''}) {
    final k = keyword.trim();
    final rows = k.isEmpty
        ? _db.select('SELECT * FROM ingredient_rules')
        : _db.select('SELECT * FROM ingredient_rules WHERE name LIKE ?', [
            '%' + k + '%',
          ]);
    // 1.9.124（批二 U05）：不再信 SQL 的 ORDER BY。SQLite 对中文按 UTF-8 码点
    // 排，「冰/冷/凉/开/水/清/温/热/纯」在码点上连成一段，首屏九行全是「xx 水」。
    // 现在在 Dart 侧排：先按 kIngredientGroups 的业务顺序分组（主料→辅料→调料，
    // 不在表里的组排最后），组内按拼音。只动展示顺序，不动表、不动识别逻辑。
    final list = rows.map(IngredientRuleRow.fromRow).toList();
    list.sort((a, b) {
      final ga = _groupRank(a.grp);
      final gb = _groupRank(b.grp);
      if (ga != gb) return ga.compareTo(gb);
      if (a.grp != b.grp) {
        return pinyinSortKey(a.grp).compareTo(pinyinSortKey(b.grp));
      }
      final byName = pinyinSortKey(a.name).compareTo(pinyinSortKey(b.name));
      return byName != 0 ? byName : a.name.compareTo(b.name);
    });
    return list;
  }

  static int _groupRank(String grp) {
    final i = kIngredientGroups.indexOf(grp);
    return i < 0 ? kIngredientGroups.length : i;
  }

  /// 识别时用：只要启用的，转成解析器认识的规则集。
  IngredientRuleSet ingredientRuleSet() {
    final rows = _db.select(
      'SELECT name, grp, unit FROM ingredient_rules WHERE enabled = 1',
    );
    return IngredientRuleSet(
      rows.map(
        (r) => IngredientRule(
          r['name'] as String,
          (r['grp'] as String?) ?? '',
          (r['unit'] as String?) ?? '',
        ),
      ),
    );
  }

  /// 新增或按名字覆盖一条规则。
  void saveIngredientRule({
    required String name,
    required String grp,
    required String unit,
    bool enabled = true,
  }) {
    final n = name.trim();
    if (n.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO ingredient_rules (name, grp, unit, builtin, enabled, updated_at) '
      'VALUES (?,?,?,0,?,?) '
      'ON CONFLICT(name) DO UPDATE SET grp=excluded.grp, unit=excluded.unit, enabled=excluded.enabled, updated_at=excluded.updated_at',
      [n, grp, unit, enabled ? 1 : 0, now],
    );
  }

  void setIngredientRuleEnabled(int id, bool enabled) {
    _db.execute('UPDATE ingredient_rules SET enabled = ? WHERE id = ?', [
      enabled ? 1 : 0,
      id,
    ]);
  }

  void deleteIngredientRule(int id) {
    _db.execute('DELETE FROM ingredient_rules WHERE id = ?', [id]);
  }

  /// 恢复出厂：清空后重新灌内置，用户自己加的就没了。
  void resetIngredientRules() {
    _db.execute('DELETE FROM ingredient_rules');
    syncBuiltinIngredientRules();
  }

  /// 把已经存下来的步骤按「句末标点才换行」重新整理一遍。
  /// 老版本导入的步骤是屏幕折行原样存的，读起来断得很碎。
  /// 返回改动的步骤数。
  int normalizeStepText() {
    final rows = _db.select('SELECT id, text FROM steps ORDER BY id');
    var changed = 0;
    _db.execute('BEGIN');
    try {
      for (final r in rows) {
        final text = r['text'] as String;
        final fixed = joinBySentence(text.split('\n'));
        if (fixed == text) continue;
        _db.execute('UPDATE steps SET text = ? WHERE id = ?', [fixed, r['id']]);
        changed++;
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return changed;
  }

  /// 拿所有菜谱的用料按当前规则重算分组和单位。
  /// 返回改动的条数。会覆盖手改过的分组，调用前要确认。
  int reapplyIngredientRules() {
    final rules = ingredientRuleSet();
    final rows = _db.select(
      'SELECT id, name, unit FROM ingredients ORDER BY id',
    );
    var changed = 0;
    _db.execute('BEGIN');
    try {
      for (final r in rows) {
        final name = r['name'] as String;
        final rule = rules.lookup(name);
        if (rule == null) continue;
        final unit = r['unit'] as String?;
        final blank = unit == null || unit.trim().isEmpty;
        final newUnit = blank && rule.unit.isNotEmpty ? rule.unit : unit;
        final newGrp = rule.grp.isNotEmpty ? rule.grp : null;
        if (newGrp == null && newUnit == unit) continue;

        final old = _db.select('SELECT grp FROM ingredients WHERE id = ?', [
          r['id'],
        ]);
        final oldGrp = (old.isEmpty ? null : old.first['grp'] as String?);
        if (newGrp != null && newGrp != oldGrp) changed++;
        _db.execute(
          'UPDATE ingredients SET grp = COALESCE(?, grp), unit = ? WHERE id = ?',
          [newGrp, newUnit, r['id']],
        );
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return changed;
  }

  void _migrate() {
    _migrateOn(_db);
    _syncBuiltinIngredientRulesOn(_db);
  }

  /// 建表 / 补列：**整体一个事务**，并用 `PRAGMA user_version` 记版本。
  ///
  /// 1.7.49 起：以前每一步各自提交，迁移中途被杀会停在「表建了、列没加」的
  /// 中间态；版本也只能靠「列在不在」反推，越往后越脆。
  ///
  /// 只负责结构，不补内置规则——「要不要补规则」由调用方决定
  /// （导入备份时备份是完整快照，不该被塞数据），两边混在一起会互相牵制。
  void _migrateOn(Database db) {
    if (db.userVersion >= kSchemaVersion) return;
    final from = db.userVersion;
    _inTransactionOn(db, () {
      db.execute('''
      CREATE TABLE IF NOT EXISTS recipes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        search_key TEXT NOT NULL DEFAULT '',
        description TEXT,
        cuisine TEXT NOT NULL DEFAULT '家常',
        taste TEXT NOT NULL DEFAULT '咸鲜',
        difficulty INTEGER NOT NULL DEFAULT 1,
        minutes INTEGER NOT NULL DEFAULT 30,
        servings INTEGER NOT NULL DEFAULT 2,
        image_path TEXT,
        tips TEXT,
        tags_text TEXT NOT NULL DEFAULT '',
        kind TEXT NOT NULL DEFAULT '',
        cook_count INTEGER NOT NULL DEFAULT 0,
        last_cooked_at INTEGER,
        last_rating INTEGER,
        created_at INTEGER,
        updated_at INTEGER,
        favorite INTEGER NOT NULL DEFAULT 0,
        want_to_cook INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS ingredients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
        grp TEXT NOT NULL DEFAULT '主料',
        name TEXT NOT NULL,
        qty REAL,
        unit TEXT,
        position INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS steps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
        position INTEGER NOT NULL DEFAULT 0,
        text TEXT NOT NULL,
        timer_seconds INTEGER,
        image_path TEXT
      );
      CREATE TABLE IF NOT EXISTS cook_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
        cooked_at INTEGER,
        rating INTEGER,
        note TEXT
      );
      CREATE TABLE IF NOT EXISTS shopping_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        qty REAL,
        unit TEXT,
        checked INTEGER NOT NULL DEFAULT 0,
        sort_group INTEGER NOT NULL DEFAULT 0,
        bought_qty REAL,
        note TEXT
      );
      CREATE TABLE IF NOT EXISTS shopping_plan_dishes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        servings INTEGER NOT NULL DEFAULT 2,
        position INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS ingredient_rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        grp TEXT NOT NULL DEFAULT '',
        unit TEXT NOT NULL DEFAULT '',
        builtin INTEGER NOT NULL DEFAULT 0,
        enabled INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER
      );
      CREATE UNIQUE INDEX IF NOT EXISTS idx_ing_rule_name ON ingredient_rules(name);
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS idx_ing_recipe ON ingredients(recipe_id);
    ''');
      _ensureColumn(db, 'steps', 'image_path', 'TEXT');
      _ensureColumn(db, 'recipes', 'tips', 'TEXT');
      // 手动指定荤/素/主食。老库补一列空的，等于沿用自动判定。
      _ensureColumn(db, 'recipes', 'kind', "TEXT NOT NULL DEFAULT ''");
      // 勾「已买」时记下当时的量，改了人数重新生成也能算出还差多少。
      _ensureColumn(db, 'shopping_items', 'bought_qty', 'REAL');
      // v3：同名不同单位的另一条量写在这列（「另有 3 汤匙」），清单上不并排两行。
      _ensureColumn(db, 'shopping_items', 'note', 'TEXT');
      // v4：封面是不是"截图裁的"。NULL = 没判过（老库全是 NULL，靠后台扫一遍补）。
      _ensureColumn(db, 'recipes', 'cover_kind', 'TEXT');
      // v5：收藏 / 想做两个独立标记，老库补默认 0。
      _ensureColumn(db, 'recipes', 'favorite', 'INTEGER NOT NULL DEFAULT 0');
      _ensureColumn(
        db,
        'recipes',
        'want_to_cook',
        'INTEGER NOT NULL DEFAULT 0',
      );
      db.execute('''
      CREATE INDEX IF NOT EXISTS idx_step_recipe ON steps(recipe_id);
      CREATE INDEX IF NOT EXISTS idx_log_recipe ON cook_logs(recipe_id);
    ''');
      // v2：search_key 多了全拼那一段，老数据的键还是 `fqnnt|番茄牛腩汤`，
      // 拿 `fanqie` 去 LIKE 一条都匹配不上。拼音只能在 Dart 侧算，
      // 所以逐条读名字重写。几十条到几千条都是毫秒级，放在这一次事务里没有代价。
      if (from < 2) {
        final rows = db.select('SELECT id, name FROM recipes');
        for (final r in rows) {
          db.execute('UPDATE recipes SET search_key = ? WHERE id = ?', [
            searchKey(r['name'] as String),
            r['id'],
          ]);
        }
      }
      db.execute('PRAGMA user_version = ' + kSchemaVersion.toString());
    });
  }

  /// 老库升级：表已经存在时 CREATE TABLE IF NOT EXISTS 不会补新列。
  void _ensureColumn(Database db, String table, String column, String type) {
    final info = db.select('PRAGMA table_info(' + table + ')');
    final exists = info.any((r) => (r['name'] as String?) == column);
    if (!exists) {
      db.execute('ALTER TABLE ' + table + ' ADD COLUMN ' + column + ' ' + type);
    }
  }

  String? getSetting(String key) {
    final rows = _db.select('SELECT value FROM app_settings WHERE key = ?', [
      key,
    ]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void setSetting(String key, String value) {
    _db.execute(
      'INSERT INTO app_settings(key, value) VALUES(?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  void _ping() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// 和 [_watch] 一样，只是查询结果是单个对象（统计汇总这种）。
  ///
  /// 用 controller + 手动订阅，不用 `async*`：导入备份时连接会先关再开，
  /// 这期间查询会抛错。`async*` 里一旦抛错整条流就带着错误结束，订阅死了，
  /// 页面永远等不到新数据（列表页会一直转圈）；而且它挂在 `await for` 上时
  /// `cancel()` 也收不了尾。这里改成查不到就先跳过，等下一次 _ping 再试。
  Stream<T> _watchValue<T>(T Function() query) {
    late final StreamController<T> ctrl;
    StreamSubscription<void>? feed;

    void emit() {
      if (ctrl.isClosed || !ctrl.hasListener) return;
      try {
        ctrl.add(query());
      } catch (_) {
        // 库正处在关闭→重开之间：这一次先不报，reopen 成功后一定会 _ping
      }
    }

    ctrl = StreamController<T>(
      onListen: () {
        emit();
        feed = _changes.stream.listen((_) => emit());
      },
      onCancel: () {
        feed?.cancel();
        feed = null;
      },
    );
    return ctrl.stream;
  }

  Stream<List<T>> _watch<T>(List<T> Function() query) => _watchValue(query);

  Stream<List<RecipeRow>> watchRecipes() => _watch(queryRecipes);

  Stream<StatsSummary> watchStats() => _watchValue(queryStats);

  List<RecipeRow> queryRecipes({
    String search = '',
    String? cuisine,
    String? tag,
    int? maxMinutes,
    String sort = 'recent',
  }) {
    final where = <String>[];
    final args = <Object?>[];
    if (search.trim().isNotEmpty) {
      final q = '%' + search.trim().toLowerCase() + '%';
      // 除了菜名、拼音、标签，也匹配用料：搜「排骨」能找出用到排骨的菜。
      where.add(
        '(search_key LIKE ? OR lower(name) LIKE ? OR tags_text LIKE ? OR '
        'id IN (SELECT recipe_id FROM ingredients WHERE lower(name) LIKE ?))',
      );
      args.addAll([q, q, q, q]);
    }
    if (cuisine != null && cuisine.isNotEmpty) {
      where.add('cuisine = ?');
      args.add(cuisine);
    }
    if (tag != null && tag.isNotEmpty) {
      where.add("(',' || tags_text || ',') LIKE ?");
      args.add('%,' + tag + ',%');
    }
    if (maxMinutes != null) {
      where.add('minutes <= ?');
      args.add(maxMinutes);
    }
    final orderBy = switch (sort) {
      // 1.9.99：每条都补 `id ASC` 兜底。Dart 的 sort 不稳定，SQLite 的 ORDER BY
      // 也不保证并列项次序——同名/同用时/同评分的一批菜，每次查询顺序都可能
      // 不一样，列表会在刷新后自己"抖动"。
      'cook' => 'cook_count DESC, name ASC, id ASC',
      'fast' => 'minutes ASC, name ASC, id ASC',
      'rating' => 'last_rating DESC NULLS LAST, name ASC, id ASC',
      _ => 'updated_at DESC, name ASC, id ASC',
    };
    final sql = StringBuffer('SELECT * FROM recipes');
    if (where.isNotEmpty) sql.write(' WHERE ' + where.join(' AND '));
    sql.write(' ORDER BY ' + orderBy);
    return _db.select(sql.toString(), args).map(RecipeRow.fromRow).toList();
  }

  /// 「文件名还在、图没了」的菜（1.9.47）。
  ///
  /// 判定直接用 [hasCoverImage]，和界面上那六处同一个口径——否则又会出现
  /// 「界面当它没图、诊断页说它没问题」这种自相矛盾。
  ///
  /// 只在设置页的「封面缺失」入口里跑：列表页不查这个，一次刷新就要把整张
  /// recipes 表读出来再逐条 stat 文件，代价不该摊到每次滚动上。
  List<RecipeRow> queryMissingCoverRecipes() => queryRecipes()
      .where((r) => r.imagePath != null && r.imagePath!.isNotEmpty)
      .where((r) => !hasCoverImage(r.imagePath))
      .toList();

  /// 统计页用的汇总数据。
  StatsSummary queryStats() {
    final total =
        _db.select('SELECT COUNT(*) AS c FROM recipes').first['c'] as int;
    final cooked =
        _db
                .select('SELECT COALESCE(SUM(cook_count), 0) AS c FROM recipes')
                .first['c']
            as int;
    // 跳过评分的老数据存的是 0，不能当成「打了 0 分」算进平均分。
    final avg = _db
        .select(
          'SELECT AVG(last_rating) AS r FROM recipes '
          'WHERE last_rating IS NOT NULL AND last_rating > 0',
        )
        .first['r'];
    final doneLast30 =
        _db.select('SELECT COUNT(*) AS c FROM cook_logs WHERE cooked_at >= ?', [
              DateTime.now()
                  .subtract(const Duration(days: 30))
                  .millisecondsSinceEpoch,
            ]).first['c']
            as int;
    // 按本地时区的自然日去重：同一天做三道菜只算一天。
    // 时间戳存的是 UTC 毫秒，'localtime' 修饰符把它转回手机所在时区再取日期。
    final days =
        _db
                .select(
                  "SELECT COUNT(DISTINCT date(cooked_at / 1000, 'unixepoch', 'localtime')) "
                  'AS c FROM cook_logs',
                )
                .first['c']
            as int;
    final top = _db
        .select(
          'SELECT id, name, cook_count FROM recipes WHERE cook_count > 0 '
          'ORDER BY cook_count DESC, name ASC LIMIT 5',
        )
        .map(
          (r) => (
            id: r['id'] as int,
            name: r['name'] as String,
            count: r['cook_count'] as int,
          ),
        )
        .toList();
    final recent = _db
        .select(
          'SELECT l.cooked_at, l.rating, r.name FROM cook_logs l '
          'JOIN recipes r ON r.id = l.recipe_id ORDER BY l.cooked_at DESC LIMIT 10',
        )
        .map(
          (r) => (
            at: r['cooked_at'] as int,
            rating: (r['rating'] as num?)?.toInt(),
            name: r['name'] as String,
          ),
        )
        .toList();
    return StatsSummary(
      totalRecipes: total,
      totalCooks: cooked,
      averageRating: (avg as num?)?.toDouble(),
      cookedLast30Days: doneLast30,
      cookedDays: days,
      topRecipes: top,
      recentCooks: recent,
      cuisineCounts: _cuisineCounts(),
    );
  }

  /// 菜系分布：按 `cuisine` 分组计数，多的在前、同数量按名字排。
  ///
  /// 在 Dart 侧归一（不写进 SQL）：`COALESCE(NULLIF(cuisine,''),'家常')`
  /// 在 sqlite 里能用，但分组键一改就得跟着改 SQL，这里只在读出来时统一，
  /// 以后菜系档位怎么变都不影响这条查询。
  List<({String cuisine, int count})> _cuisineCounts() {
    final bucket = <String, int>{};
    final rows = _db.select(
      'SELECT cuisine, COUNT(*) AS c FROM recipes GROUP BY cuisine',
    );
    for (final r in rows) {
      final raw = (r['cuisine'] as String?)?.trim() ?? '';
      final key = raw.isEmpty ? '家常' : raw;
      bucket[key] = (bucket[key] ?? 0) + (r['c'] as int);
    }
    final list = bucket.entries
        .map((e) => (cuisine: e.key, count: e.value))
        .toList();
    list.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.cuisine.compareTo(b.cuisine);
    });
    return list;
  }

  RecipeRow? recipeById(int id) {
    final rows = _db.select('SELECT * FROM recipes WHERE id = ?', [id]);
    return rows.isEmpty ? null : RecipeRow.fromRow(rows.first);
  }

  RecipeDetail? detail(int id) {
    final r = recipeById(id);
    if (r == null) return null;
    return RecipeDetail(
      recipe: r,
      ingredients: _db
          .select(
            'SELECT * FROM ingredients WHERE recipe_id = ? ORDER BY position',
            [id],
          )
          .map(IngredientRow.fromRow)
          .toList(),
      steps: _db
          .select('SELECT * FROM steps WHERE recipe_id = ? ORDER BY position', [
            id,
          ])
          .map(StepRow.fromRow)
          .toList(),
      logs: _db
          .select(
            'SELECT * FROM cook_logs WHERE recipe_id = ? ORDER BY cooked_at DESC',
            [id],
          )
          .map(CookLogRow.fromRow)
          .toList(),
    );
  }

  int saveRecipe(RecipeDraft d, String searchKeyOfName) {
    final now = DateTime.now().millisecondsSinceEpoch;
    int id;
    _db.execute('BEGIN');
    try {
      if (d.id == null) {
        _db.execute(
          'INSERT INTO recipes (name, search_key, description, cuisine, taste, difficulty, minutes, servings, image_path, tips, tags_text, kind, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
          [
            d.name,
            searchKeyOfName,
            d.description,
            d.cuisine,
            d.taste,
            d.difficulty,
            d.minutes,
            d.servings,
            d.imagePath,
            d.tips,
            d.tags.join(','),
            d.kind,
            now,
            now,
          ],
        );
        id = _db.lastInsertRowId;
      } else {
        id = d.id!;
        _db.execute(
          'UPDATE recipes SET name=?, search_key=?, description=?, cuisine=?, taste=?, difficulty=?, minutes=?, servings=?, image_path=?, tips=?, tags_text=?, kind=?, cover_kind=CASE WHEN ? IS image_path THEN cover_kind ELSE NULL END, updated_at=? WHERE id=?',
          [
            d.name,
            searchKeyOfName,
            d.description,
            d.cuisine,
            d.taste,
            d.difficulty,
            d.minutes,
            d.servings,
            d.imagePath,
            d.tips,
            d.tags.join(','),
            d.kind,
            // 换过图就把上一次的判定作废（1.9.126）。同一张图原样保存时保留结论，
            // 否则每编辑一次菜谱，首页那张色卡都会先退回照片、两秒后再变回来。
            d.imagePath,
            now,
            id,
          ],
        );
        _db.execute('DELETE FROM ingredients WHERE recipe_id = ?', [id]);
        _db.execute('DELETE FROM steps WHERE recipe_id = ?', [id]);
      }
      for (var i = 0; i < d.ingredients.length; i++) {
        final ing = d.ingredients[i];
        _db.execute(
          'INSERT INTO ingredients (recipe_id, grp, name, qty, unit, position) VALUES (?,?,?,?,?,?)',
          [id, ing.grp, ing.name, ing.qty, ing.unit, i],
        );
      }
      for (var i = 0; i < d.steps.length; i++) {
        final s = d.steps[i];
        _db.execute(
          'INSERT INTO steps (recipe_id, position, text, timer_seconds, image_path) VALUES (?,?,?,?,?)',
          [id, i, s.text, s.timerSeconds, s.imagePath],
        );
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _ping();
    return id;
  }

  /// 只改封面（1.9.48）。
  ///
  /// 「封面缺失」页里补完图后调用。不走 [saveRecipe]：那要先把整条菜谱
  /// （用料、步骤、标签）读出来重组成 draft 再整篇写回，为了换一个字段
  /// 重写一遍记录，出错面太大。
  void setRecipeCover(int id, String? imagePath) {
    _db.execute(
      // 换了封面，上一次"是不是截图"的结论就作废（1.9.126）。后台扫描会补判；
      // 这中间列表照旧铺图，不会先给人看一块色。
      'UPDATE recipes SET image_path = ?, cover_kind = NULL, updated_at = ? WHERE id = ?',
      [imagePath, DateTime.now().millisecondsSinceEpoch, id],
    );
    _ping();
  }

  /// 收藏（1.9.151）：只改标记，不更新 updated_at，避免列表顺序莫名跳动。
  void setFavorite(int id, bool value) {
    _db.execute('UPDATE recipes SET favorite = ? WHERE id = ?', [
      value ? 1 : 0,
      id,
    ]);
    _ping();
  }

  /// 想做（1.9.151）：和收藏互相独立，可同时存在。
  void setWantToCook(int id, bool value) {
    _db.execute('UPDATE recipes SET want_to_cook = ? WHERE id = ?', [
      value ? 1 : 0,
      id,
    ]);
    _ping();
  }

  /// 记下"这张封面是不是截图裁的"（1.9.126）。
  ///
  /// 只由后台扫描和封面体检页调用——它们手里已经解出像素、算过判据，
  /// 这里只负责把结论落库。[ping] 传 false 时攒着，一批写完再刷一次界面，
  /// 免得两百道菜各推一次流。
  void setCoverKind(int id, bool shot, {bool ping = true}) {
    _db.execute('UPDATE recipes SET cover_kind = ? WHERE id = ?', [
      shot ? 'shot' : 'photo',
      id,
    ]);
    if (ping) _ping();
  }

  /// 还没判过封面的菜（老库升级后全是这些）。
  ///
  /// 只挑 `image_path` 非空的：没有封面就没什么可判，
  /// 那类菜走的是 `DishPlaceholderCard` 的色卡，和这一列无关。
  List<RecipeRow> queryCoverKindPending() => _db
      .select(
        "SELECT * FROM recipes WHERE image_path IS NOT NULL AND image_path != '' "
        "AND cover_kind IS NULL",
      )
      .map(RecipeRow.fromRow)
      .toList();

  /// 删掉菜谱，返回它引用过的图片文件名（调用方负责删文件）。
  ///
  /// 以前只删记录不管图片，删一道菜就在 images/ 里留下几兆的死文件，
  /// 攒了快两百个。现在把清单交出去，由调用方删。
  List<String> deleteRecipe(int id) {
    final imgs = <String>[];
    for (final r in _db.select(
      'SELECT image_path AS p FROM recipes WHERE id = ? AND image_path IS NOT NULL',
      [id],
    )) {
      final v = r['p'] as String?;
      if (v != null && v.isNotEmpty) imgs.add(v);
    }
    for (final r in _db.select(
      'SELECT image_path AS p FROM steps WHERE recipe_id = ? AND image_path IS NOT NULL',
      [id],
    )) {
      final v = r['p'] as String?;
      if (v != null && v.isNotEmpty) imgs.add(v);
    }
    _db.execute('DELETE FROM recipes WHERE id = ?', [id]);
    _ping();
    return imgs;
  }

  /// 图片改名后同步引用。迁移时把 .png 换成 .jpg 要用。
  void renameImageReferences(String from, String to) {
    _db.execute('UPDATE recipes SET image_path = ? WHERE image_path = ?', [
      to,
      from,
    ]);
    _db.execute('UPDATE steps SET image_path = ? WHERE image_path = ?', [
      to,
      from,
    ]);
  }

  /// 所有被引用的图片文件名（菜谱封面 + 步骤图）。
  Set<String> referencedImages() {
    final out = <String>{};
    for (final r in _db.select(
      'SELECT image_path AS p FROM recipes WHERE image_path IS NOT NULL '
      'UNION SELECT image_path FROM steps WHERE image_path IS NOT NULL',
    )) {
      final v = r['p'] as String?;
      if (v != null && v.isNotEmpty) out.add(v);
    }
    return out;
  }

  void setImagePath(int id, String? path) {
    _db.execute('UPDATE recipes SET image_path = ? WHERE id = ?', [path, id]);
    _ping();
  }

  void markCooked(int id, int? rating, String? note) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO cook_logs (recipe_id, cooked_at, rating, note) VALUES (?,?,?,?)',
      [id, now, rating, note],
    );
    final r = recipeById(id);
    // rating 为 null 表示「跳过评分」：次数照常累加，但保留上一次的评分，
    // 不能把它清掉，否则做完菜反而把分数弄丢了。
    _db.execute(
      'UPDATE recipes SET cook_count = ?, last_cooked_at = ?, '
      'last_rating = COALESCE(?, last_rating) WHERE id = ?',
      [(r?.cookCount ?? 0) + 1, now, rating, id],
    );
    _ping();
  }

  /// 菜谱 id → 它的用料名拼成的一段小写文本，列表页搜「生抽」时用。
  ///
  /// 一次性把整张 ingredients 拉出来（几百道菜也就几千行），比按菜名逐个
  /// 查库快得多；列表只要在流每次吐出新的菜谱集合时重建一次。
  Map<int, String> ingredientSearchIndex() {
    final out = <int, String>{};
    for (final r in _db.select('SELECT recipe_id, name FROM ingredients')) {
      final id = r['recipe_id'] as int;
      final name = ((r['name'] as String?) ?? '').toLowerCase();
      if (name.isEmpty) continue;
      out[id] = out.containsKey(id) ? out[id]! + ' ' + name : name;
    }
    return out;
  }

  List<String> allTags() {
    final out = <String>[];
    for (final row in _db.select('SELECT tags_text FROM recipes')) {
      final t = (row['tags_text'] as String?) ?? '';
      for (final part in t.split(',')) {
        final v = part.trim();
        if (v.isNotEmpty && !out.contains(v)) out.add(v);
      }
    }
    out.sort();
    return out;
  }

  List<RecipeRow> allRecipes() => _db
      .select('SELECT * FROM recipes ORDER BY name')
      .map(RecipeRow.fromRow)
      .toList();

  List<IngredientRow> ingredientsOf(int recipeId) => _db
      .select(
        'SELECT * FROM ingredients WHERE recipe_id = ? ORDER BY position',
        [recipeId],
      )
      .map(IngredientRow.fromRow)
      .toList();

  /// 删掉「名字是空」的用料行（1.9.127 A8 甲）。
  ///
  /// OCR 导入留下过这样的残行：名称空、数量空、单位「克」——一行格式齐全，
  /// 但没有一个字。详情页把它算进「食材 N 种」，点开是一行空白；采购清单
  /// 也会多出一条没名字的待买项（回锅肉那道菜就是这样）。
  ///
  /// 判据只有一条：`name.trim()` 为空就删。分组签和单位救不了它——没有名字
  /// 的用料不携带任何信息，也没法让人补全（编辑页里那一行同样是空的）。
  ///
  /// 「名字有、数量或单位空」的一律不动：那正是「盐适量」这种正常写法。
  ///
  /// 返回删掉的行数和受影响的菜名（去重，按出现顺序），启动日志里记一笔。
  ({int rows, List<String> recipes}) purgeNamelessIngredients() {
    // 判空放在 Dart 里做，不用 SQL 的 `trim()`：SQLite 的 trim 只认 ASCII
    // 空格，全角空格（U+3000，OCR 和中文输入法都爱带）在它看来是有效字符。
    // 全表扫一次，只在启动期跑，几千行的量级不值得为它写一个自定义函数。
    final all = _db.select(
      'SELECT i.id AS id, i.name AS name, r.name AS rname FROM ingredients i '
      'JOIN recipes r ON r.id = i.recipe_id ORDER BY i.recipe_id, i.position',
    );
    bool nameless(Row r) => ((r['name'] as String?) ?? '').trim().isEmpty;
    final bad = all.where(nameless).toList();
    if (bad.isEmpty) return (rows: 0, recipes: <String>[]);
    final names = <String>[];
    _inTransactionOn(_db, () {
      for (final b in bad) {
        _db.execute('DELETE FROM ingredients WHERE id = ?', [b['id'] as int]);
        final n = (b['rname'] as String?) ?? '';
        if (n.isNotEmpty && !names.contains(n)) names.add(n);
      }
    });
    _ping();
    return (rows: bad.length, recipes: names);
  }

  void wipeAll() {
    _db.execute('DELETE FROM shopping_items');
    _db.execute('DELETE FROM shopping_plan_dishes');
    _db.execute('DELETE FROM cook_logs');
    _db.execute('DELETE FROM steps');
    _db.execute('DELETE FROM ingredients');
    _db.execute('DELETE FROM recipes');
    _ping();
  }

  void close() {
    _changes.close();
    _db.close();
  }
}
