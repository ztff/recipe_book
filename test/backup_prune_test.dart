import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/backup.dart';
import 'package:recipe_book/core/paths.dart';

/// N6（第三轮审查）：自动备份固定保留最近 [BackupService.keep] 份，
/// 超出后在 run 结尾自动删最旧的。这里通过 yg/backup 假通道验证。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yg/backup');
  late List<Map<String, Object>> files;
  late List<String> deleted;

  setUp(() {
    appImageDir = Directory.systemTemp.createTempSync('backup_prune_');
    files = [];
    deleted = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'save':
              final args = call.arguments as Map;
              final name = args['name'] as String;
              files.insert(0, {'name': name, 'size': 123});
              return 'Download/recipe_book_backup/$name';
            case 'list':
              return files.map((e) => Map<String, Object>.from(e)).toList();
            case 'delete':
              final names = ((call.arguments as Map)['names'] as List<dynamic>)
                  .cast<String>();
              deleted.addAll(names);
              files.removeWhere((e) => names.contains(e['name']));
              return names.length;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    try {
      appImageDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<BackupOutcome> runBackup() => BackupService.run(
    snapshot: (path) => File(path).writeAsStringSync('sqlite'),
    onlyImages: const {},
  );

  test('超过保留份数时，跑完备份删掉最旧的几份', () async {
    expect(BackupService.keep, 10);
    for (var i = 10; i >= 1; i--) {
      files.add({
        'name':
            'recipe_backup_202601' +
            i.toString().padLeft(2, '0') +
            '_120000.zip',
        'size': 1024,
      });
    }

    final r = await runBackup();
    expect(r.ok, isTrue, reason: r.error);
    expect(files, hasLength(10));
    expect(deleted, ['recipe_backup_20260101_120000.zip']);
  });

  test('没超过保留份数时不删任何备份', () async {
    files.addAll([
      {'name': 'recipe_backup_20260102_120000.zip', 'size': 1024},
      {'name': 'recipe_backup_20260101_120000.zip', 'size': 1024},
    ]);

    final r = await runBackup();
    expect(r.ok, isTrue, reason: r.error);
    expect(files, hasLength(3));
    expect(deleted, isEmpty);
  });
}
