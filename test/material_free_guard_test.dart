import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 收口规则的守卫（1.7.47 起）。
///
/// 规矩：整个仓库的 Dart 代码里，只有 `lib/platform/material_bridge.dart`
/// 允许 import / export `package:material_ui`。其它任何文件绕过去，
/// 这条测试就会红，`flutter test` 过不了，也就出不了包。
///
/// 检查范围是 `lib/` + `test/`；`third_party/` 是 vendor 进来的 M3E 上游源码，
/// 它自己依赖 material_ui，属于 A2（fork 改造）才处理的范围，这里的规则不管它。
///
/// 只查 import / export 语句，不查注释和字符串 —— 注释里提到 material_ui 是允许的。
void main() {
  const bridge = 'lib/platform/material_bridge.dart';
  final pattern = RegExp(
    r'''^\s*(import|export)\s+['"]package:(material_ui|flutter/material)''',
    multiLine: true,
  );

  test('lib/ 和 test/ 里只有 material_bridge.dart 可以 import material_ui', () {
    final offenders = <String>[];
    var scanned = 0;
    for (final dir in ['lib', 'test']) {
      for (final entity in Directory(dir).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final path = entity.path.replaceAll(r'\', '/');
        if (path == bridge) continue;
        scanned++;
        if (pattern.hasMatch(entity.readAsStringSync())) offenders.add(path);
      }
    }

    expect(scanned, greaterThan(50), reason: '没扫到文件，路径可能不对');
    expect(
      offenders,
      isEmpty,
      reason: '这些文件绕过了桥接层，请改 import 指向 $bridge：\n${offenders.join('\n')}',
    );
  });

  test('桥接文件本身确实在导出 material_ui（否则规则形同虚设）', () {
    final text = File(bridge).readAsStringSync();
    expect(text.contains('package:material_ui'), isTrue);
  });
}
