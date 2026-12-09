import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/screenshot_parser.dart';

/// 1.9.97：两处放宽 —— 编号多认四种、步骤头全丢时按段落退化。
/// 用例里的行文本来自 1.9.96 的多本压力测试（A5 回锅肉海报、B4 低清 480 宽）。
OcrLine l(String text, double top, {double left = 24, double w = 500}) =>
    OcrLine(text: text, top: top, bottom: top + 30, left: left, right: left + w);

void main() {
  test('「1、2、3、」编号能切成步骤（A5 场景）', () {
    final r = parseScreenRecipe(OcrLayout(width: 1242, height: 1660, lines: [
      l('回锅肉美味做法', 120),
      l('用料', 300),
      l('五花肉', 360),
      l('500克', 360, left: 700),
      l('1、连皮猪肉，去毛洗净，放入冷水锅内煮至熟', 500),
      l('2、将煮好的猪肉冲洗干净放凉，切成薄而大的肉片', 570),
      l('3、锅内仅放一茶匙油，放入肉片和姜片煸炒至出油', 640),
      l('4、加入1又1/2大匙红油豆瓣酱，翻炒均匀', 710),
    ]));
    expect(r.steps.length, 4);
    expect(r.steps.first.text, contains('连皮猪肉'));
    expect(r.steps.last.text, contains('豆瓣酱'));
    expect(r.stepsFallback, isFalse);
  });

  test('圈号与全角括号编号也认', () {
    final r = parseScreenRecipe(OcrLayout(width: 1080, height: 1600, lines: [
      l('番茄炒蛋', 80),
      l('用料', 200),
      l('番茄', 260),
      l('2个', 260, left: 700),
      l('①番茄切块，鸡蛋打散加少许盐', 400),
      l('②锅内倒油，倒入蛋液炒至凝固盛出', 470),
      l('（3）倒入番茄炒出汁，再倒回鸡蛋翻匀', 540),
    ]));
    expect(r.steps.length, 3);
    expect(r.steps[1].text, contains('蛋液'));
  });

  test('用料区里的编号行不当步骤头', () {
    final r = parseScreenRecipe(OcrLayout(width: 1080, height: 1600, lines: [
      l('红烧肉', 80),
      l('用料', 200),
      l('五花肉', 260),
      l('300克', 260, left: 700),
      // 单行写的编号用料：长度不够，不能抢成步骤
      l('1. 五花肉 300 克', 320),
      l('第1步 五花肉冷水下锅，加料酒焯三分钟捞出', 500),
      l('第2步 锅里放冰糖小火炒出糖色，下肉块翻匀', 570),
    ]));
    // 用料区那行必须留着当用料，步骤只认「第N步」
    expect(r.steps.length, 2);
    expect(r.ingredients.map((e) => e.name).join(','), contains('五花肉'));
    expect(r.stepsFallback, isFalse);
  });

  test('步骤头全丢时按段落退化（B4 场景）', () {
    final r = parseScreenRecipe(OcrLayout(width: 480, height: 1849, lines: [
      l('番茄牛腩汤', 60),
      l('用料', 200),
      l('牛腩', 260),
      l('600克', 260, left: 380),
      l('番茄', 320),
      l('3个', 320, left: 380),
      l('做法', 420),
      l('牛腩冷水下锅焯水，撇掉浮沫，捞出用温水冲洗干净。', 480),
      l('番茄切块，洋葱切丝，姜切片，备用。', 620),
      l('锅里放少许油，下洋葱和姜片炒香，再放番茄炒到出汁。', 760),
      l('倒入牛腩，加热水没过食材，大火烧开转小火。', 900),
    ]));
    expect(r.steps.length, 4);
    expect(r.stepsFallback, isTrue);
    expect(r.steps.first.text, contains('牛腩冷水下锅'));
    // 退化出来的步骤不该带配图（边界不准，框出来多半是空白）
    expect(r.steps.every((s) => s.imageRect == null), isTrue);
  });

  test('正文只有一段时不退化，宁可给 0 步', () {
    final r = parseScreenRecipe(OcrLayout(width: 1080, height: 1200, lines: [
      l('凉拌黄瓜', 60),
      l('用料', 200),
      l('黄瓜', 260),
      l('2根', 260, left: 700),
      l('拍碎加蒜末和醋拌匀即可。', 420),
    ]));
    expect(r.steps, isEmpty);
    expect(r.stepsFallback, isFalse);
  });

  test('小贴士不进退化分段', () {
    final r = parseScreenRecipe(OcrLayout(width: 1080, height: 1600, lines: [
      l('葱油拌面', 60),
      l('用料', 200),
      l('面条', 260),
      l('200克', 260, left: 700),
      l('水开下面条煮三分钟，捞出过凉水沥干。', 400),
      l('葱切段小火炸到焦黄，连油一起拌进面里。', 540),
      l('小贴士', 700),
      l('葱油要小火慢炸，火大了会苦。', 760),
    ]));
    expect(r.steps.length, 2);
    expect(r.tips, contains('小火慢炸'));
  });

  test('像用量的编号行，含动作词就放行（A5 第 4 条）', () {
    final r = parseScreenRecipe(OcrLayout(width: 1242, height: 1660, lines: [
      l('回锅肉美味做法', 120),
      l('用料', 300),
      l('五花肉', 360),
      l('500克', 360, left: 700),
      l('1、连皮猪肉，去毛洗净，放入冷水锅内煮至熟', 500),
      // 这行后半截是标准用量式，但「加入」说明是做法
      l('2、加入1又1/2大匙红油豆瓣酱', 570),
      l('3、翻炒至出红油后，再放入一匙生抽，料酒翻炒片刻', 640),
    ]));
    expect(r.steps.length, 3);
    expect(r.steps[1].text, contains('豆瓣酱'));
  });

  test('纯用量行仍然当用料，不会被动作词放行连累', () {
    final r = parseScreenRecipe(OcrLayout(width: 1080, height: 1600, lines: [
      l('蒜香排骨', 60),
      l('用料', 200),
      l('排骨', 260),
      l('500克', 260, left: 700),
      // 没有动作词的纯用量行，放在步骤区里也不该变成一步
      l('1. 生抽 2 勺', 420),
      l('第1步 排骨冷水下锅焯水，撇净浮沫捞出沥干', 520),
      l('第2步 生抽和蒜末调匀，把排骨腌二十分钟', 590),
    ]));
    expect(r.steps.length, 2);
    expect(r.steps.first.text, contains('焯水'));
  });
}
