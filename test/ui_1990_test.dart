// 1.9.90 = 检查配图页的焦糖配额。
//
// 这一页一屏能同时出现：两列标签（「封面」「第 N 步」）、一列「调整」、
// 右上「完成」。四样全是焦糖时，"要你按的那一个"就没有了——按 1.9.61 定的
// 「焦糖只给要你按的那一个」，这里只该剩「完成」。
//
// 钉四件事：
//   1. 「封面」「第 N 步」是次级墨，不再是焦糖；
//   2. 「调整」「框选」是墨色文字按钮，不是默认焦糖；
//   3. 「完成」保持默认（焦糖），别把唯一的动作也一起压灰；
//   4. 全页焦糖文字动作恰好一个。

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/features/recipes/step_crop_review_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

const _texts = <String>['牛腩冷水下锅焯水，撇掉浮沫', '番茄切块，洋葱切丝'];

/// 1×1 的透明 PNG。缩略图要有真文件才画得出来——`Image.file` 找不到文件时
/// 抛的是图片加载异常，测试里会算进"意外的异常"，不是断言失败。
const _pxPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void _seedImages() {
  final dir = Directory.systemTemp.createTempSync('ui1990_');
  appImageDir = dir;
  for (final name in <String>['a.jpg', 'b.jpg']) {
    File('${dir.path}/$name').writeAsBytesSync(base64Decode(_pxPng));
  }
  addTearDown(() => dir.deleteSync(recursive: true));
}

Future<void> _pump(WidgetTester tester, {List<String?>? crops}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  if (crops != null) _seedImages();

  final cover = <String?>[null];
  // 换一组 crops 必须是新的 State：沿用同一个 key 时 initState 不会重跑，
  // 第二次 pump 读到的还是第一次的 _crops，断言会假绿/假红。
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: StepCropReviewPage(
        key: ValueKey<String>((crops ?? const <String?>[]).join('|')),
        source: File('nonexistent.png'),
        imageWidth: 1080,
        imageHeight: 2400,
        texts: _texts,
        rects: const <Rect?>[null, null],
        crops: crops ?? const <String?>[null, null],
        coverBox: cover,
        coverRect: null,
        onRecrop: (_, __) async => null,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('标签退回次级墨，不再是焦糖', (tester) async {
    await _pump(tester);
    final scheme = buildTheme(Brightness.dark).colorScheme;

    for (final label in <String>['封面', '第 1 步', '第 2 步']) {
      final t = tester.widget<Text>(find.text(label).first);
      expect(t.style?.color, scheme.onSurfaceVariant, reason: label);
      expect(t.style?.color, isNot(scheme.primary), reason: label);
    }
  });

  testWidgets('调整 / 框选用墨色，不再吃默认焦糖', (tester) async {
    await _pump(tester);
    final scheme = buildTheme(Brightness.dark).colorScheme;

    // 无图时按钮文案是「框选」：封面一行 + 两步各一行
    final buttons = tester
        .widgetList<AppTextButton>(find.byType(AppTextButton))
        .toList();
    expect(buttons.length, 4);
    for (final b in buttons) {
      if ((b.child as Text).data == '完成') continue;
      expect(b.color, scheme.onSurface, reason: (b.child as Text).data);
    }
  });

  testWidgets('「完成」仍是唯一的焦糖动作', (tester) async {
    await _pump(tester);
    final scheme = buildTheme(Brightness.dark).colorScheme;

    final buttons = tester
        .widgetList<AppTextButton>(find.byType(AppTextButton))
        .toList();
    final caramel = buttons.where((b) => b.color == null).toList();
    expect(caramel.length, 1);
    expect((caramel.single.child as Text).data, '完成');

    // 有图时那两步的文案变「调整」，封面仍空所以还是「框选」；配额不变
    await _pump(tester, crops: const <String?>['a.jpg', 'b.jpg']);
    final again = tester
        .widgetList<AppTextButton>(find.byType(AppTextButton))
        .toList();
    final labels = again.map((b) => (b.child as Text).data).toList();
    expect(labels.where((s) => s == '调整').length, 2, reason: labels.join('/'));
    expect(labels.where((s) => s == '框选').length, 1, reason: labels.join('/'));
    expect(again.where((b) => b.color == null).length, 1);
    expect(again.where((b) => b.color == scheme.onSurface).length, 3);
  });
}

