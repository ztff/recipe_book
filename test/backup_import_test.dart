import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/backup.dart';
import 'package:recipe_book/data/db.dart';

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

  test('备份包里没有数据库时抛错，旧库不受影响', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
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
