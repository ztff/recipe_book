import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_sections.dart';
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.87：步骤的排版单独调。
///
/// 1.9.82 起步骤正文只是跟着 `bodyHeight 1.55` 走，编号那边另写了
/// `fontSize 11.5 + height 1.55`。两个行盒（23.25 与 17.8）相差 5 像素多，
/// `crossAxisAlignment.start` 只对齐盒子顶边，结果数字看着浮在段落上沿，
/// 像段首的脚注。这一版只改三件事，别的都不碰：
///
/// 1. 编号行盒按正文行盒反算，两者等高、基线差 < 2px；
/// 2. 步骤正文单独一档行高 `stepHeight 1.62`，`bodyHeight` 保持 1.55
///    （用料表、说明段不受影响）；
/// 3. 编号从 11.5 抬到 13——它是要被读的（数到第几步），低于小字地板不行。
void main() {
  RecipeDetail detail(List<String> steps) {
    final now = DateTime(2026, 12, 4);
    return RecipeDetail(
      recipe: RecipeRow(
        id: 1,
        name: '葱油拌面',
        searchKey: 'congyoubanmian',
        cuisine: '江浙',
        taste: '咸鲜',
        difficulty: 1,
        minutes: 20,
        servings: 2,
        tagsText: '',
        cookCount: 0,
        createdAt: now,
        updatedAt: now,
      ),
      ingredients: const [],
      steps: [
        for (var i = 0; i < steps.length; i++)
          StepRow(id: i + 1, recipeId: 1, position: i, text: steps[i]),
      ],
      logs: const [],
    );
  }

  Widget host(Widget child) => MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.all(24), child: child),
          ),
        ),
      );

  Future<void> pumpSteps(WidgetTester tester, List<String> steps) async {
    tester.view.physicalSize = const Size(392, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final d = detail(steps);
    await tester.pumpWidget(
      host(Builder(builder: (context) => Column(children: stepTiles(context, d)))),
    );
    await tester.pump();
  }

  group('编号与正文对齐', () {
    testWidgets('编号行盒和正文首行等高，不再各写 1.55', (tester) async {
      await pumpSteps(tester, ['小葱切段，冷油下锅。', '小火熬到焦黄。']);

      final bodyBox = tester.getSize(find.text('小葱切段，冷油下锅。'));
      final numBox = tester.getSize(find.text('1'));
      expect(numBox.height, closeTo(bodyBox.height, 0.01));
      expect(
        bodyBox.height,
        greaterThan(AppType.body * AppType.bodyHeight),
        reason: '步骤正文要比旧的 1.55 行盒（23.25）更高',
      );
      expect(
        numBox.height,
        greaterThan(AppType.label * AppType.bodyHeight),
        reason: '编号行盒必须反算成正文行盒，否则数字浮在段落上沿（旧值 17.8）',
      );
    });

    testWidgets('编号与正文首行基线相差不到 2px', (tester) async {
      await pumpSteps(tester, ['小葱切段，冷油下锅。', '小火熬到焦黄。']);

      // 直接问样式算基线：行盒等高之后，字小的一侧基线只会差零点几像素。
      double baselineIn(TextStyle style, String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        return painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      }

      final numStyle = tester.widget<Text>(find.text('1')).style!;
      final bodyStyle =
          tester.widget<Text>(find.text('小葱切段，冷油下锅。')).style!;
      expect(
        baselineIn(numStyle, '1'),
        closeTo(baselineIn(bodyStyle, '葱'), 2.0),
      );
    });

    testWidgets('编号字号抬到 13，不再用 11.5', (tester) async {
      await pumpSteps(tester, ['小葱切段，冷油下锅。']);
      final style = tester.widget<Text>(find.text('1')).style!;
      expect(style.fontSize, AppType.caption);
      expect(style.fontSize, greaterThanOrEqualTo(13));
    });
  });

  group('行高只给步骤，不外溢', () {
    testWidgets('步骤正文用 stepHeight，bodyHeight 保持 1.55', (tester) async {
      await pumpSteps(tester, ['小葱切段，冷油下锅。']);
      final style = tester.widget<Text>(find.text('小葱切段，冷油下锅。')).style!;
      expect(style.height, AppType.stepHeight);
      expect(style.fontSize, AppType.body);
      expect(AppType.bodyHeight, 1.55);
      expect(
        AppType.stepHeight,
        greaterThan(AppType.bodyHeight),
        reason: '步骤是连续动作句，要比普通正文松一档',
      );
    });

    testWidgets('段间距仍是 20（这一步没动它）', (tester) async {
      await pumpSteps(tester, ['小葱切段。', '小火熬到焦黄。', '面煮好拌开。']);
      expect(
        find.byWidgetPredicate(
          (w) => w is Padding && w.padding == const EdgeInsets.only(bottom: 20),
        ),
        findsNWidgets(3),
      );
    });
  });

  group('步骤不折叠', () {
    testWidgets('短步骤直接全文显示，没有折叠入口', (tester) async {
      await pumpSteps(tester, ['小葱切段，冷油下锅，小火慢慢熬。']);
      expect(find.text('展开全文'), findsNothing);
      final t = tester.widget<Text>(find.text('小葱切段，冷油下锅，小火慢慢熬。'));
      expect(t.maxLines, isNull);
      expect(t.overflow, isNull);
    });

    testWidgets('超过四行的长步骤也默认展开，不截断、没有「展开全文」', (tester) async {
      // Ahem 字体每字符一个方块（宽 = 字号 15），392-48 宽约 22 字一行，
      // 100 字必然超过四行。
      final long = '葱' * 100;
      await pumpSteps(tester, [long]);
      final t = tester.widget<Text>(find.text(long));
      expect(t.maxLines, isNull, reason: '不再按 4 行截断');
      expect(t.overflow, isNull, reason: '不出现省略号');
      expect(find.text('展开全文'), findsNothing);
      expect(find.text('收起'), findsNothing);
      // 全文渲染后的高度要明显超过旧的 4 行盒。
      final box = tester.getSize(find.text(long));
      expect(box.height, greaterThan(AppType.body * AppType.stepHeight * 4));
    });
  });
}

