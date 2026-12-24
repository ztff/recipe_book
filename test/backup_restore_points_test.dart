import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/backup.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/backup_points_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yg/backup');
  late Directory tmp;
  late AppDb db;
  late List<Map<String, Object>> files;
  late List<String> opened;
  String? Function(String name) openPath;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('backup_restore_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
    db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    app.appDb = db;
    files = [];
    opened = [];
    openPath = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'list':
              return files.map((e) => Map<String, Object>.from(e)).toList();
            case 'open':
              final name = (call.arguments as Map)['name'] as String;
              opened.add(name);
              return openPath(name);
            default:
              return null;
          }
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    db.close();
    appSettings.value = const AppSettings();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
  }

  test('timeFromName 解析时间；openForRestore 只接标准文件名', () async {
    final t = BackupService.timeFromName('recipe_backup_20261224_120000.zip');
    expect(t, DateTime(2026, 12, 24, 12));
    expect(BackupService.timeFromName('recipe_backup_old.zip'), isNull);

    final f = File(p.join(tmp.path, 'cached.zip'))..writeAsStringSync('zip');
    openPath = (_) => f.path;
    final got = await BackupService.openForRestore(
      'recipe_backup_20261224_120000.zip',
    );
    expect(got?.path, f.path);
    expect(opened, ['recipe_backup_20261224_120000.zip']);

    expect(
      await BackupService.openForRestore(
        '../recipe_backup_20261224_120000.zip',
      ),
      isNull,
    );
    expect(await BackupService.openForRestore('other.zip'), isNull);
    expect(opened, ['recipe_backup_20261224_120000.zip']);
  });

  testWidgets('从备份导入页列出自动备份，取消确认不会调用读取', (tester) async {
    files.add({'name': 'recipe_backup_20261224_120000.zip', 'size': 2048});
    await pumpPage(tester);
    expect(find.text('Download/recipe_book_backup：1 份 · 2 KB'), findsOneWidget);

    await tester.tap(find.text('从备份导入'));
    await tester.pumpAndSettle();
    expect(find.text('选择其他文件'), findsOneWidget);
    expect(find.text('2026-12-24 12:00'), findsOneWidget);
    expect(find.text('2 KB'), findsOneWidget);

    await tester.tap(find.text('2026-12-24 12:00'));
    await tester.pumpAndSettle();
    expect(find.text('从这份备份恢复？'), findsOneWidget);
    expect(find.textContaining('2026-12-24 12:00 · 2 KB'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('Download/recipe_book_backup：1 份 · 2 KB'), findsOneWidget);
  });

  testWidgets('选择其他文件返回 pickFile；点自动备份返回对应项', (tester) async {
    files.add({'name': 'recipe_backup_20261224_120000.zip', 'size': 2048});
    ImportPick? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: AppTextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<ImportPick>(
                  MaterialPageRoute(builder: (_) => const BackupPointsPage()),
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择其他文件'));
    await tester.pumpAndSettle();
    expect(result?.pickFile, isTrue);

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-12-24 12:00'));
    await tester.pumpAndSettle();
    expect(result?.pickFile, isFalse);
    expect(result?.item?.name, 'recipe_backup_20261224_120000.zip');
  });

  testWidgets('读取失败时提示，不会进入导入', (tester) async {
    files.add({'name': 'recipe_backup_20261224_120000.zip', 'size': 2048});
    openPath = (_) => null;
    await pumpPage(tester);
    await tester.tap(find.text('从备份导入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-12-24 12:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();

    expect(opened, ['recipe_backup_20261224_120000.zip']);
    expect(find.text('读取备份失败，可能已被系统删掉'), findsOneWidget);
    expect(find.text('正在导入备份'), findsNothing);
  });
}
