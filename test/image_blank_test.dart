import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/image_stats.dart';

/// 1.9.93：空白图判定。
///
/// 自动框框到长截图顶部的留白时，裁出来是一整块纯色；这种图不该占着「封面」，
/// 复核页显示「无图 / 框选」才是实话。这里造几张极端图钉住阈值。
Future<File> _writePng(
  Directory dir,
  String name,
  int w,
  int h,
  void Function(ui.Canvas canvas, ui.Size size) draw,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  draw(canvas, ui.Size(w.toDouble(), h.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  final file = File('${dir.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file;
}

void main() {
  late Directory dir;

  setUpAll(() {
    dir = Directory.systemTemp.createTempSync('blank1993_');
  });
  tearDownAll(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('纯白整块算空白', () async {
    final f = await _writePng(dir, 'white.png', 120, 120, (c, s) {
      c.drawRect(ui.Offset.zero & s, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    });
    expect(await isBlankImage(f), isTrue);
  });

  test('深色底上的一片纯黑也算空白', () async {
    final f = await _writePng(dir, 'black.png', 120, 120, (c, s) {
      c.drawRect(ui.Offset.zero & s, ui.Paint()..color = const ui.Color(0xFF121212));
    });
    expect(await isBlankImage(f), isTrue);
  });

  test('有明暗变化的图不算空白', () async {
    final f = await _writePng(dir, 'gradient.png', 120, 120, (c, s) {
      final rect = ui.Offset.zero & s;
      c.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            ui.Offset.zero,
            ui.Offset(s.width, s.height),
            const [ui.Color(0xFF1B120C), ui.Color(0xFFE8C89B)],
          ),
      );
    });
    expect(await isBlankImage(f), isFalse);
  });

  test('整张透明也等于没有内容', () async {
    final f = await _writePng(dir, 'clear.png', 60, 60, (c, s) {
      // 什么都不画，留 alpha=0
    });
    expect(await isBlankImage(f), isTrue);
  });

  test('读不出来的文件不判空（宁可留图也不丢）', () async {
    final f = File('${dir.path}${Platform.pathSeparator}broken.png');
    await f.writeAsBytes(const [1, 2, 3, 4], flush: true);
    expect(await isBlankImage(f), isFalse);

    final missing = File('${dir.path}${Platform.pathSeparator}nope.png');
    expect(await isBlankImage(missing), isFalse);
  });
}
