import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/settings/cover_check_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.74：设置子页的两处。
///
/// 1. 「备份到 Download」的副标题塞了两句，135% 下第一句自己就折成两行，
///    第二句（备份文件在哪儿）被 M3E 的 maxLines:2 整条吃掉——屏幕上只剩
///    「上次 …，每 7 天 / 自动一次」。副标题缩成一行，文件那句挪到卡片下面。
/// 2. 封面体检的"没事"空态原来贴顶（top: 48），一屏八成是空的，还用了
///    11.5 号 + 0.7 透明度那种"几乎读不出来"的灰。改成居中的空态，
///    两行文字 15 / 13 不透明。
void main() {
  late AppDb db;

  setUpAll(() async {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1974_');
    await ensureSeed(db);
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('备份那一行的副标题只剩一句，文件数挪到卡片下面', (tester) async {
    await pump(tester, const DataSettingsPage());

    // 副标题本身不再提文件路径（还没备份过时是「还没备份过」）
    final subtitle = tester
        .widgetList<Text>(find.byType(Text))
        .where(
          (t) =>
              (t.data ?? '').startsWith('上次 ') || (t.data ?? '') == '还没备份过',
        )
        .toList();
    expect(subtitle, isNotEmpty);
    expect(
      subtitle.first.data!.contains('recipe_book_backup'),
      isFalse,
      reason: '副标题里塞了两句，135% 下第二句会被 maxLines:2 吃掉',
    );

    // 文件那句在卡片下面，整幅宽、不设 maxLines
    final note = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').contains('recipe_book_backup'))
        .toList();
    expect(note, isNotEmpty, reason: '文件数那句不能凭空消失');
    expect(note.first.maxLines, isNull);
  });

  testWidgets('封面体检的空态：15 / 13 两档，不带透明度，位置在中段', (tester) async {
    await pump(
      tester,
      CoverCheckPage(
        scanner: ({onProgress}) async => const CoverScanResult(
          suspects: [],
          checked: 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('封面都挺像照片'));
    expect(title.style?.fontSize, 15);

    final line = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => (t.data ?? '').contains('张里没有一张像截图'));
    expect(line.style?.fontSize, 13);
    expect(
      line.style!.color!.a,
      1.0,
      reason: '这里原来乘了 0.7 透明度，135% 下几乎读不出来',
    );

    // 不再是贴顶的那一小块：整块起在顶栏下面，首屏上半区。
    //
    // 1.9.127（B6）：这一屏从"纯居中的死页"改成了有出口的页面——勾环块起在
    // 40 的呼吸处，下面接判据卡和「重新检查一遍」。所以位置断言从"屏高
    // 0.35–0.7 的中段"改成"首屏上半区"，并把新补的两件东西钉住。
    final center = tester.getCenter(find.text('封面都挺像照片'));
    final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(center.dy / screen, lessThan(0.35));
    expect(center.dy, greaterThan(56), reason: '顶栏下面要留出 40 的呼吸，不能贴着');

    // 新的两件东西：判据卡说清"凭什么说它没问题"，出口让用户能再查一次。
    expect(find.text('什么样的封面会被挑出来'), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-check-again')), findsOneWidget);
  });

  testWidgets('这两页都没有 11.5 号以下的字', (tester) async {
    await pump(tester, const DataSettingsPage());
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final size = t.style?.fontSize;
      if (size != null && size < 13) {
        fail('「${t.data ?? '?'}」是 $size 号，字号表里小字底板是 13');
      }
    }
  });
}
