// 1.9.133：做饭时对着看的那一页（菜谱详情 / 浏览页）
// 1. 字阶和编辑页共用 RecipeType，不再各写一套（不再继承 0.25 字距、
//    菜名不再是 headlineSmall 24 / w400）；
// 2. 这一页也持有屏幕常亮（真机日志里熄屏就是因为这页从没要过常亮）；
// 3. 左滑步骤可打勾，步骤标题旁显示进度。

import 'dart:io';

import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/keep_awake.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/recipe_type.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 接住 wakelock_plus 的平台调用（pigeon 用的是私有 codec，走 mock 通道解不出来，
/// 直接换掉它暴露的 @visibleForTesting 平台实例）。
class _FakeWakelock extends WakelockPlusPlatformInterface {
  final calls = <bool>[];

  @override
  Future<void> toggle({required bool enable}) async => calls.add(enable);

  @override
  Future<bool> get enabled async => calls.isNotEmpty && calls.last;
}

void main() {
  late _FakeWakelock fake;

  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    fake = _FakeWakelock();
    wakelockPlusPlatformInstance = fake;
    KeepAwake.resetForTest();
    appSettings.value = const AppSettings();
    appImageDir = Directory.systemTemp.createTempSync('ui_19133_');
    id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '葱油拌面',
        description: '十分钟搞定的夜宵',
        tips: '面条别煮太软',
        cuisine: '江浙',
        taste: '咸鲜',
        ingredients: [DraftIngredient(name: '细面条', qty: 200, unit: '克')],
        steps: [
          DraftStep(text: '小葱切段，葱白葱绿分开。'),
          DraftStep(text: '小火熬葱油。'),
        ],
      ),
      'congyou19133' + DateTime.now().microsecondsSinceEpoch.toString(),
    );
  });

  tearDown(() {
    appSettings.value = const AppSettings();
    KeepAwake.resetForTest();
  });

  Future<void> openDetail(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: RecipeDetailPage(recipeId: id)));
    await tester.pumpAndSettle();
  }

  Future<void> openEdit(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pumpAndSettle();
  }

  TextStyle styleOf(WidgetTester tester, String text) {
    final w = tester.widget<Text>(find.text(text).first);
    final base = DefaultTextStyle.of(tester.element(find.text(text).first)).style;
    return base.merge(w.style);
  }

  void expectSame(TextStyle got, TextStyle want) {
    expect(got.fontSize, want.fontSize);
    expect(got.height, want.height);
    expect(got.fontWeight, want.fontWeight);
    expect(got.letterSpacing, want.letterSpacing);
  }

  group('详情页字阶 = 编辑页字阶（共用 RecipeType）', () {
    testWidgets('菜名 20 / 1.3 / w600 / 字距 0（不再是 headlineSmall 24 / w400）', (tester) async {
      await openDetail(tester);
      final s = styleOf(tester, '葱油拌面');
      expectSame(s, RecipeType.name);
      expect(s.fontSize, 20);
      expect(s.letterSpacing, 0);

      await openEdit(tester);
      final e = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .firstWhere((x) => x.controller.text == '葱油拌面');
      expectSame(e.style, RecipeType.name);
    });

    testWidgets('说明与小贴士 15 / 1.55 / 字距 0', (tester) async {
      await openDetail(tester);
      for (final t in ['十分钟搞定的夜宵', '面条别煮太软']) {
        final s = styleOf(tester, t);
        expectSame(s, RecipeType.prose);
        expect(s.letterSpacing, 0, reason: '以前这里会从 bodyMedium 继承 0.25');
      }
    });

    testWidgets('用料名称与用量 15 / 1.4 / 字距 0，用量与名称同色', (tester) async {
      await openDetail(tester);
      final name = styleOf(tester, '细面条');
      final qty = styleOf(tester, '200 克');
      expectSame(name, RecipeType.ingredient);
      expectSame(qty, RecipeType.ingredient);
      expect(name.letterSpacing, 0);
      expect(qty.letterSpacing, 0);
      expect(qty.color, name.color, reason: '用量不再单独变灰，和编辑页数量框一样是输入色');
    });

    testWidgets('步骤正文 15 / 1.62 / 字距 0', (tester) async {
      await openDetail(tester);
      final s = styleOf(tester, '小葱切段，葱白葱绿分开。');
      expectSame(s, RecipeType.step);
      expect(s.height, AppType.stepHeight);
      expect(s.letterSpacing, 0);
    });

    testWidgets('小节标题：浏览页「食材 / 步骤」与编辑页分区头同档', (tester) async {
      await openDetail(tester);
      final detailTitle = styleOf(tester, '食材');
      expectSame(detailTitle, RecipeType.sectionTitle);

      await openEdit(tester);
      final editTitle = styleOf(tester, '食材');
      expectSame(editTitle, detailTitle);
    });
  });

  group('详情页屏幕常亮', () {
    testWidgets('进来就开常亮；设置关掉立刻关；离开页面还回去', (tester) async {
      await openDetail(tester);
      expect(fake.calls, contains(true), reason: '进菜谱页就该要常亮');

        appSettings.value = appSettings.value.copyWith(keepAwake: false);
      await tester.pump();
      expect(fake.calls.last, false, reason: '设置里关了要立刻生效');

      appSettings.value = appSettings.value.copyWith(keepAwake: true);
      await tester.pump();
      expect(fake.calls.last, true);

        await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(fake.calls, contains(false), reason: '离开详情页要还回常亮');
    });

    testWidgets('详情页上叠了做菜页，做菜页退出不会把常亮一起关掉', (tester) async {
      await openDetail(tester);
      final otherPage = Object();
      KeepAwake.hold(otherPage, on: true);
      await tester.pump();
      fake.calls.clear();

      KeepAwake.release(otherPage);
      await tester.pump();
      expect(fake.calls, isEmpty, reason: '详情页还拿着，不该 disable');

      KeepAwake.release(otherPage);
      KeepAwake.reapply();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(fake.calls, contains(false));
    });
  });

  testWidgets('做饭时左滑步骤：显示进度，再左滑取消', (tester) async {
    await openDetail(tester);
    expect(find.text('1/2'), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsNothing);

    // 1.9.137：打勾手势改成整行左滑。
    await tester.drag(find.text('小葱切段，葱白葱绿分开。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tester.drag(find.text('小火熬葱油。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);

    await tester.drag(find.text('小葱切段，葱白葱绿分开。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });
}