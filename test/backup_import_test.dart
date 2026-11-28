import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/backup.dart';
import 'package:recipe_book/data/db.dart';
import 'package:sqlite3/sqlite3.dart';

RecipeDraft _draft(String name, {String? image}) => RecipeDraft(
      name: name,
      imagePath: image,
      cuisine: '家常',
      taste: '咸鲜',
      difficulty: 1,
      minutes: 10,
      servings: 2,
      ingredients: [DraftIngredient(name: '盐', grp: '调料')],
      steps: [DraftStep(text: '放盐')],
    );

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('backup_import_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('导入后不用重启，同一个 AppDb 就能读到备份里的数据', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('旧菜'), 'jiucai');
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    // 本地改成另一套数据，模拟「导入前库里已经是别的内容」
    db.wipeAll();
    db.saveRecipe(_draft('新菜'), 'xincai');
    expect(db.allRecipes().map((r) => r.name), ['新菜']);

    await importBackup(File(zip), db);

    expect(
      db.allRecipes().map((r) => r.name),
      ['旧菜'],
      reason: '导入完连接已重开，不重启就能读到备份数据',
    );
    // 重开后的连接还能照常写
    db.saveRecipe(_draft('导入后新增'), 'daoruhouxinzeng');
    expect(db.allRecipes().length, 2);
  });

  test('导入会把图片目录换成备份里的那一份', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('有图菜', image: 'a.jpg'), 'youtucai');
    File(p.join(appImageDir.path, 'a.jpg')).writeAsBytesSync([1, 2, 3]);
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    // 备份之后本地又多出来的图，导入后应该消失
    File(p.join(appImageDir.path, 'local.jpg')).writeAsBytesSync([9]);

    await importBackup(File(zip), db);

    expect(File(p.join(appImageDir.path, 'a.jpg')).existsSync(), isTrue);
    expect(File(p.join(appImageDir.path, 'local.jpg')).existsSync(), isFalse);
  });

  test('换图片失败时旧图一张不动，库也不动', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('有图菜', image: 'a.jpg'), 'youtucai');
    File(p.join(appImageDir.path, 'a.jpg')).writeAsBytesSync([1, 2, 3]);
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    // 本地另有用户自己的图，失败时不能丢
    final mine = File(p.join(appImageDir.path, 'mine.jpg'))..writeAsBytesSync([7]);
    // 在临时图片目录的位置放一个同名文件，让拷贝阶段直接失败
    File(appImageDir.path + '.importing').writeAsStringSync('occupied');

    await expectLater(importBackup(File(zip), db), throwsA(isA<Exception>()));

    expect(mine.existsSync(), isTrue, reason: '失败不能删用户的图');
    expect(File(p.join(appImageDir.path, 'a.jpg')).existsSync(), isTrue);
    expect(db.allRecipes().map((r) => r.name), ['有图菜'], reason: '库也不该动');
  });

  test('备份里没有图片时不动本地图片目录', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('无图菜'), 'wutucai');
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    final mine = File(p.join(appImageDir.path, 'mine.jpg'))..writeAsBytesSync([7]);
    await importBackup(File(zip), db);

    expect(mine.existsSync(), isTrue);
    expect(db.allRecipes().map((r) => r.name), ['无图菜']);
  });

  test('换图成功后不留下 .importing / .previous 残留', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('有图菜', image: 'a.jpg'), 'youtucai');
    File(p.join(appImageDir.path, 'a.jpg')).writeAsBytesSync([1, 2, 3]);
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    await importBackup(File(zip), db);

    expect(Directory(appImageDir.path + '.importing').existsSync(), isFalse);
    expect(Directory(appImageDir.path + '.previous').existsSync(), isFalse);
    expect(File(p.join(appImageDir.path, 'a.jpg')).existsSync(), isTrue);
  });

  test('新库换上去却打不开时整库回滚，旧库和连接都还在', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);
    db.saveRecipe(_draft('原菜'), 'yuancai');

    // 造一个「SELECT COUNT(*) 能过、但迁移会炸」的库：
    // ingredient_rules 上挂一个 abort 触发器，_migrate 补内置规则时必抛。
    final badPath = p.join(tmp.path, 'bad', 'recipe_book.sqlite');
    Directory(p.dirname(badPath)).createSync(recursive: true);
    final bad = sqlite3.open(badPath);
    bad.execute(
      'CREATE TABLE recipes (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)',
    );
    bad.execute(
      'CREATE TABLE ingredient_rules ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, '
      "grp TEXT NOT NULL DEFAULT '', unit TEXT NOT NULL DEFAULT '', "
      'builtin INTEGER NOT NULL DEFAULT 0, enabled INTEGER NOT NULL DEFAULT 1, '
      'updated_at INTEGER)',
    );
    bad.execute(
      "CREATE TRIGGER boom BEFORE INSERT ON ingredient_rules "
      "BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    bad.close();

    final badZip = p.join(tmp.path, 'bad.zip');
    final encoder = ZipFileEncoder();
    encoder.create(badZip);
    await encoder.addFile(File(badPath), 'recipe_book.sqlite');
    await encoder.close();

    await expectLater(importBackup(File(badZip), db), throwsA(isA<Exception>()));

    expect(
      db.allRecipes().map((r) => r.name),
      ['原菜'],
      reason: '回滚后连接必须是可用的，而且读到的是旧库',
    );
    // 连接真的能用：还能接着写
    db.saveRecipe(_draft('回滚后新增'), 'huigunhou');
    expect(db.allRecipes().length, 2);
    expect(File(db.dbFilePath! + '.previous').existsSync(), isFalse,
        reason: '回滚后不该留下 .previous');
  });

  test('备份里缺图时导入照常成功，但会报出缺了哪几张', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    // 库里引用了图，但文件根本不存在（手工拼的包、或早期没打包图片的备份）
    db.saveRecipe(_draft('图丢了', image: 'missing.jpg'), 'tudiule');
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    final result = await importBackup(File(zip), db);

    expect(db.allRecipes().map((r) => r.name), ['图丢了'], reason: '文字数据照常导入');
    expect(result.missingImages, ['missing.jpg']);
  });

  test('图片齐全时 missingImages 为空', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('有图菜', image: 'a.jpg'), 'youtucai');
    File(p.join(appImageDir.path, 'a.jpg')).writeAsBytesSync([1, 2, 3]);
    final zip = p.join(tmp.path, 'backup.zip');
    await exportBackup(db, zip);

    final result = await importBackup(File(zip), db);

    expect(result.missingImages, isEmpty);
  });

  test('备份包里没有数据库时抛错，旧库不受影响', () async {    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('原菜'), 'yuancai');

    final badZip = p.join(tmp.path, 'bad.zip');
    final note = File(p.join(tmp.path, 'note.txt'))..writeAsStringSync('x');
    final encoder = ZipFileEncoder();
    encoder.create(badZip);
    await encoder.addFile(note, 'note.txt');
    await encoder.close();

    await expectLater(
      importBackup(File(badZip), db),
      throwsA(isA<Exception>()),
    );
    expect(db.allRecipes().map((r) => r.name), ['原菜']);
  });

  test('备份里的数据库打不开时抛错，旧库不受影响', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);

    db.saveRecipe(_draft('原菜'), 'yuancai');

    final badZip = p.join(tmp.path, 'broken.zip');
    final broken = File(p.join(tmp.path, 'recipe_book.sqlite'))
      ..writeAsStringSync('这不是一个数据库');
    final encoder = ZipFileEncoder();
    encoder.create(badZip);
    await encoder.addFile(broken, 'recipe_book.sqlite');
    await encoder.close();

    await expectLater(
      importBackup(File(badZip), db),
      throwsA(isA<Exception>()),
    );
    expect(db.allRecipes().map((r) => r.name), ['原菜']);
  });
}
