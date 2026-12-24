import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/pick_image.dart';
import 'package:recipe_book/features/recipes/cover_pick.dart';

File fixture(String name) =>
    File(p.join(Directory.current.path, 'test', 'fixtures', name));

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

  test('按文件内容识别动图：GIF / 动态 WebP 是，静态 WebP / PNG 不是', () {
    expect(
      animatedImageExtFromBytes(fixture('step_anim.gif').readAsBytesSync()),
      '.gif',
    );
    expect(
      animatedImageExtFromBytes(fixture('step_anim.webp').readAsBytesSync()),
      '.webp',
    );
    expect(
      animatedImageExtFromBytes(fixture('step_static.webp').readAsBytesSync()),
      isNull,
    );
    expect(
      animatedImageExtFromBytes(fixture('step_sample.png').readAsBytesSync()),
      isNull,
    );
    // 只有 animation 位、没有 ANIM 块的最小容器也能认出来。
    final minimal = <int>[
      0x52, 0x49, 0x46, 0x46, 0x16, 0x00, 0x00, 0x00, // RIFF....WEBP
      0x57, 0x45, 0x42, 0x50,
      0x56, 0x50, 0x38, 0x58, 0x0A, 0x00, 0x00, 0x00, // VP8X + size 10
      0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ];
    expect(animatedImageExtFromBytes(Uint8List.fromList(minimal)), '.webp');
  });

  test('步骤动图原样复制字节，扩展名按内容定并带 step_ 前缀', () async {
    // 模拟链接导入：临时文件扩展名恒为 .jpg，但内容其实是动图。
    for (final entry in <String, String>{
      'step_anim.gif': '.gif',
      'step_anim.webp': '.webp',
    }.entries) {
      final raw = fixture(entry.key).readAsBytesSync();
      final src = File(p.join(tmp.path, 'net_step.jpg'))..writeAsBytesSync(raw);

      final name = await pickAndStoreImage(prePicked: src, forStep: true);

      expect(name, isNotNull);
      expect(name!.startsWith('step_'), isTrue);
      expect(name.endsWith(entry.value), isTrue);
      final stored = File(p.join(appImageDir.path, name));
      expect(stored.readAsBytesSync(), raw, reason: '动图不能重编码，字节必须一致');
    }
  });

  test('storeImageBytes 的步骤动图同样原样保存', () async {
    final raw = fixture('step_anim.gif').readAsBytesSync();
    final name = await storeImageBytes(raw, forStep: true);
    expect(name, isNotNull);
    expect(name!.endsWith('.gif'), isTrue);
    expect(File(p.join(appImageDir.path, name)).readAsBytesSync(), raw);
  });

  testWidgets('GIF / 动态 WebP 夹具能被解码为多帧（展示链路基础）', (tester) async {
    for (final name in ['step_anim.gif', 'step_anim.webp']) {
      final frames = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(
          fixture(name).readAsBytesSync(),
        );
        final n = codec.frameCount;
        codec.dispose();
        return n;
      });
      expect(frames, greaterThan(1), reason: name);
    }
  });

  testWidgets('recropStepImage 对动图直接返回原名，不进入裁剪页', (tester) async {
    final raw = fixture('step_anim.gif').readAsBytesSync();
    File(p.join(appImageDir.path, 'step_anim.gif')).writeAsBytesSync(raw);

    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) {
          ctx = c;
          return const Scaffold(body: SizedBox());
        },
      ),
    ));

    final out = await recropStepImage(ctx, 'step_anim.gif');
    expect(out, 'step_anim.gif');
    expect(tester.takeException(), isNull);
  });
}
