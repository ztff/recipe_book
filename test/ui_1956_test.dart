import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/cook/step_fit.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.56：烹饪页长步骤的字号阶梯。
///
/// 这一版的验收点只有一个：**计时胶囊得在第一屏**。所以测试分两层，
/// 纯函数钉住"按多长的文字退几档"，页面测试钉住"135% 字号下 237 字的长
/// 步骤，那颗 40:00 的药丸真的能看见，不用滚"。
void main() {
  group('字号阶梯（纯函数）', () {
    test('短步骤保持 28 号', () {
      expect(
        stepFontSizeFor(
          text: '西兰花掰小朵，淡盐水泡十分钟。',
          width: 344,
          height: 690,
          textScale: 1.0,
          reservedHeight: kStepPaddingReserve + kStepTimerReserve,
        ),
        28,
      );
    });

    test('步骤越长，字号越小', () {
      final sizes = <double>[];
      for (final len in [20, 120, 240, 400]) {
        sizes.add(stepFontSizeFor(
          text: '水' * len,
          width: 344,
          height: 690,
          textScale: 1.0,
          reservedHeight: kStepPaddingReserve + kStepTimerReserve,
        ));
      }
      // 严格不增，且长到 400 字时一定已经退过档
      for (var i = 1; i < sizes.length; i++) {
        expect(sizes[i], lessThanOrEqualTo(sizes[i - 1]),
            reason: '字数变多不该涨字号：$sizes');
      }
      expect(sizes.last, lessThan(28));
    });

    test('字号调到 135% 时更早退档', () {
      final text = '水' * 200;
      final normal = stepFontSizeFor(
        text: text,
        width: 344,
        height: 690,
        textScale: 1.0,
        reservedHeight: kStepPaddingReserve + kStepTimerReserve,
      );
      final large = stepFontSizeFor(
        text: text,
        width: 344,
        height: 690,
        textScale: 1.35,
        reservedHeight: kStepPaddingReserve + kStepTimerReserve,
      );
      expect(large, lessThanOrEqualTo(normal),
          reason: '用户把字号调大，这里不能反而选更大的字');
    });

    test('留了计时胶囊的高度，字号只会更小或相等', () {
      final text = '水' * 160;
      final withoutPill = stepFontSizeFor(
        text: text,
        width: 344,
        height: 690,
        textScale: 1.0,
        reservedHeight: kStepPaddingReserve,
      );
      final withPill = stepFontSizeFor(
        text: text,
        width: 344,
        height: 690,
        textScale: 1.0,
        reservedHeight: kStepPaddingReserve + kStepTimerReserve,
      );
      expect(withPill, lessThanOrEqualTo(withoutPill));
    });

    test('退到最小一档还排不下就停在最小档（交给滚动）', () {
      expect(
        stepFontSizeFor(
          text: '水' * 4000,
          width: 344,
          height: 690,
          textScale: 1.35,
          reservedHeight: kStepPaddingReserve + kStepTimerReserve,
        ),
        kStepFontLadder.last,
      );
    });

    test('行数估算：中文按一字一方', () {
      // 100 字、宽 400、25 号：一行 16 字，共 7 行
      expect(
        estimateStepLines(text: '水' * 100, width: 400, fontSize: 25),
        7,
      );
      expect(estimateStepLines(text: '', width: 400, fontSize: 25), 0);
    });

    test('行数估算：手动换行、行首空格不白占一行', () {
      expect(
        estimateStepLines(text: '第一行\n第二行', width: 400, fontSize: 25),
        2,
      );
      // 换行后接空格，不该因为空格排出一整行空白
      expect(
        estimateStepLines(text: '第一行\n  第二行', width: 400, fontSize: 25),
        2,
      );
    });

    test('配图预留不超过可用高度的 45%', () {
      expect(stepImageReserve(width: 344, height: 690), lessThanOrEqualTo(690 * 0.45 + 20));
      // 矮屏上也要留得住正文
      expect(stepImageReserve(width: 344, height: 300), lessThanOrEqualTo(300 * 0.45 + 20));
    });
  });

  group('烹饪页（真页面）', () {
    // appDb 是 late final，一个进程里只能赋一次值
    late AppDb db;
    setUpAll(() {
      db = AppDb.memory();
      app.appDb = db;
    });
    setUp(() => db.wipeAll());

    testWidgets('135% 字号 + 237 字长步骤，计时胶囊仍在第一屏', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final id = db.saveRecipe(
        RecipeDraft(
          name: '红烧排骨',
          ingredients: [DraftIngredient(name: '猪肋排', qty: 700, unit: '克')],
          steps: [
            DraftStep(text: '水' * 237, timerSeconds: 2400),
            DraftStep(text: '收汁要亮。'),
          ],
        ),
        'hspaigu',
      );
      final detail = db.detail(id)!;

      await tester.pumpWidget(MaterialApp(
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: CookModePage(detail: detail),
      ));
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);

      // 滚动区高度 = 屏幕高度减去顶栏/进度条/底栏，胶囊底线必须落在它里面
      final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final pill = tester.getRect(find.text('40:00'));
      expect(pill.bottom, lessThanOrEqualTo(screen),
          reason: '135% 字号下计时胶囊不能掉到屏幕外');
      expect(find.text('开始计时'), findsOneWidget);

      // 字号确实退过档，而不是原样 28 号
      final body = tester.widget<Text>(find.text('水' * 237));
      expect(body.style!.fontSize, lessThan(28));
    });

    testWidgets('短步骤在 100% 字号下仍是 28 号', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final id = db.saveRecipe(
        RecipeDraft(
          name: '蒜蓉西兰花',
          ingredients: [DraftIngredient(name: '西兰花', qty: 1, unit: '颗')],
          steps: [DraftStep(text: '焯水后过冰水，颜色才脆绿。', timerSeconds: 90)],
        ),
        'suanrong',
      );
      final detail = db.detail(id)!;

      await tester.pumpWidget(MaterialApp(home: CookModePage(detail: detail)));
      await tester.pump();
      await tester.pump();

      final body = tester.widget<Text>(find.text('焯水后过冰水，颜色才脆绿。'));
      expect(body.style!.fontSize, 28);
    });
  });
}
