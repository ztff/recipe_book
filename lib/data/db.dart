import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../core/ingredient_rules.dart';
import '../core/paths.dart';
import '../core/screenshot_parser.dart';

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

  List<String> get tags =>
      tagsText.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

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
      );
}

DateTime? _dt(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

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
  CookLogRow({required this.id, required this.recipeId, required this.cookedAt, this.rating, this.note});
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

  factory ShoppingRow.fromRow(Row r) => ShoppingRow(
        id: r['id'] as int,
        name: r['name'] as String,
        qty: (r['qty'] as num?)?.toDouble(),
        unit: r['unit'] as String?,
        checked: ((r['checked'] as int?) ?? 0) == 1,
        sortGroup: (r['sort_group'] as int?) ?? 0,
        boughtQty: (r['bought_qty'] as num?)?.toDouble(),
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
  RecipeDetail({required this.recipe, required this.ingredients, required this.steps, required this.logs});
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
    required this.topRecipes,
    required this.recentCooks,
  });

  final int totalRecipes;
  final int totalCooks;
  final double? averageRating;
  final int cookedLast30Days;
  final List<({int id, String name, int count})> topRecipes;
  final List<({int at, int? rating, String name})> recentCooks;
}

/// 数据库 schema 版本，记在 `PRAGMA user_version` 里。
///
/// 改表结构就 +1，并在 `_migrateOn` 里按版本补对应的迁移。
/// 1 = 1.7.49 之前实际已经在用的那套结构（这次只是把版本号补上并事务化）。
const int kSchemaVersion = 1;

class AppDb {
  AppDb._(this._db) {
    _db.execute('PRAGMA foreign_keys = ON');
    _migrate();
  }

