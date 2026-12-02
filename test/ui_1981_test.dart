import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/features/recipes/step_crop_page.dart';
import 'package:recipe_book/features/recipes/step_crop_review_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.81：裁切页第一次进巡检。
///
/// 这页以前没拍过：16:9 的封面源图比视口矮，图贴顶、下面留半屏纯黑，
/// 看着像页面没画完；上面那句说明是 bodySmall（12）27 个字，135% 下折两行、
/// 断在「…四角 / 改框」，还压到 13 的字号地板以下。
void main() {
  // 1×1 png，够解出来，尺寸由构造参数给
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  const guide = '框固定在屏幕上：拖图定位、拖边角改框。';

  test('复核页封面卡那句 26 个字以内（旁边有 84 的缩略图和「调整」）', () {
    const coverHint = '一般是长截图最上面那张成品图。不要就点「调整」删掉。';
    expect(
      coverHint.runes.length,
      lessThanOrEqualTo(26),
      reason: '135% 下这列一行只放得下 9 个字，超过 26 就要折第 4 行被 maxLines 截掉',
    );
  });

  test('裁切页说明一句 20 个字', () {
    expect(
      guide.runes.length,
      lessThanOrEqualTo(20),
      reason: '135% 下 13 号一行约 22 字，两行就会在「改框」中间折断',
    );
  });

  testWidgets('135% 下说明是 13 号一行，16:9 的图在视口里居中', (tester) async {
    final f = File(
      '${Directory.systemTemp.path}/ui1981_${DateTime.now().microsecondsSinceEpoch}.png',
    )..writeAsBytesSync(png);
    addTearDown(() {
      if (f.existsSync()) f.deleteSync();
    });

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: StepCropPage(
          source: f,
          imageWidth: 1600,
          imageHeight: 900,
          initial: null,
          stepIndex: 0,
          stepText: '',
          title: '封面图',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    final label = find.text(guide);
    expect(label, findsOneWidget);
    expect(
      tester.widget<Text>(label).style?.fontSize,
      AppType.caption,
      reason: '12 号在小字地板以下',
    );
    final guideRect = tester.getRect(label);
    expect(
      guideRect.height,
      lessThan(30),
      reason: '说明折行了：${guideRect.height} 高',
    );

    // 图比视口矮：不能贴顶，要落在视口中间
    final img = tester.getRect(find.byType(Image).first);
    final topGap = img.top - guideRect.bottom;
    final bottomGap = tester.getRect(find.text('就这段')).top - img.bottom;
    expect(topGap, greaterThan(40), reason: '图贴着说明放（间距 $topGap），下面就会留半屏黑');
    expect(
      (topGap - bottomGap).abs(),
      lessThan(24),
      reason: '上下留白不均衡：上 $topGap / 下 $bottomGap',
    );
  });

  testWidgets('裁切页与复核页：没有 13 以下的自定字号', (tester) async {
    final f = File(
      '${Directory.systemTemp.path}/ui1981b_${DateTime.now().microsecondsSinceEpoch}.png',
    )..writeAsBytesSync(png);
    addTearDown(() {
      if (f.existsSync()) f.deleteSync();
    });

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    void checkFloor(String page) {
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        final size = t.style?.fontSize;
        // 正文地板 13；11.5 只留给「无图 / 读不到」这种缩略图占位标签
        expect(
          size == null || size >= AppType.caption || size == AppType.label,
          isTrue,
          reason: '$page 里「${t.data}」是 $size 号，既不是正文也不是标签',
        );
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: StepCropPage(
          source: f,
          imageWidth: 1600,
          imageHeight: 900,
          initial: null,
          stepIndex: 0,
          stepText: '',
          title: '封面图',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    checkFloor('裁切页');

    await tester.pumpWidget(
      MaterialApp(
        home: StepCropReviewPage(
          source: f,
          imageWidth: 1600,
          imageHeight: 900,
          texts: const ['先焯水，撇掉浮沫', '小火炖四十分钟'],
          rects: const [null, null],
          crops: const [null, null],
          onRecrop: (_, __) async => null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    checkFloor('复核页');
  });
}

