import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/screenshot_parser.dart';

/// 1.9.118：说明区不该吃进步骤，步骤正文不该以半边标点开头。
///
/// 第一组来自真机（A5 回锅肉海报）：那张纯文字海报没有「用料」标题，
/// 头部的定位只能退到第四行，于是「回锅肉美味做法 / 快动手做起 /
/// 1、连皮猪肉，去毛洗净…」三行都落在头部区里——第三行其实是第一条步骤，
/// 结果被当成「一句话说明」，详情页标题下面原样重复一遍第一步。
///
/// 第二组来自 A6 两栏海报：`3、炒香泡菜` 的顿号被读成 `）`，
/// 合并成步骤头之后，下一行 `）加入泡菜、泡菜汁、` 整段接在后面，
/// 出来是「炒香泡菜：）加入泡菜…」。
void main() {
  /// 按行距排一张图；同一行上的多块用 [right] 区分两栏。
  OcrLayout layoutOf(List<(String text, double top, double left)> rows, {
    int height = 2400,
  }) {
    final lines = <OcrLine>[];
    for (final r in rows) {
      final w = 12.0 * r.$1.length;
      lines.add(
        OcrLine(
          text: r.$1,
          top: r.$2,
          bottom: r.$2 + 60,
          left: r.$3,
          right: r.$3 + w,
          score: 0.95,
          minScore: 0.95,
        ),
      );
    }
    return OcrLayout(lines: lines, width: 1080, height: height);
  }

  group('说明不吃步骤', () {
    test('没有「用料」标题的海报，第一步不会被当成说明', () {
      final layout = layoutOf([
        ('回锅肉美味做法', 250, 150),
        ('快动手做起', 420, 350),
        ('1、连皮猪肉，去毛洗净，放入冷水锅内煮至熟', 580, 90),
        ('2、将煮好的猪肉冲洗干净放凉，切成薄而大的肉片', 660, 120),
        ('3、锅内仅放一茶匙油，放入肉片和姜片，用小火慢煎', 748, 84),
        ('4、加入1又1/2大匙红油豆瓣酱', 880, 156),
      ]);
      final r = parseScreenRecipe(layout);
      expect(r.description, isNull);
      // 步骤照旧
      expect(r.steps.length, greaterThanOrEqualTo(3));
    });

    test('真说明（用料标题上方的正文）照常收进说明', () {
      final layout = layoutOf([
        ('番茄牛腩汤', 100, 60),
        ('番茄牛腩汤是家常汤，牛腩要先焯水去腥。', 200, 40),
        ('食材', 300, 40),
        ('牛腩 500克', 400, 40),
        ('番茄 4个', 500, 40),
        ('步骤1 牛腩冷水下锅焯水', 600, 40),
        ('牛腩冷水下锅，煮开撇沫后捞出洗净。', 700, 40),
      ]);
      final r = parseScreenRecipe(layout);
      expect(r.description, '番茄牛腩汤是家常汤，牛腩要先焯水去腥。');
    });

    test('说明里夹着带编号的提示条目也不再收', () {
      final layout = layoutOf([
        ('蒜香排骨', 100, 60),
        ('1、排骨提前腌一晚更入味。', 200, 40),
        ('2、炸两遍才够脆。', 260, 40),
        ('食材', 360, 40),
        ('排骨 500克', 460, 40),
        ('步骤1 腌制', 560, 40),
        ('排骨加料抓匀，冷藏过夜。', 660, 40),
      ]);
      final r = parseScreenRecipe(layout);
      expect(r.description, isNull);
    });
  });

  group('步骤正文不接半边标点', () {
    test('行首的「）」「】」「、」都剥掉', () {
      final layout = layoutOf([
        ('奶香泡菜炒饭', 100, 250),
        ('1煎香午餐肉', 300, 180),
        ('将午餐肉煎至微脆，再加入葱花。', 360, 620),
        ('2', 480, 184),
        ('炒香泡菜', 480, 624),
        ('）加入泡菜、泡菜汁、', 540, 626),
        ('韩式辣酱和糖，翻炒均匀。', 600, 625),
      ], height: 900);
      final r = parseScreenRecipe(layout);
      final texts = [for (final s in r.steps) s.text];
      expect(texts.length, greaterThanOrEqualTo(2));
      for (final t in texts) {
        expect(t.startsWith('）'), isFalse, reason: t);
        expect(t.contains('：）'), isFalse, reason: t);
      }
      expect(texts.any((t) => t.contains('加入泡菜、泡菜汁')), isTrue);
    });

    test('半边的开括号是正文里的真括号，不能剥', () {
      final layout = layoutOf([
        ('回锅肉', 100, 60),
        ('食材', 200, 40),
        ('五花肉 300克', 300, 40),
        ('步骤1 煎炒', 400, 40),
        ('（如豆瓣酱放的多，也可免放生抽，不然会太咸）', 500, 40),
      ]);
      final r = parseScreenRecipe(layout);
      final t = r.steps.first.text;
      expect(t.contains('（如豆瓣酱放的多'), isTrue);
    });
  });
}
