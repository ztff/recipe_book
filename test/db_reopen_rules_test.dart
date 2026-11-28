import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/data/backup.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('db_reopen_');
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('导入后重开不会往备份库里补内置规则', () async {
    final db = await AppDb.open(dataDir: tmp);
    addTearDown(db.close);

    // 造一份「用户自己精简过」的库：内置规则全删，只留一条自定义
    db.resetIngredientRules();
    for (final r in db.ingredientRules()) {
      db.deleteIngredientRule(r.id);
    }
    db.saveIngredientRule(name: '自制酱', grp: '调料', unit: '勺');
    expect(db.ingredientRules().length, 1);

    // 模拟导入备份后重开
    db.closeConnection();
    db.reopen(afterImport: true);

    final rules = db.ingredientRules();
    expect(rules.length, 1,
        reason: '备份是完整快照，重开后不该被塞进几十条内置规则');
    expect(rules.first.name, '自制酱');
  });

  test('备份里一条规则都没有（很老的库）才补内置规则', () async {
    final db = await AppDb.open(dataDir: tmp);
    addTearDown(db.close);

    for (final r in db.ingredientRules()) {
      db.deleteIngredientRule(r.id);
    }
    expect(db.ingredientRules(), isEmpty);

    db.closeConnection();
    db.reopen(afterImport: true);

    expect(db.ingredientRules(), isNotEmpty,
        reason: '规则表全空的话识别用料没有规则可用，必须兜底补回来');
  });

  test('普通重开（非导入）照旧补规则，用户新增的不会被覆盖', () async {
    final db = await AppDb.open(dataDir: tmp);
    addTearDown(db.close);

    db.saveIngredientRule(name: '自制酱', grp: '调料', unit: '勺');
    final before = db.ingredientRules().length;

    db.closeConnection();
    db.reopen();

    final rules = db.ingredientRules();
    expect(rules.length, before);
    expect(rules.any((r) => r.name == '自制酱'), isTrue);
  });

  test('导出备份不留快照临时文件', () async {
    final db = await AppDb.open(dataDir: tmp);
    addTearDown(db.close);
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
    db.saveRecipe(
      RecipeDraft(
        name: '测试菜',
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便炒')],
      ),
      '',
    );

    final zip = p.join(tmp.path, 'out.zip');
    await exportBackup(db, zip);

    expect(File(zip).existsSync(), isTrue);
    expect(File(zip + '.snapshot.sqlite').existsSync(), isFalse,
        reason: 'VACUUM INTO 的中间文件要清掉，不然用户目录里会堆垃圾');
  });
}
