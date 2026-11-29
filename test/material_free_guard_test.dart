import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 收口规则的守卫（1.7.47 起）。
///
/// 规矩：`lib/` 下只有 `lib/platform/material_bridge.dart` 允许
/// import / export `package:material_ui`。其它任何文件绕过去，
/// 这条测试就会红，`flutter test` 过不了，也就出不了包。
///
/// 这里只查 import / export 语句，不查注释和字符串 —— 注释里写到
/// material_ui 是允许的（说明文字经常要提到它）。
void main() {
  test('lib/ 下只有 material_bridge.dart 可以 import material_ui', () {
    final bridge = 'lib/platform/material_bridge.dart';
    final pattern = RegExp(
      r'''^\s*(import|export)\s+['"]package:(material_ui|flutter/material)''',
      multiLine: true,
    );

    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path == bridge) continue;
      if (pattern.hasMatch(entity.readAsStringSync())) offenders.add(path);
    }

    expect(
      offenders,
      isEmpty,
      reason: '这些文件绕过了桥接层，请改 import 指向 $bridge：\n${offenders.join('\n')}',
    );
  });

  test('桥接文件本身确实在导出 material_ui（否则规则形同虚设）', () {
    final text = File('lib/platform/material_bridge.dart').readAsStringSync();
    expect(text.contains("package:material_ui"), isTrue);
  });
}
