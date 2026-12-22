// 1.9.127 · C 组三条：危险红、空态虚线框、禁用滑块说原因。
//
// 这一组和前两条不一样，它们不是"画错了"，是"画对了但规矩没写下来"——
// 下一轮谁改到这里，没人知道那条红为什么只许出现在这几处。
// 所以这里的断言以"口径"为主，视觉为辅。
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';

double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('C2 危险红', () {
    test('六个种子色下，深浅两档的红对纸面都读得清', () {
      // 危险红不是新加的颜色，就是 ColorScheme 的 error——但它是全 App
      // 唯一的"第三种色相"，得钉住它在每一种主题色下都成立。
      // M3 的 error 在 HCT 里是固定的 hue 25，不跟种子漂，这条是护栏。
      for (final (seed, name) in kSeedColors) {
        for (final b in [Brightness.light, Brightness.dark]) {
          final s = appColorScheme(b, seed);
          final ratio = _contrast(s.error, s.surface);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$name 在 $b 下只有 ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    });

    test('lib 里没有人自己捏一支红', () {
      // 危险的语义只有一个出口：`scheme.error`。写死 `Colors.red` 或者
      // 自己挑一个 hex 的那一刻，它就和主题脱钩了——深色下会变成一块
      // 刺眼的纯红（#F44336 对 #14100C 是 5.9:1，看着比纸还亮）。
      final offenders = <String>[];
      final banned = RegExp(
        r'Colors\.red|Colors\.redAccent|0xFFD32F2F|0xFFF44336|0xFFE53935',
      );
      for (final f in Directory('lib').listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final lines = f.readAsStringSync().split('\n');
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].trimLeft().startsWith('//')) continue;
          if (banned.hasMatch(lines[i])) {
            offenders.add('${f.path}:${i + 1}');
          }
        }
      }
      expect(offenders, isEmpty, reason: '这些地方自己捏了红：\n${offenders.join('\n')}');
    });
  });

  group('C3 空态虚线框', () {
    test('整个 lib 只有统计页用虚线框', () {
      // 虚线在这套版式里的语义只有一个：「这里以后会有东西」。
      // 一旦有第二处用它，它就不再是"待填"，而是一种装饰。
      final users = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        if (f.path.endsWith('dashed_panel.dart')) continue;
        if (f.readAsStringSync().contains('DashedPanel(')) users.add(f.path);
      }
      expect(
        users.length,
        1,
        reason: '虚线框的性能语义一散就没了，现在用在：$users',
      );
      expect(users.single.replaceAll('\\', '/'), endsWith('stats/stats_page.dart'));
    });

    test('虚线的尺寸口径没被改：2dp 线、6/5 段', () {
      // 2dp + 6/5 在 1080 宽的屏上约 20 个短划，读起来是铅笔草稿框；
      // 改成 8/4 就成了警告框的长虚线（框架 §4 记的正是这一条）。
      final src = File('lib/widgets/dashed_panel.dart').readAsStringSync();
      expect(src.contains('this.strokeWidth = 2'), isTrue);
      expect(src.contains('dash: 6'), isTrue);
      expect(src.contains('gap: 5'), isTrue);
    });
  });

  group('C4 禁用滑块', () {
    Future<void> pump(WidgetTester tester, AppSettings s) async {
      appSettings.value = s;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const AppearanceSettingsPage(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('毛玻璃没开：说清是上面那行没开', (tester) async {
      await pump(
        tester,
        const AppSettings().copyWith(frostedGlass: false, reduceEffects: false),
      );
      expect(find.text('毛玻璃没开，先打开上面那行才能调'), findsOneWidget);
      expect(find.text('40 以上基本看不出背后是什么'), findsNothing);

      appSettings.value = const AppSettings();
    });

    testWidgets('减少视觉效果开着：说清是它在压', (tester) async {
      await pump(
        tester,
        const AppSettings().copyWith(frostedGlass: true, reduceEffects: true),
      );
      expect(find.text('已关闭：减少视觉效果开着'), findsWidgets);

      appSettings.value = const AppSettings();
    });

    testWidgets('毛玻璃开着：回到讲手感的那句', (tester) async {
      await pump(
        tester,
        const AppSettings().copyWith(frostedGlass: true, reduceEffects: false),
      );
      expect(find.text('40 以上基本看不出背后是什么'), findsOneWidget);

      appSettings.value = const AppSettings();
    });
  });
}
