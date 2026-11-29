import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/data/db.dart';
import 'package:sqlite3/sqlite3.dart';

/// 1.7.49 的两处地基改动：schema 版本号 + 快照先写临时文件。
void main() {
  test('新库打开后 user_version 就是当前 schema 版本', () async {
    final dir = Directory.systemTemp.createTempSync('rb_schema');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = await AppDb.open(dataDir: dir);
    addTearDown(db.closeConnection);

    expect(db.dbSchemaVersion, AppDb.schemaVersion);
  });

  test('重开不会重复补内置规则，版本号稳定', () async {
    final dir = Directory.systemTemp.createTempSync('rb_schema2');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = await AppDb.open(dataDir: dir);
    addTearDown(db.closeConnection);

    final before = db.ingredientRules().length;
    expect(before, greaterThan(0));

    db.closeConnection();
    db.reopen();

    expect(db.dbSchemaVersion, AppDb.schemaVersion);
    expect(db.ingredientRules().length, before, reason: '内置规则是 INSERT OR IGNORE，不该翻倍');
  });

  test('snapshotTo 覆盖已有备份，且不留 .tmp', () async {
    final dir = Directory.systemTemp.createTempSync('rb_snap');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = await AppDb.open(dataDir: dir);
    addTearDown(db.closeConnection);
    db.saveRecipe(
      RecipeDraft(
        name: '快照测试',
        ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
        steps: [DraftStep(text: '撒')],
      ),
      'kuai zhao',
    );

    final path = p.join(dir.path, 'backup.sqlite');
    // 先放一个旧的「备份」，靠覆盖验证不会被删掉后留下空文件
    File(path).writeAsStringSync('old backup');

    db.snapshotTo(path);
    expect(File(path).existsSync(), isTrue);
    expect(File('$path.tmp').existsSync(), isFalse);

    // 再快照一次：目标已存在也要能覆盖成功
    db.snapshotTo(path);
    expect(File('$path.tmp').existsSync(), isFalse);

    final snap = sqlite3.open(path);
    addTearDown(snap.close);
    final rows = snap.select('SELECT COUNT(*) AS c FROM recipes');
    expect(rows.first['c'], 1);
  });
}
