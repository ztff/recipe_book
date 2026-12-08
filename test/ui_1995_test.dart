// 1.9.95 = 封面卡也能「补一张」。
//
// 1.9.94 只给步骤卡加了这条出口，封面卡在没有可框内容时仍然只有「框选」：
// 只截了步骤那段文字、上面根本没截到成品照的长截图，就是这种情况。
//
// 封面不能像步骤图那样整张塞进去——列表卡是 16:9 的一条，整张照片进去会被裁得
// 莫名其妙。所以它走 pickAndCropCover（选图 → 缩 1400 → 16:9 框 → 存 JPEG）。
//
// 钉五件事：
//   1. 封面没图时两颗：框选（墨）+ 补一张（次级墨）；
//   2. 封面有图时只留「调整」；
//   3. 补完封面变成图，按钮收成一颗，并且通知了 onCoverChanged；
//   4. 用户在裁切页点「不要这张」（回调给空串）时封面保持无图；
//   5. 不传回调的调用方看不到这颗按钮。

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/features/recipes/step_crop_review_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

const _texts = <String>['牛腩冷水下锅焯水，撇掉浮沫', '番茄切块，洋葱切丝'];

const _pxPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void _seed() {
  final dir = Directory.systemTemp.createTempSync('ui1995_');
  appImageDir = dir;
  for (final name in <String>['cover.jpg', 'a.jpg', 'picked.jpg']) {
    File('${dir.path}/$name').writeAsBytesSync(base64Decode(_pxPng));
  }
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
}

Future<List<String?>> _pump(
  WidgetTester tester, {
  required List<String?> cover,
  List<String?> crops = const <String?>[null, null],
  Future<String?> Function()? pickCover,
  String tag = '',
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  tester.platformDispatcher.textScaleFactorTestValue = 1.35;
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

  final changed = <String?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: StepCropReviewPage(
        key: ValueKey<String>(
          tag + cover.join('|') + '#' + (pickCover == null ? 'nopic' : 'pic'),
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
        onPickStepImage: () async => 'picked.jpg',
        onPickCover: pickCover,
        onCoverChanged: changed.add,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return changed;
}

void main() {
  testWidgets('封面没图：框选 + 补一张', (tester) async {
    _seed();
    await _pump(
      tester,
      cover: <String?>[null],
      pickCover: () async => 'picked.jpg',
    );

    // 封面 1 颗 + 两步各 1 颗 = 3 颗「框选」、3 颗「补一张」
    expect(find.text('框选'), findsNWidgets(3));
    expect(find.text('补一张'), findsNWidgets(3));
    expect(find.text('调整'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('封面有图：只留调整，不再劝人补', (tester) async {
    _seed();
    await _pump(tester, cover: <String?>['cover.jpg']);

    expect(find.text('调整'), findsOneWidget);
    // 只剩两步各一颗
    expect(find.text('补一张'), findsNWidgets(2));
    expect(find.text('框选'), findsNWidgets(2));
  });

  testWidgets('补完封面：变成图，按钮收成一颗，通知了调用方', (tester) async {
    _seed();
    final changed = await _pump(
      tester,
      cover: <String?>[null],
      pickCover: () async => 'picked.jpg',
    );
    expect(find.text('补一张'), findsNWidgets(3));

    await tester.tap(find.text('补一张').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('补一张'), findsNWidgets(2));
    expect(find.text('调整'), findsOneWidget);
    expect(find.text('框选'), findsNWidgets(2));
    expect(changed, <String?>['picked.jpg']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('裁切页点不要这张（空串）：封面保持无图', (tester) async {
    _seed();
    final changed = await _pump(
      tester,
      cover: <String?>[null],
      pickCover: () async => '',
    );

    await tester.tap(find.text('补一张').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('补一张'), findsNWidgets(3));
    expect(find.text('框选'), findsNWidgets(3));
    expect(changed, <String?>[null]);
  });

  testWidgets('老调用方不传回调：封面只有框选', (tester) async {
    _seed();
    await _pump(tester, cover: <String?>[null]);

    // 封面那颗是「框选」；「补一张」只剩步骤那两颗，说明封面没多出这颗
    expect(find.text('框选'), findsNWidgets(3));
    expect(find.text('补一张'), findsNWidgets(2));
  });

  testWidgets('补一张是次级墨，框选是墨', (tester) async {
    _seed();
    await _pump(
      tester,
      cover: <String?>[null],
      pickCover: () async => 'picked.jpg',
    );
    final scheme = buildTheme(Brightness.dark).colorScheme;
    final buttons = tester
        .widgetList<AppTextButton>(find.byType(AppTextButton))
        .toList();
    for (final b in buttons) {
      final label = (b.child as Text).data;
      if (label == '补一张') {
        expect(b.color, scheme.onSurfaceVariant, reason: 'cover+steps');
      } else if (label == '框选') {
        expect(b.color, scheme.onSurface, reason: 'cover+steps');
      }
    }
  });
}
