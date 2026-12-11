import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/screenshot_guess.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/cover_check_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

/// 1.9.54：封面体检把"图在、但是截图"的菜挑出来。
///
/// 1.9.53 只拦新选的图，存量照躺。这版补一个只读的体检页：
/// 扫一遍（串行、带进度），把像截图的列出来，行尾一枚「换一张」。
///
/// 分两层测：真扫描（`scanScreenshotCovers`）在普通 test 里跑，图片解码的
/// 真异步才有机会完成；页面状态用注入的 scanner 测——widget test 是假时钟，
/// 推不动文件 I/O，硬等只会挂住。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1954_');
  });
  setUp(() => db.wipeAll());
  tearDownAll(() {
    appImageDir.deleteSync(recursive: true);
  });

  /// 写一张真 PNG 进图片目录，返回文件名。
  Future<String> writeImage(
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
    await File('${appImageDir.path}${Platform.pathSeparator}$name')
        .writeAsBytes(data!.buffer.asUint8List());
    return name;
  }

  /// 一张"从整屏截图裁出来的"封面：16:9，大片纸底 + 几行字。
  ///
  /// 关键在**已经是 16:9**——库里存的封面全都是裁过的，
  /// 1.9.53 那条"竖长比 ≤ 0.50"在这里必然不成立，只能靠内容认。
  Future<String> screenshotCover(String name) =>
      writeImage(name, 190, 107, (c) {
        c.drawRect(
          const Rect.fromLTWH(0, 0, 190, 107),
          Paint()..color = const Color(0xFFF6F1E8),
        );
        // 半张大字标题 + 两行说明，就是"别的页的字压进来"的样子
        for (var i = 0; i < 3; i++) {
          c.drawRect(
            Rect.fromLTWH(8, 20 + i * 22.0, 120 - i * 30.0, 9),
            Paint()..color = const Color(0xFF2A2622),
          );
        }
      });

  /// 一张横向的菜照：整屏渐变，没有干净色带。
  Future<String> photoCover(String name) => writeImage(name, 190, 107, (c) {
    c.drawRect(
      const Rect.fromLTWH(0, 0, 190, 107),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(190, 107),
          [const Color(0xFF6B3A1E), const Color(0xFFE8C79A)],
        ),
    );
  });

  RecipeRow add(String name, String? cover) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: cover,
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  group('已裁封面的判据', () {
    /// 造一张 [w]×[h] 的采样图。
    Uint8List build(
      int w,
      int h,
      void Function(Uint8List px, int w, int h) paint,
    ) {
      final px = Uint8List(w * h * 4);
      for (var i = 3; i < px.length; i += 4) {
        px[i] = 255;
      }
      paint(px, w, h);
      return px;
    }

    void fillRect(
      Uint8List px,
      int w,
      int x0,
      int y0,
      int rw,
      int rh,
      int r,
      int g,
      int b,
    ) {
      for (var y = y0; y < y0 + rh; y++) {
        for (var x = x0; x < x0 + rw; x++) {
          final i = (y * w + x) * 4;
          px[i] = r;
          px[i + 1] = g;
          px[i + 2] = b;
        }
      }
    }

    test('纸底 + 几行字：认成"截图裁的"', () {
      final px = build(64, 36, (p, w, h) {
        fillRect(p, w, 0, 0, 64, 36, 246, 241, 232);
        for (var i = 0; i < 3; i++) {
          fillRect(p, w, 4, 6 + i * 8, 40 - i * 8, 3, 42, 38, 34);
        }
      });
      final g = guessCoverPatch(px, width: 64, height: 36)!;
      expect(g.lightRatio, greaterThan(0.8));
      expect(g.likely, isTrue);
    });

    test('面条照片那种暖色：不认', () {
      final px = build(64, 36, (p, w, h) {
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final v = 120 + ((x * 7 + y * 13) % 90);
            final i = (y * w + x) * 4;
            p[i] = v;
            p[i + 1] = (v * 0.75).round();
            p[i + 2] = (v * 0.45).round();
          }
        }
      });
      expect(guessCoverPatch(px, width: 64, height: 36)!.likely, isFalse);
    });

    test('白瓷盘那种浅但带噪点：不够平，也不认', () {
      final px = build(64, 36, (p, w, h) {
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            // 220~250 的亮度，但每像素都带一点颗粒（照片的传感器噪声）
            final v = 220 + ((x * 5) % 20) + ((x * 37 + y * 91) % 9) - 4;
            fillRect(p, w, x, y, 1, 1, v, v, v);
          }
        }
      });
      final g = guessCoverPatch(px, width: 64, height: 36)!;
      expect(g.lightRatio, greaterThan(0.3), reason: '亮是真的亮');
      expect(g.flatRatio, lessThan(kCoverPaperFlat), reason: '但不像纸底那样一片死平');
      expect(g.likely, isFalse);
    });

    test('尺寸太小直接放过', () {
      expect(
        guessCoverPatch(Uint8List(4 * 4 * 4), width: 4, height: 4),
        isNull,
      );
    });
  });

  group('真扫描', () {
    test('截图裁出来的封面进名单，照片的、没封面的都不进', () async {
      add('a番茄牛腩汤', await screenshotCover('shot.jpg'));
      add('b可乐鸡翅', await photoCover('food.jpg'));
      add('c没有封面的菜', null);

      final r = await scanScreenshotCovers();

      expect(r.checked, 2, reason: '只数有封面的');
      expect(r.suspects.map((e) => e.name).toList(), ['a番茄牛腩汤']);
    });

    test('进度回调最后停在 (n, n)', () async {
      add('b可乐鸡翅', await photoCover('food2.jpg'));
      add('d红烧排骨', await photoCover('food3.jpg'));

      final seen = <String>[];
      await scanScreenshotCovers(
        onProgress: (done, total) => seen.add('$done/$total'),
      );

      expect(seen.first, '0/2');
      expect(seen.last, '2/2');
    });

    test('一张封面都没有：0 张，名单空的', () async {
      add('c没有封面的菜', null);

      final r = await scanScreenshotCovers();

      expect(r.checked, 0);
      expect(r.suspects, isEmpty);
    });
  });

  group('页面', () {
    /// 建页 + 用注入的结果把扫描"点亮"。
    ///
    /// 假时钟下 Future.value 会在第一帧后的微任务里完成，pump 两次就到最终态；
    /// 不用 pumpAndSettle——扫描期间是无限循环的进度圈，settle 不下来。
    Future<void> pumpPage(WidgetTester tester, CoverScanResult result) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CoverCheckPage(scanner: ({onProgress}) async => result),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('有可疑的：列出菜名 + 一枚「换一张」，并说明为什么', (tester) async {
      final r = add('a番茄牛腩汤', 'shot.jpg');

      await pumpPage(tester, CoverScanResult(checked: 3, suspects: [r]));

      expect(find.text('a番茄牛腩汤'), findsOneWidget);
      expect(find.text('换一张'), findsOneWidget);
      // ⚠️ 规格变更（1.9.124 批二 U11）：头部说明从两段四行收成一句两行。
      // 原来第一段「这几张封面看着是手机截图。」第二段讲 16:9 裁切与状态栏，
      // 三行在解释成因、只有最后半句讲怎么做。现在合成一句：几张 + 为什么 + 点哪。
      expect(find.textContaining('张封面是整屏截图'), findsOneWidget);
      // ⚠️ 规格变更（1.9.126 · U20r）：页尾补了一张「什么样的封面会被挑出来」，
      // 第三条判据里也出现了「16:9」，所以这一句从 1 处变成 2 处。
      // 头部的说明仍然是那一句（下面第一行断言），新增的是规则卡。
      expect(find.textContaining('16:9'), findsNWidgets(2));
      expect(find.text('什么样的封面会被挑出来'), findsOneWidget);
      expect(find.textContaining('换一张'), findsWidgets);
    });

    // 1.9.126 · U21b：这条批量出口原来是挂在说明底下的一行橙色裸字，
    // 没有下划线也没有箭头，AppTextButton 的行内内距还让它比正文右移一截，
    // 位置又夹在"凭什么挑出来"和名单之间把那一句读断了。现在挪到页尾，
    // 做成一行整块可点的卡：箭头 + 副标题写清后果。
    testWidgets('「都不用图」是页尾一行可点的卡，不再挂在说明底下', (tester) async {
      final r = add('a番茄牛腩汤', 'shot.jpg');

      await pumpPage(tester, CoverScanResult(checked: 1, suspects: [r]));

      // 还是文字按钮就说明挪回去了一半。
      expect(
        find.ancestor(
          of: find.text('都不用图，换成色卡'),
          matching: find.byType(AppTextButton),
        ),
        findsNothing,
      );

      final row = find.byKey(const ValueKey('drop-all-covers'));
      expect(row, findsOneWidget);
      // 副标题把后果和数量写上，不然这一行只说"换成色卡"，看不出是清空。
      expect(find.text('清掉这 1 张，回落到菜名首字的色卡'), findsOneWidget);
      // 排在名单和规则卡之后：既离开说明那一句，也离行尾的「换一张」够远。
      expect(
        tester.getTopLeft(row).dy,
        greaterThan(tester.getTopLeft(find.text('换一张')).dy),
      );
      expect(
        tester.getTopLeft(row).dy,
        greaterThan(tester.getTopLeft(find.text('什么样的封面会被挑出来')).dy),
      );
    });

    testWidgets('没有可疑的：检查过几张要说清楚', (tester) async {
      await pumpPage(tester, const CoverScanResult(checked: 5, suspects: []));
      expect(find.text('封面都挺像照片'), findsOneWidget);
      expect(find.text('看过的 5 张里没有一张像截图'), findsOneWidget);
      expect(find.text('换一张'), findsNothing);
    });

    testWidgets('一张封面都没有：跑完直接空态，不卡在进度上', (tester) async {
      await pumpPage(tester, const CoverScanResult(checked: 0, suspects: []));

      expect(find.text('封面都挺像照片'), findsOneWidget);
      expect(find.text('看过的 0 张里没有一张像截图'), findsOneWidget);
    });
  });
}
