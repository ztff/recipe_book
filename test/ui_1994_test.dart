// 1.9.94 = 「无图」的步骤除了「框选」还要能「补一张」。
//
// 背景：这页以前只给「框选」，点进去用的还是同一张长截图。长截图里本来就没有
// 某一步的图时（纯文字食谱、只截到封面），框十次也是白框——提示语等于承诺了
// 一个做不到的动作（1.9.93 那句「想补哪一步就点「框选」」就是这么来的）。
//
// 钉四件事：
//   1. 无图的步骤出两颗：「框选」（墨）+「补一张」（次级墨）；
//   2. 已经有的图只出「调整」，不许再劝人补；
//   3. 点「补一张」拿到文件名后，这一格立刻变图、按钮收成一颗；
//   4. 提示语按"能不能补"分岔，不让旧话留在能补的那条路上。

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/features/recipes/step_crop_review_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

const _texts = <String>['牛腩冷水下锅焯水，撇掉浮沫', '番茄切块，洋葱切丝'];

/// 1×1 的透明 PNG。缩略图要有真文件才画得出来，否则 `Image.file` 抛的是
/// 图片加载异常，测试里会算成"意外的异常"而不是断言失败。
const _pxPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Directory _seed() {
  final dir = Directory.systemTemp.createTempSync('ui1994_');
  appImageDir = dir;
  for (final name in <String>['cover.jpg', 'a.jpg', 'picked.jpg']) {
    File('${dir.path}/$name').writeAsBytesSync(base64Decode(_pxPng));
  }
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

/// 起页面。`pick` 为 null 时不传 `onPickStepImage`，用来验"老调用方"的样子。
Future<void> _pump(
  WidgetTester tester, {
  required List<String?> crops,
  required List<String?> cover,
  Future<String?> Function()? pick,
  bool scale135 = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  if (scale135) {
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: StepCropReviewPage(
        key: ValueKey<String>(
          crops.join('|') + '#' + (pick == null ? 'nopick' : 'pick'),
        ),
        source: File('nonexistent.png'),
        imageWidth: 1080,
        imageHeight: 2400,
        texts: _texts,
        rects: const <Rect?>[null, null],
        crops: crops,
        coverBox: cover,
        coverRect: null,
        onRecrop: (_, __) async => null,
        onPickStepImage: pick,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('无图的步骤：框选 + 补一张，两颗都在', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>[null, null],
      cover: <String?>['cover.jpg'],
      pick: () async => 'picked.jpg',
    );

    // 封面有图 → 只有「调整」；两步都没图 → 各一颗「框选」+ 一颗「补一张」
    expect(find.text('补一张'), findsNWidgets(2));
    expect(find.text('框选'), findsNWidgets(2));
    expect(find.text('调整'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('补一张是次级墨，框选才是墨', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>[null, null],
      cover: <String?>['cover.jpg'],
      pick: () async => 'picked.jpg',
    );
    final scheme = buildTheme(Brightness.dark).colorScheme;
    final buttons = tester
        .widgetList<AppTextButton>(find.byType(AppTextButton))
        .toList();
    for (final b in buttons) {
      final label = (b.child as Text).data;
      if (label == '补一张') {
        // 配套动作，不许跟主动作抢焦糖，也不许和「框选」同色
        expect(b.color, scheme.onSurfaceVariant, reason: label);
      } else if (label == '框选') {
        expect(b.color, scheme.onSurface, reason: label);
      }
    }
    // 别把补一张写成默认焦糖
    expect(
      buttons
          .where((b) => (b.child as Text).data == '补一张')
          .any((b) => b.color == scheme.primary),
      isFalse,
    );
  });

  testWidgets('点补一张：这一格变成图，按钮收成一颗', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>[null, null],
      cover: <String?>['cover.jpg'],
      pick: () async => 'picked.jpg',
    );
    expect(find.text('补一张'), findsNWidgets(2));

    await tester.tap(find.text('补一张').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 第 1 步补上了，只剩第 2 步还有这颗
    expect(find.text('补一张'), findsOneWidget);
    expect(find.text('框选'), findsOneWidget);
    expect(find.text('调整'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('已经有图的步骤不出补一张', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>['a.jpg', null],
      cover: <String?>['cover.jpg'],
      pick: () async => 'picked.jpg',
    );
    expect(find.text('补一张'), findsOneWidget);
    expect(find.text('调整'), findsNWidgets(2));
  });

  testWidgets('能补的时候提示语说的是补一张', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>[null, null],
      cover: <String?>['cover.jpg'],
      pick: () async => 'picked.jpg',
    );
    expect(find.textContaining('补一张'), findsWidgets);
    expect(find.textContaining('原图里有就「框选」'), findsOneWidget);
  });

  testWidgets('老调用方不传回调时，回到原来的说法', (tester) async {
    _seed();
    await _pump(
      tester,
      crops: const <String?>[null, null],
      cover: <String?>['cover.jpg'],
    );
    expect(find.text('补一张'), findsNothing);
    expect(find.textContaining('想补哪一步就点「框选」'), findsOneWidget);
  });
}
