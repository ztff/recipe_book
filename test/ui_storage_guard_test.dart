import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 结构守卫（1.7.50 起）。
///
/// 两条规矩，都是为了让「以后改一行」不会悄悄把架构拆回去：
/// 1. UI 层（features / widgets）不许写文件系统：图片和备份的增删改只能走
///    `data/image_store.dart`、`data/backup.dart`。只读展示（`Image.file`）
///    仍然允许，所以不禁 `File(` / `dart:io`。
/// 2. `lib` 内部不许 import `main.dart`：全局数据库在 `data/db_holder.dart`，
///    入口文件只做装配，否则 core↔main 的循环依赖会卷土重来。
void main() {
  final root = Directory.current;

  List<File> dartFilesIn(List<String> dirs) {
    final out = <File>[];
    for (final d in dirs) {
      final dir = Directory('${root.path}/$d');
      if (!dir.existsSync()) continue;
      out.addAll(dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')));
    }
    return out;
  }

  test('UI 层不直接写文件系统（R50）', () {
    // 这些调用一出现，说明又有人绕过 image_store / backup 自己动盘。
    final banned = <String>[
      'deleteSync(',
      'renameSync(',
      'createSync(',
      'copySync(',
      'writeAsBytes',
      'writeAsString',
      'openSync(',
      '.delete()',
      '.rename(',
      'Directory(',
      'getTemporaryDirectory(',
    ];
    final hits = <String>[];
    for (final f in dartFilesIn(['lib/features', 'lib/widgets'])) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        // 注释里提到不算
        final line = lines[i].trimLeft();
        if (line.startsWith('//') || line.startsWith('///')) continue;
        for (final b in banned) {
          if (lines[i].contains(b)) {
            hits.add('${f.path.substring(root.path.length + 1)}:${i + 1}  ${lines[i].trim()}');
          }
        }
      }
    }
    expect(hits, isEmpty,
        reason: '页面层直接操作文件系统了，请走 data/image_store.dart 或 data/backup.dart：\n${hits.join('\n')}');
  });

  test('lib 内部不再 import main.dart（R49）', () {
    final hits = <String>[];
    for (final f in dartFilesIn(['lib'])) {
      if (f.path.endsWith('lib/main.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (!line.startsWith('import ')) continue;
        if (line.contains("'main.dart'") ||
            line.contains('"main.dart"') ||
            line.contains('package:recipe_book/main.dart')) {
          hits.add('${f.path.substring(root.path.length + 1)}:${i + 1}  $line');
        }
      }
    }
    expect(hits, isEmpty,
        reason: '全局数据库请从 data/db_holder.dart 取，别再指向入口文件：\n${hits.join('\n')}');
  });
}
