import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/about_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.92：关于页两条路径改成「标签一行 + 路径一行」。
///
/// 135% 字号下「数据库：/data/user/0/…」会在 `/` 后面折行，行尾悬一撇，
/// 像路径被截掉了。现在标签自己一层，路径从行首开始，并且每个 `/`
/// 后面跟一个 U+2060 word joiner，只允许在路径内部的空档处折。
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    appImageDir = Directory.systemTemp.createTempSync('ui1992_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  test('noBreakPath 绑住每个斜杠', () {
    final out = noBreakPath('/data/user/0/a/b.db');
    expect(out.contains('/\u2060'), isTrue);
    expect('\u2060'.allMatches(out).length, 5);
    // 去掉 word joiner 之后要和原串一样，不能多吃字符
    expect(out.replaceAll('\u2060', ''), '/data/user/0/a/b.db');
  });

  test('pathSegments 只在斜杠后切，拼回去一字不差', () {
    const path = '/data/user/0/com.yg.recipe_book.test/files/recipe_book.sqlite';
    final segs = pathSegments(path);
    expect(segs, [
      '/',
      'data/',
      'user/',
      '0/',
      'com.yg.recipe_book.test/',
      'files/',
      'recipe_book.sqlite',
    ]);
    expect(segs.join(), path);
    // 没有斜杠的串（Windows 下盘符路径）原样返回，不会切出空串
    expect(pathSegments('C:\\temp\\images'), ['C:\\temp\\images']);
  });

  testWidgets('135% 深色：标签独占一行，路径分段摆出来', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(const MaterialApp(home: AboutSettingsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('数据库'), findsOneWidget);
    expect(find.text('图片目录'), findsOneWidget);
    // 旧的「标签：路径」一行写法不该再出现
    expect(find.textContaining('数据库：'), findsNothing);
    expect(find.textContaining('图片目录：'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
