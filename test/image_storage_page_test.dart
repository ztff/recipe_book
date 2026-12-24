import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/image_store.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/image_storage_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('image_storage_test_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
    app.appDb = AppDb.memory();
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  void writeImage(String name, int bytes) {
    File(p.join(appImageDir.path, name)).writeAsBytesSync(
      List<int>.filled(bytes, 7),
    );
  }

  AppDb dbWithCover(String imageName) {
    final db = app.appDb;
    db.saveRecipe(
      RecipeDraft(
        name: '有图菜',
        imagePath: imageName,
        cuisine: '家常',
        taste: '咸鲜',
        difficulty: 1,
        minutes: 10,
        servings: 2,
        ingredients: [DraftIngredient(name: '盐', grp: '调料')],
        steps: [DraftStep(text: '放盐')],
      ),
      'youtucai',
    );
    return db;
  }

  test('统计：被引用 / 孤儿 / 临时残留分开算，可清理只含孤儿和临时', () {
    writeImage('keep.jpg', 100);
    writeImage('orphan.jpg', 50);
    writeImage('.tmp.keep.jpg', 10);

    final s = scanImageStorage({'keep.jpg'});

    expect(s.dirExists, isTrue);
    expect(s.referencesEmpty, isFalse);
    expect(s.totalFiles, 3);
    expect(s.totalBytes, 160);
    expect(s.referencedFiles, 1);
    expect(s.referencedBytes, 100);
    expect(s.orphanFiles, 1);
    expect(s.orphanBytes, 50);
    expect(s.tempFiles, 1);
    expect(s.tempBytes, 10);
    expect(s.reclaimableFiles, 2);
    expect(s.reclaimableBytes, 60);
    expect(s.protectedFiles, 0);
  });

  test('统计：引用集为空时正常图算受保护，只有临时文件可清理', () {
    writeImage('a.jpg', 100);
    writeImage('b.jpg', 50);
    writeImage('.tmp.c.jpg', 10);

    final s = scanImageStorage(const {});

    expect(s.referencesEmpty, isTrue);
    expect(s.totalBytes, 160);
    expect(s.orphanFiles, 2);
    expect(s.tempFiles, 1);
    expect(s.reclaimableFiles, 1);
    expect(s.reclaimableBytes, 10);
    expect(s.protectedFiles, 2);
    expect(s.protectedBytes, 150);
  });

  test('统计：图片目录不存在时全为 0', () {
    appImageDir = Directory(p.join(tmp.path, 'missing'));
    final s = scanImageStorage({'keep.jpg'});
    expect(s.dirExists, isFalse);
    expect(s.totalFiles, 0);
    expect(s.totalBytes, 0);
    expect(s.reclaimableFiles, 0);
  });

  testWidgets('有引用时：展示占用明细，确认后只删孤儿和临时文件', (tester) async {
    dbWithCover('keep.jpg');
    writeImage('keep.jpg', 100);
    writeImage('orphan.jpg', 50);
    writeImage('.tmp.keep.jpg', 10);

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ImageStoragePage()));
    await tester.pumpAndSettle();

    expect(find.text('160 B'), findsOneWidget);
    expect(find.text('3 个文件 · 1 张被菜谱引用'), findsOneWidget);
    expect(find.text('1 张 · 100 B'), findsOneWidget);
    expect(find.text('1 个 · 50 B'), findsOneWidget);
    expect(find.text('1 个 · 10 B'), findsOneWidget);
    expect(find.text('清理孤儿图（2 个 · 60 B）'), findsOneWidget);
    expect(find.textContaining('已保护'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('clean-orphan-images')));
    await tester.pumpAndSettle();
    expect(find.text('清理孤儿图？'), findsOneWidget);
    expect(find.textContaining('被菜谱引用的图片不受影响'), findsOneWidget);

    await tester.tap(find.text('清理'));
    await tester.pumpAndSettle();

    expect(File(p.join(appImageDir.path, 'keep.jpg')).existsSync(), isTrue);
    expect(File(p.join(appImageDir.path, 'orphan.jpg')).existsSync(), isFalse);
    expect(
      File(p.join(appImageDir.path, '.tmp.keep.jpg')).existsSync(),
      isFalse,
    );
    expect(find.text('已清理 2 个文件，释放 60 B'), findsOneWidget);
    expect(find.text('100 B'), findsOneWidget);
    expect(find.text('没有可清理的文件'), findsOneWidget);
  });

  testWidgets('引用为空时：正常图受保护，只清理临时残留', (tester) async {
    writeImage('a.jpg', 100);
    writeImage('b.jpg', 50);
    writeImage('.tmp.c.jpg', 10);

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ImageStoragePage()));
    await tester.pumpAndSettle();

    expect(find.text('有 2 个未引用文件已保护'), findsOneWidget);
    expect(find.text('清理临时文件（1 个 · 10 B）'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clean-orphan-images')));
    await tester.pumpAndSettle();
    expect(find.text('清理临时文件？'), findsOneWidget);
    expect(find.textContaining('正常图片会保留不删'), findsOneWidget);

    await tester.tap(find.text('清理'));
    await tester.pumpAndSettle();

    expect(File(p.join(appImageDir.path, 'a.jpg')).existsSync(), isTrue);
    expect(File(p.join(appImageDir.path, 'b.jpg')).existsSync(), isTrue);
    expect(
      File(p.join(appImageDir.path, '.tmp.c.jpg')).existsSync(),
      isFalse,
    );
    expect(find.text('已清理 1 个文件，释放 10 B'), findsOneWidget);
    expect(find.text('有 2 个未引用文件已保护'), findsOneWidget);
    expect(find.text('150 B'), findsOneWidget);
  });

  testWidgets('数据与备份页入口：显示摘要并可进入图片占用页', (tester) async {
    dbWithCover('keep.jpg');
    writeImage('keep.jpg', 100);
    writeImage('orphan.jpg', 50);

    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();

    expect(find.text('图片占用与清理'), findsOneWidget);
    expect(find.text('共 150 B · 可清理 1 个（50 B）'), findsOneWidget);

    await tester.ensureVisible(find.text('图片占用与清理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('图片占用与清理'));
    await tester.pumpAndSettle();

    expect(find.byType(ImageStoragePage), findsOneWidget);
    expect(find.text('150 B'), findsOneWidget);
  });

  testWidgets('135% 字号：占用页与设置入口不溢出', (tester) async {
    dbWithCover('keep.jpg');
    writeImage('keep.jpg', 100);
    writeImage('orphan.jpg', 50);
    writeImage('.tmp.keep.jpg', 10);

    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MaterialApp(home: ImageStoragePage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('清理孤儿图（2 个 · 60 B）'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('共 160 B · 可清理 2 个（60 B）'), findsOneWidget);
  });
}