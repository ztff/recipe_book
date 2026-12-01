import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/screenshot_guess.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/cover_actions.dart';

/// 1.9.53：选到手机截图当封面时先问一句。
///
/// 三块分别测：纯像素判据（喂数组就能断言）、从文件解出来的那条链、
/// 弹窗两个按钮分别返回什么。判据刻意"宁可漏报"——误报一张好照片比
/// 漏掉一张截图烦人，所以边界上全是"不提醒"的用例。
void main() {
  /// 造一张 [w]×[h] 的灰度采样图。
  Uint8List build(int w, int h, int Function(int x, int y) luma) {
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final v = luma(x, y).clamp(0, 255);
        final i = (y * w + x) * 4;
        px[i] = v;
        px[i + 1] = v;
        px[i + 2] = v;
        px[i + 3] = 255;
      }
    }
    return px;
  }

  /// 一张 19.5:9 的浅色截图：顶上是白状态栏（里面有几个字的深色像素），
  /// 底部是白色手势条，中间是浅纸色。
  Uint8List phoneShot({int w = 45, int h = 100, int body = 246}) => build(
        w,
        h,
        (x, y) {
          if (y < 6) {
            // 状态栏：白底 + 左边一坨"3:23"、右边一坨信号图标
            return (x < 4 || x > w - 4) ? 40 : 252;
          }
          if (y >= h - 5) return 252; // 手势条
          return body;
        },
      );

  group('像素判据', () {
    test('19.5:9 浅色截图：带状态栏文字也认得出来', () {
      final g = guessScreenshot(phoneShot(), width: 45, height: 100)!;
      expect(g.aspect, closeTo(0.45, 0.001));
      expect(g.topBandFlat, greaterThan(0.8), reason: '几个字的深色像素不该把整条带子判脏');
      expect(g.bottomBandFlat, 1.0);
      expect(g.flatRatio, greaterThan(0.35));
      expect(g.likely, isTrue);
    });

    test('深色主题截图也算', () {
      final px = build(45, 100, (x, y) {
        if (y < 6) return (x < 4) ? 200 : 14;
        return y >= 95 ? 10 : 24;
      });
      expect(guessScreenshot(px, width: 45, height: 100)!.likely, isTrue);
    });

    test('横拿的照片：比例就过不去', () {
      final g = guessScreenshot(
        build(100, 75, (x, y) => (x * 7 + y * 13) % 200 + 20),
        width: 100,
        height: 75,
      )!;
      expect(g.aspect, greaterThan(1));
      expect(g.likely, isFalse);
    });

    test('16:9 竖拍照片（0.5625）：在阈值外，不提醒', () {
      final g = guessScreenshot(phoneShot(w: 56, h: 100), width: 56, height: 100)!;
      expect(g.aspect, greaterThan(kScreenshotMaxAspect));
      expect(g.likely, isFalse);
    });

    test('竖构图的菜照（整屏渐变）：色带不平，不提醒', () {
      final g = guessScreenshot(
        build(50, 100, (x, y) => 60 + (x * 2 + y) ~/ 2),
        width: 50,
        height: 100,
      )!;
      expect(g.aspect, lessThanOrEqualTo(kScreenshotMaxAspect), reason: '比例这关要能过，才轮到色带');
      expect(g.topBandFlat, lessThan(kScreenshotBandFlat));
      expect(g.likely, isFalse);
    });

    test('顶栏一半明一半暗的竖图：不提醒', () {
      final g = guessScreenshot(
        build(45, 100, (x, y) {
          if (y < 6) return x < 20 ? 240 : 60;
          return 246;
        }),
        width: 45,
        height: 100,
      )!;
      expect(g.topBandFlat, lessThan(kScreenshotBandFlat));
      expect(g.likely, isFalse);
    });

    test('顶底都平但全图都是噪点：不像截图', () {
      // 上下各给一条平色带，中间全是噪点——照片里能出现，截图不会
      final px = build(45, 100, (x, y) {
        if (y < 6 || y >= 95) return 250;
        return 60 + ((x * 37 + y * 91) % 150);
      });
      final g = guessScreenshot(px, width: 45, height: 100)!;
      expect(g.likely, isFalse);
    });

    test('尺寸太小、字节数不够的图直接放过', () {
      expect(guessScreenshot(Uint8List(4 * 4 * 4), width: 4, height: 4), isNull);
      expect(guessScreenshot(Uint8List(4), width: 40, height: 40), isNull);
    });
  });

  group('从文件读', () {
    late Directory dir;

    setUpAll(() => dir = Directory.systemTemp.createTempSync('ui1953_'));
    tearDownAll(() => dir.deleteSync(recursive: true));

    /// 用真 PNG 走一遍"解码 → 缩到 64 宽 → 判据"，确认链路上没接错。
    Future<File> writePng(
      String name,
      int w,
      int h,
      void Function(Canvas) paint,
    ) async {
      final rec = ui.PictureRecorder();
      paint(Canvas(rec));
      final img = await rec.endRecording().toImage(w, h);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      await f.writeAsBytes(data!.buffer.asUint8List());
      return f;
    }

    test('一张整屏截图（含顶底两条白边）：认得出来', () async {
      final f = await writePng('shot.png', 108, 240, (c) {
        c.drawRect(
          const Rect.fromLTWH(0, 0, 108, 240),
          Paint()..color = const Color(0xFFF6F1E8),
        );
        c.drawRect(
          const Rect.fromLTWH(0, 0, 108, 12),
          Paint()..color = const Color(0xFFFFFFFF),
        );
        c.drawRect(
          const Rect.fromLTWH(0, 230, 108, 10),
          Paint()..color = const Color(0xFFFFFFFF),
        );
        // 状态栏里的"字"
        c.drawRect(
          const Rect.fromLTWH(4, 3, 20, 6),
          Paint()..color = const Color(0xFF202020),
        );
      });
      final g = await guessScreenshotOfFile(f);
      expect(g, isNotNull);
      expect(g!.likely, isTrue);
    });

    test('竖构图的菜照（整屏渐变）：不认', () async {
      final f = await writePng('food.png', 80, 160, (c) {
        c.drawRect(
          const Rect.fromLTWH(0, 0, 80, 160),
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, 0),
              const Offset(80, 160),
              [const Color(0xFF6B3A1E), const Color(0xFFE8C79A)],
            ),
        );
      });
      final g = await guessScreenshotOfFile(f);
      expect(g, isNotNull);
      expect(g!.likely, isFalse);
    });

    test('不是图片的文件：当成"不是截图"，别让选封面流程炸掉', () async {
      final f = File('${dir.path}${Platform.pathSeparator}not_image.jpg');
      await f.writeAsBytes(List<int>.filled(64, 7));
      expect(await guessScreenshotOfFile(f), isNull);
    });
  });

  group('提示弹窗', () {
    /// 打开弹窗，返回一个装结果的盒子，点按钮之后读它。
    Future<ValueNotifier<bool?>> open(WidgetTester tester) async {
      final box = ValueNotifier<bool?>(null);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async => box.value = await showScreenshotHint(c),
                child: const Text('开'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('开'));
      await tester.pumpAndSettle();
      return box;
    }

    testWidgets('点「就用这张」返回 true', (tester) async {
      final box = await open(tester);
      expect(find.text('这张像是手机截图'), findsOneWidget);
      await tester.tap(find.text('就用这张'));
      await tester.pumpAndSettle();
      expect(box.value, isTrue);
      expect(find.text('这张像是手机截图'), findsNothing);
    });

    testWidgets('点「换一张」返回 false', (tester) async {
      final box = await open(tester);
      await tester.tap(find.text('换一张'));
      await tester.pumpAndSettle();
      expect(box.value, isFalse);
    });
  });
}
