import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/swipe_actions.dart';

/// 左滑操作的三条硬行为（1.8.94）：
/// 1. 往左划够远才露出、松手吸附；
/// 2. 露出来的那一块整块可点，点完要收起；
/// 3. 开着的时候点卡片本体只收起，不能顺带进详情页。
void main() {
  int tapped = 0;
  int cardTaps = 0;

  Future<void> pump(WidgetTester tester) async {
    tapped = 0;
    cardTaps = 0;
    appSettings.value = const AppSettings();
    await tester.pumpWidget(
      Theme(
        data: buildTheme(Brightness.light),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 320,
              height: 200,
              child: SwipeActions(
                actionWidth: 96,
                action: const SwipeActionButton(
                  icon: Icons.local_fire_department_outlined,
                  label: '开始做',
                ),
                onAction: () => tapped++,
                child: GestureDetector(
                  onTap: () => cardTaps++,
                  child: const SizedBox.expand(
                    child: ColoredBox(color: Color(0xFFFFFFFF)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 卡片本体当前的横向位移。
  double offsetOf(WidgetTester tester) {
    final t = tester.widget<Transform>(
      find.byKey(const ValueKey('swipe-foreground')),
    );
    return t.transform.getTranslation().x;
  }

  testWidgets('划不够一半会弹回去', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(SwipeActions), const Offset(-30, 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester), 0);
  });

  testWidgets('划够一半吸附到全开，点露出的那块触发回调并收起', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(SwipeActions), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester), -96);

    await tester.tap(find.text('开始做'));
    await tester.pumpAndSettle();
    expect(tapped, 1);
    expect(offsetOf(tester), 0);
  });

  testWidgets('开着时点卡片只收起，不会误触卡片自己的 onTap', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(SwipeActions), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester), -96);

    await tester.tap(find.byType(SwipeActions), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(cardTaps, 0);
    expect(offsetOf(tester), 0);
  });

  testWidgets('合上时点卡片照常进详情', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(SwipeActions));
    await tester.pumpAndSettle();
    expect(cardTaps, 1);
  });
}
