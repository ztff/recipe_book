// 离屏渲染 1.9.84 首页，用于在没有模拟器 / 出包被网络卡住时先看版面。
//
// 跑法：flutter test tool\preview\render_1984.dart
// 说明：这里用的是真 widget 树（真主题、真分流、真排版），只是字体来自系统
// （微软雅黑），不是设备上的 Roboto 回退，字宽会有一点点差。

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

void main() {
  testWidgets('render home 1.9.84', (tester) async {
    // 字体：把系统的微软雅黑挂到 Roboto 这个族上，测试环境默认是 Ahem（方块字）。
    final ttc = File(r'C:\Windows\Fonts\msyh.ttc').readAsBytesSync();
    for (final family in ['Roboto', 'Noto Sans SC']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(ttc.buffer)));
      await loader.load();
    }

    appImageDir = Directory.systemTemp.createTempSync('preview1984');
    final db = AppDb.memory();
    app.appDb = db;
    appSettings.value = const AppSettings(defaultSort: 'name');
    addTearDown(db.close);

    const seed = [
      ('葱油拌面', '汤羹', 25),
      ('番茄牛腩汤', '汤羹', 90),
      ('可乐鸡翅', '家常', 40),
      ('蒜蓉西兰花', '粤', 15),
      ('麻婆豆腐', '川', 20),
      ('红烧排骨', '家常', 70),
      ('清蒸鲈鱼', '粤', 30),
      ('紫菜蛋花汤', '汤羹', 10),
    ];
    for (final (name, cuisine, minutes) in seed) {
      db.saveRecipe(
        RecipeDraft(
          name: name,
          cuisine: cuisine,
          minutes: minutes,
          ingredients: [DraftIngredient(name: '盐')],
          steps: [DraftStep(text: '随便做')],
        ),
        '',
      );
    }
    // 让「今天」卡有得推：做过的菜才会被选中。
    final first = db.queryRecipes().first;
    db.markCooked(first.id, 5, null);

    tester.view.physicalSize = const Size(412 * 3, 915 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.dark),
          home: const RecipeListPage(),
        ),
      ),
    );
    // 搜索框有光标动画，pumpAndSettle 永远settle不了：按固定节奏推几帧。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = File(r'D:\Documents\DoubaoWork\sp\我的食谱-1.9.84-首页离屏.png');
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
    // ignore: avoid_print
    print('wrote ${out.path} ${out.lengthSync()}');
  });
}