  Database _db;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  String? dbFilePath;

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
        ? _db.select('SELECT * FROM ingredient_rules ORDER BY grp, name')
        : _db.select(
            "SELECT * FROM ingredient_rules WHERE name LIKE ? ORDER BY grp, name",
            ['%' + k + '%'],
          );
    return rows.map(IngredientRuleRow.fromRow).toList();
  }

  /// 识别时用：只要启用的，转成解析器认识的规则集。
  IngredientRuleSet ingredientRuleSet() {
    final rows = _db.select(
      'SELECT name, grp, unit FROM ingredient_rules WHERE enabled = 1',
    );
    return IngredientRuleSet(rows.map(
      (r) => IngredientRule(
        r['name'] as String,
        (r['grp'] as String?) ?? '',
        (r['unit'] as String?) ?? '',
      ),
    ));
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
    _db.execute(
      'UPDATE ingredient_rules SET enabled = ? WHERE id = ?',
      [enabled ? 1 : 0, id],
    );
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

        final old = _db.select(
          'SELECT grp FROM ingredients WHERE id = ?',
          [r['id']],
        );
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
        updated_at INTEGER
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
        bought_qty REAL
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
      db.execute('''
      CREATE INDEX IF NOT EXISTS idx_step_recipe ON steps(recipe_id);
      CREATE INDEX IF NOT EXISTS idx_log_recipe ON cook_logs(recipe_id);
    ''');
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
    final rows = _db.select('SELECT value FROM app_settings WHERE key = ?', [key]);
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
      where.add('(search_key LIKE ? OR lower(name) LIKE ? OR tags_text LIKE ? OR '
          'id IN (SELECT recipe_id FROM ingredients WHERE lower(name) LIKE ?))');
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
      'cook' => 'cook_count DESC, name ASC',
      'fast' => 'minutes ASC, name ASC',
      'rating' => 'last_rating DESC NULLS LAST, name ASC',
      _ => 'updated_at DESC, name ASC',
    };
    final sql = StringBuffer('SELECT * FROM recipes');
    if (where.isNotEmpty) sql.write(' WHERE ' + where.join(' AND '));
    sql.write(' ORDER BY ' + orderBy);
    return _db.select(sql.toString(), args).map(RecipeRow.fromRow).toList();
  }

  /// 统计页用的汇总数据。
  StatsSummary queryStats() {
    final total = _db.select('SELECT COUNT(*) AS c FROM recipes').first['c'] as int;
    final cooked = _db
        .select('SELECT COALESCE(SUM(cook_count), 0) AS c FROM recipes')
        .first['c'] as int;
    // 跳过评分的老数据存的是 0，不能当成「打了 0 分」算进平均分。
    final avg = _db
        .select('SELECT AVG(last_rating) AS r FROM recipes '
            'WHERE last_rating IS NOT NULL AND last_rating > 0')
        .first['r'];
    final doneLast30 = _db.select(
      'SELECT COUNT(*) AS c FROM cook_logs WHERE cooked_at >= ?',
      [DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch],
    ).first['c'] as int;
    final top = _db
        .select(
          'SELECT id, name, cook_count FROM recipes WHERE cook_count > 0 '
          'ORDER BY cook_count DESC, name ASC LIMIT 5',
        )
        .map((r) => (
              id: r['id'] as int,
              name: r['name'] as String,
              count: r['cook_count'] as int,
            ))
        .toList();
    final recent = _db
        .select(
          'SELECT l.cooked_at, l.rating, r.name FROM cook_logs l '
          'JOIN recipes r ON r.id = l.recipe_id ORDER BY l.cooked_at DESC LIMIT 10',
        )
        .map((r) => (
              at: r['cooked_at'] as int,
              rating: (r['rating'] as num?)?.toInt(),
              name: r['name'] as String,
            ))
        .toList();
    return StatsSummary(
      totalRecipes: total,
      totalCooks: cooked,
      averageRating: (avg as num?)?.toDouble(),
      cookedLast30Days: doneLast30,
      topRecipes: top,
      recentCooks: recent,
    );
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
          .select('SELECT * FROM ingredients WHERE recipe_id = ? ORDER BY position', [id])
          .map(IngredientRow.fromRow)
          .toList(),
      steps: _db
          .select('SELECT * FROM steps WHERE recipe_id = ? ORDER BY position', [id])
          .map(StepRow.fromRow)
          .toList(),
      logs: _db
          .select('SELECT * FROM cook_logs WHERE recipe_id = ? ORDER BY cooked_at DESC', [id])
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
            d.name, searchKeyOfName, d.description, d.cuisine, d.taste, d.difficulty,
            d.minutes, d.servings, d.imagePath, d.tips, d.tags.join(','), d.kind, now, now,
          ],
        );
        id = _db.lastInsertRowId;
      } else {
        id = d.id!;
        _db.execute(
          'UPDATE recipes SET name=?, search_key=?, description=?, cuisine=?, taste=?, difficulty=?, minutes=?, servings=?, image_path=?, tips=?, tags_text=?, kind=?, updated_at=? WHERE id=?',
          [
            d.name, searchKeyOfName, d.description, d.cuisine, d.taste, d.difficulty,
            d.minutes, d.servings, d.imagePath, d.tips, d.tags.join(','), d.kind, now, id,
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
    _db.execute('UPDATE recipes SET image_path = ? WHERE image_path = ?', [to, from]);
    _db.execute('UPDATE steps SET image_path = ? WHERE image_path = ?', [to, from]);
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

  List<RecipeRow> allRecipes() =>
      _db.select('SELECT * FROM recipes ORDER BY name').map(RecipeRow.fromRow).toList();

  List<IngredientRow> ingredientsOf(int recipeId) => _db
      .select('SELECT * FROM ingredients WHERE recipe_id = ? ORDER BY position', [recipeId])
      .map(IngredientRow.fromRow)
      .toList();

  Stream<List<ShoppingRow>> watchShopping() => _watch(shoppingItems);
  List<ShoppingRow> shoppingItems() => _db
      .select('SELECT * FROM shopping_items ORDER BY sort_group, name')
      .map(ShoppingRow.fromRow)
      .toList();

  /// 这份清单是哪几道菜算出来的（清单页顶部照着念的那条）。
  Stream<List<PlanDish>> watchShoppingPlan() => _watch(shoppingPlan);
  List<PlanDish> shoppingPlan() => _db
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
    final boughtBefore = <String, ({bool checked, double? bought})>{};
    for (final r in shoppingItems()) {
      // 老数据只有勾没记量，就按「勾那一刻要的多少」当成已买量。
      boughtBefore[r.name + '|' + (r.unit ?? '')] = (
        checked: r.checked,
        bought: r.boughtQty ?? (r.checked ? r.qty : null),
      );
    }
    var kept = 0;
    _db.execute('BEGIN');
    try {
      _db.execute('DELETE FROM shopping_items');
      for (final i in items) {
        final before = boughtBefore[i.name + '|' + (i.unit ?? '')];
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
        _db.execute(
          'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, bought_qty) '
          'VALUES (?,?,?,?,?,?)',
          [i.name, i.qty, i.unit, checked ? 1 : 0, i.group, bought],
        );
      }
      _db.execute('DELETE FROM shopping_plan_dishes');
      for (var i = 0; i < dishes.length; i++) {
        _db.execute(
          'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) VALUES (?,?,?,?)',
          [dishes[i].recipeId, dishes[i].name, dishes[i].servings, i],
        );
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _ping();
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
    _db.execute('BEGIN');
    try {
      _db.execute('DELETE FROM shopping_items');
      for (final i in items) {
        _db.execute(
          'INSERT INTO shopping_items (name, qty, unit, checked, sort_group, bought_qty) '
          'VALUES (?,?,?,?,?,?)',
          [i.name, i.qty, i.unit, i.checked ? 1 : 0, i.sortGroup, i.boughtQty],
        );
      }
      _db.execute('DELETE FROM shopping_plan_dishes');
      for (var i = 0; i < dishes.length; i++) {
        _db.execute(
          'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) VALUES (?,?,?,?)',
          [dishes[i].recipeId, dishes[i].name, dishes[i].servings, i],
        );
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _ping();
  }

  /// 把一批项并进现有清单（「追加」用的）。
  ///
  /// 同名同单位的并成一条、数量相加，并把勾去掉——又添了量说明还得再买；
  /// 数量有一方为空时保留原来的量，不然会把「盐 适量」这种算成 0。
  /// 返回（新增几条、合并了几条）。
  ///
  /// [dishes] 里同一道菜再次追加时人份相加，菜名条不会出现两遍红烧排骨。
  ({int added, int merged}) appendShopping(
    List<({String name, double? qty, String? unit, int group})> items, {
    List<({int recipeId, String name, int servings})> dishes = const [],
  }) {
    final existing = <String, ShoppingRow>{
      for (final s in shoppingItems()) s.name + '|' + (s.unit ?? ''): s,
    };
    final planned = <int, int>{
      for (final d in shoppingPlan()) d.recipeId: d.servings,
    };
    var added = 0;
    var merged = 0;
    _db.execute('BEGIN');
    try {
      for (final i in items) {
        final key = i.name + '|' + (i.unit ?? '');
        final old = existing[key];
        if (old == null) {
          _db.execute(
            'INSERT INTO shopping_items (name, qty, unit, checked, sort_group) '
            'VALUES (?,?,?,0,?)',
            [i.name, i.qty, i.unit, i.group],
          );
          added++;
        } else {
          final qty = i.qty == null ? old.qty : (old.qty ?? 0) + i.qty!;
          // 已买量留着：又添了一份，之前买的那份仍然算数，
          // 界面据此显示「已买 500 克 · 还差 500 克」。
          final bought = old.boughtQty ?? (old.checked ? old.qty : null);
          _db.execute(
            'UPDATE shopping_items SET qty = ?, checked = 0, bought_qty = ? WHERE id = ?',
            [qty, bought, old.id],
          );
          merged++;
        }
      }
      var nextPos = planned.length;
      for (final d in dishes) {
        final same = _db.select(
          'SELECT id, servings FROM shopping_plan_dishes WHERE recipe_id = ?',
          [d.recipeId],
        );
        if (same.isEmpty) {
          _db.execute(
            'INSERT INTO shopping_plan_dishes (recipe_id, name, servings, position) '
            'VALUES (?,?,?,?)',
            [d.recipeId, d.name, d.servings, nextPos],
          );
          nextPos++;
        } else {
          final row = same.first;
          _db.execute(
            'UPDATE shopping_plan_dishes SET servings = ? WHERE id = ?',
            [((row['servings'] as int?) ?? 2) + d.servings, row['id'] as int],
          );
        }
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _ping();
    return (added: added, merged: merged);
  }

  /// 整组勾上 / 取消。点分组标题时用。
  ///
  /// 别在界面里 for 循环逐条 toggleShopping：一组十几项就是十几次写库、
  /// 十几次 `_ping()`，清单那条流会跟着重建十几次，点了会卡一下。
  void setShoppingChecked(List<int> ids, bool checked) {
    if (ids.isEmpty) return;
    final marks = List.filled(ids.length, '?').join(',');
    if (checked) {
      _db.execute(
        'UPDATE shopping_items SET checked = 1, '
        'bought_qty = COALESCE(bought_qty, qty) WHERE id IN ($marks)',
        ids,
      );
    } else {
      _db.execute(
        'UPDATE shopping_items SET checked = 0, bought_qty = NULL WHERE id IN ($marks)',
        ids,
      );
    }
    _ping();
  }

  /// 手动加一条（清单里塞个「垃圾袋」这种）。
  int addShoppingItem({
    required String name,
    double? qty,
    String? unit,
    int group = 0,
  }) {
    _db.execute(
      'INSERT INTO shopping_items (name, qty, unit, checked, sort_group) VALUES (?,?,?,0,?)',
      [name, qty, unit, group],
    );
    final id = _db.lastInsertRowId;
    _ping();
    return id;
  }

  /// 改清单里的某一项。没传的字段保持原样。
  void updateShoppingItem(
    int id, {
    String? name,
    double? qty,
    bool clearQty = false,
    String? unit,
    int? group,
  }) {
    final old = _db.select('SELECT * FROM shopping_items WHERE id = ?', [id]);
    if (old.isEmpty) return;
    final r = ShoppingRow.fromRow(old.first);
    _db.execute(
      'UPDATE shopping_items SET name = ?, qty = ?, unit = ?, sort_group = ? WHERE id = ?',
      [
        (name ?? r.name).trim(),
        clearQty ? null : (qty ?? r.qty),
        unit ?? r.unit,
        group ?? r.sortGroup,
        id,
      ],
    );
    _ping();
  }

  void deleteShoppingItem(int id) {
    _db.execute('DELETE FROM shopping_items WHERE id = ?', [id]);
    _ping();
  }

  /// 勾上时顺手记下「这条当时要多少」，改了人数重新生成才分得清买够没买够。
  /// 取消勾就把记录一并清掉，不然会显示「已买 500 克」但其实没买。
  void toggleShopping(int id, bool checked) {
    if (checked) {
      _db.execute(
        'UPDATE shopping_items SET checked = 1, '
        'bought_qty = COALESCE(bought_qty, qty) WHERE id = ?',
        [id],
      );
    } else {
      _db.execute(
        'UPDATE shopping_items SET checked = 0, bought_qty = NULL WHERE id = ?',
        [id],
      );
    }
    _ping();
  }

  void clearShopping() {
    _db.execute('DELETE FROM shopping_items');
    _db.execute('DELETE FROM shopping_plan_dishes');
    _ping();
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
