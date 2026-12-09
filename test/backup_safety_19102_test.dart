import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/backup.dart';
import 'package:recipe_book/data/db.dart';

/// 1.9.102：备份这一块的原则是「失败要说得出口，且不许伤到手上的数据」。
/// 这里钉住的是最要紧的两条：打不出完整包就别留下假包；坏包不许动本地库和图。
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
    tmp = Directory.systemTemp.createTempSync('backup_safety_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('导出成功后不留快照残渣，包能被正常读回来', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);
    db.saveRecipe(_draft('葱油拌面'), 'congyoubanmian');

    final zip = p.join(tmp.path, 'out.zip');
    await exportBackup(db, zip);

    expect(File(zip).existsSync(), isTrue);
    expect(
      File(zip + '.snapshot.sqlite').existsSync(),
      isFalse,
      reason: '快照临时文件必须在 finally 里清掉',
    );

    final archive = ZipDecoder().decodeBytes(File(zip).readAsBytesSync());
    final names = archive.files.map((f) => f.name).toList();
    expect(names, contains('recipe_book.sqlite'));
  });

  test('导出失败时不在目标位置留下半截包', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);
    db.saveRecipe(_draft('葱油拌面'), 'congyoubanmian');

    // 目标路径已经是个目录：写不进去，必须报错而不是静默返回一个「成功」的路径
    final bad = p.join(tmp.path, 'as_dir');
    Directory(bad).createSync();
    await expectLater(exportBackup(db, bad), throwsA(anything));
    expect(File(bad).existsSync(), isFalse, reason: '目录不该被当成 zip 文件');
  });

  test('坏包导入失败时，本地菜谱和图片原样保留，数据目录不留半截库', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    addTearDown(db.close);
    db.saveRecipe(_draft('本地菜', image: 'keep.jpg'), 'bendicai');
    File(p.join(appImageDir.path, 'keep.jpg')).writeAsBytesSync([9, 9, 9]);
    final dbPath = db.dbFilePath!;

    // 造一个「库文件是一堆垃圾字节」的包
    final badZip = p.join(tmp.path, 'bad.zip');
    final encoder = ZipFileEncoder();
    encoder.create(badZip);
    final junk = File(p.join(tmp.path, 'junk.sqlite'))
      ..writeAsStringSync('this is definitely not a sqlite database');
    await encoder.addFile(junk, 'recipe_book.sqlite');
    await encoder.close();

    await expectLater(
      importBackup(File(badZip), db),
      throwsA(isA<Exception>()),
    );

    expect(
      db.allRecipes().map((r) => r.name),
      ['本地菜'],
      reason: '坏包在试开那一步就被拦住，本地库一个字都不该动',
    );
    expect(
      File(p.join(appImageDir.path, 'keep.jpg')).existsSync(),
      isTrue,
      reason: '图片要到换库之后才动，坏包连那一步都到不了',
    );
    expect(
      File('$dbPath.importing').existsSync(),
      isFalse,
      reason: '被拦下的半截库不该留在数据目录里',
    );
    expect(
      File('$dbPath.previous').existsSync(),
      isFalse,
      reason: '还没走到换库那一步，不该有 .previous',
    );
  });
}
