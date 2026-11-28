import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/pick_image.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('step_image_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync();
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('步骤配图带 step_ 前缀，不会被当成封面', () async {
    // 测试环境没有原生图片工具（imageToolAvailable=false），走的是原样复制：
    // 这里验证命名规则和「不裁切」，缩图由真机上的原生通道完成。
    final src = File(p.join(tmp.path, 'shot.png'))
      ..writeAsBytesSync(List<int>.generate(64, (i) => i));

    final name = await pickAndStoreImage(prePicked: src, forStep: true);

    expect(name, isNotNull);
    final n = name!;
    expect(n.startsWith('step_'), isTrue,
        reason: '图片迁移靠 step_ 前缀区分步骤图和封面');
    final stored = File(p.join(appImageDir.path, n));
    expect(stored.existsSync(), isTrue);
    expect(stored.lengthSync(), src.lengthSync(), reason: '原样保存，不裁不缩');
    expect(stored.path.endsWith('.png'), isTrue);
  });

  test('封面仍然走缩略图命名（无原生工具时退化成原样复制）', () async {
    final src = File(p.join(tmp.path, 'cover.png'))..writeAsBytesSync([1, 2, 3]);

    final name = await pickAndStoreImage(prePicked: src);

    expect(name, isNotNull);
    final n = name!;
    expect(n.startsWith('step_'), isFalse);
    expect(File(p.join(appImageDir.path, n)).existsSync(), isTrue);
  });

  test('同一毫秒内连存两张不会互相覆盖', () async {
    // 时间戳命名只到毫秒，连续选两张（或连点两次）很容易撞在同一毫秒，
    // 覆盖的后果是前一张菜的封面变成后一张的图。这里直接把撞名场景
    // 摆出来：同名文件已存在时，取名必须避让。
    final base = DateTime.now().millisecondsSinceEpoch.toString();
    File(p.join(appImageDir.path, base + '.jpg')).writeAsBytesSync([1]);
    File(p.join(appImageDir.path, base + '_1.jpg')).writeAsBytesSync([1]);

    expect(uniqueImageName(base, '.jpg'), base + '_2.jpg');

    // 整条链路也走一遍：两张不同内容都必须留下来
    final a = File(p.join(tmp.path, 'a.png'))..writeAsBytesSync([1, 1, 1]);
    final b = File(p.join(tmp.path, 'b.png'))..writeAsBytesSync([2, 2, 2]);
    final na = await pickAndStoreImage(prePicked: a);
    final nb = await pickAndStoreImage(prePicked: b);
    expect(na, isNot(nb));
    expect(File(p.join(appImageDir.path, nb!)).readAsBytesSync().first, 2);
  });
}
