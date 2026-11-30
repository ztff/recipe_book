import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_bars.dart';

/// 四个 tab 根页的顶栏（1.8.98，方案 B2）：
/// 标题必须是 30 号宋体、「开始」这一行必须没有返回键、底色必须实色。
///
/// 这条守卫的意义：以前只有首页是 30，另外三页走 M3E 默认的 22，
/// 而设置页的行标题就是 20——22 只比行标题大 2 号，整页读起来像表格。
void main() {
  Future<void> pumpBar(WidgetTester tester, String title) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(appBar: appTabBar(context, title: title)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('标题是 30 号宋体，和首页同一档', (tester) async {
    await pumpBar(tester, '统计');
    final text = tester.widget<Text>(find.text('统计'));
    expect(text.style?.fontSize, AppType.display);
    expect(text.style?.fontFamily, 'serif');
    expect(text.style?.fontWeight, FontWeight.w600);
  });

  testWidgets('根页顶栏不出现返回键', (tester) async {
    await pumpBar(tester, '设置');
    expect(find.byIcon(Icons.arrow_back), findsNothing);
  });

  testWidgets('320 宽 + 135% 字号：标题不溢出单行栏', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: Builder(
          builder: (context) =>
              Scaffold(appBar: appTabBar(context, title: '我的食谱')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
