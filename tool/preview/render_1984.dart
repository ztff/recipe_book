// 离屏渲染 1.9.84 首页，用来在没有模拟器 / 出包被网络卡住时先看版面。
//
// 跑法（深浅各一次）：
//   $env:PREVIEW_THEME='dark';  $env:PREVIEW_OUT='preview-output\暗色.png'
//   $env:PREVIEW_THEME='light'; $env:PREVIEW_OUT='preview-output\浅色.png'
//   flutter test tool\preview\render_1984.dart
//
// 说明：这里用的是真 widget 树（真主题、真分流、真排版），只是字体来自系统
// （微软雅黑），不是设备上的 Roboto 回退，字宽会有一点点差。

import 'dart:io';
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

const _coverSrc = r'toolchains/preview';

void main() {
  testWidgets('render home 1.9.84', (tester) async {
    final env = Platform.environment;
    final light = env['PREVIEW_THEME'] == 'light';
    final outPath = env['PREVIEW_OUT'] ??
        r'preview-output/我的食谱-1.9.84-首页离屏.png';

    // 字体：把系统的微软雅黑挂到 Roboto 这个族上，测试环境默认是 Ahem（方块字）。
    final ttc = File(r'C:\Windows\Fonts\msyh.ttc').readAsBytesSync();
    for (final family in ['Roboto', 'Noto Sans SC']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(ttc.buffer)));
      await loader.load();
    }

    appImageDir = Directory.systemTemp.createTempSync('preview1984');
    // 两张真封面：一道当"有图对照"，其余照旧没图，色卡就落在两者之间。
    final covers = <String, String>{};
    const coverFiles = {
      '葱油拌面': 'cover-noodle.jpg',
      '可乐鸡翅': 'cover-wings.jpg',
    };
    for (final e in coverFiles.entries) {
      final src = File('$_coverSrc\\${e.value}');
      if (src.existsSync()) {
        final name = '${e.key}.jpg';
        src.copySync('${appImageDir.path}\\$name');
        covers[e.key] = name;
      }
    }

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
          imagePath: covers[name],
          ingredients: [DraftIngredient(name: '盐')],
          steps: [DraftStep(text: '随便做')],
        ),
        '',
      );
    }
    // 让「今天」卡有得推：做过的菜才会被选中。
    final first = db.queryRecipes().first;
    db.markCooked(first.id, 5, null);

    final h = double.tryParse(env['PREVIEW_HEIGHT'] ?? '') ?? 915;
    tester.view.physicalSize = Size(412 * 3, h * 3);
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
          theme: buildTheme(light ? Brightness.light : Brightness.dark),
          home: const RecipeListPage(),
        ),
      ),
    );
    // ignore: avoid_print
    print('covers=${covers.length} ${covers.values}');
    // 搜索框有光标动画，pumpAndSettle 永远 settle 不了：按固定节奏推几帧。
    await tester.pump();
    // 图片解码是异步的：precacheImage 在 flutter_test 里会挂在帧回调上，
    // 改成"手动解一遍 + runAsync 放行事件循环"，再推几帧让 Image.file 拿到结果。
    await tester.runAsync(() async {
      for (final name in covers.values) {
        final raw = await File(imageFullPath(name)).readAsBytes();
        final codec = await ui.instantiateImageCodec(raw);
        await codec.getNextFrame();
      }
    });
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
    }
    // 想让「有图的卡 + 色卡」同框时，往下滚一点再截。
    final scroll = double.tryParse(env['PREVIEW_SCROLL'] ?? '') ?? 0;
    if (scroll != 0) {
      await tester.drag(
        find.byType(CustomScrollView),
        Offset(0, -scroll),
      );
    }
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 400));

    // 调试：把色块和标签的真实位置打出来（判断标签有没有掉出色块）。
    for (final e in find
        .byKey(const ValueKey<String>('placeholder-cover'))
        .evaluate()) {
      // ignore: avoid_print
      print('cover ${tester.getRect(find.byWidget(e.widget))}');
    }
    for (final e in find.text('还没拍照片').evaluate()) {
      // ignore: avoid_print
      print('label ${tester.getRect(find.byWidget(e.widget))}');
    }

    final boundary = key.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = File(outPath);
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
    // ignore: avoid_print
    print('wrote ${out.path} ${out.lengthSync()}');
  });
}
