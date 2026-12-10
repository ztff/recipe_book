import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/screenshot_parser.dart';

/// 1.9.116：用料区里的段落 / 分组小标题，不许漏成用料。
///
/// 背景（1.9.115 实机巡检留档）：番茄牛腩汤的用料表里多出一条
/// `步骤 —— 数量空 —— 克`。OCR 把版面分组小标题当成了食材名，
/// 下一个「克」又被数量列补全逻辑挂到了它身上。
///
/// 1.9.105 已经在 `_isJunkName` 里挡了「做法 / 步骤 / 用料 / 食材」这一批，
/// 但那张表只管「整行等于标题词」这一条路，管不到两处：
///   1. `_ingredientHeaders` 里的「原料 / 材料 / 用料清单」不在表里，
///      而第 549 行的跳过条件带 `ingredients.isEmpty`，中段出现就漏过去；
///   2. 「名称 + 数量」的几条分支（`_parseAmount` / `_cnAmount` /
///      `_vagueAmount`）根本不过 `_isJunkName`，`步骤 适量` 这种会被收进来。
///
/// 这组用例按「用料区中段」的位置摆，正是真机上出问题的那种排布。
void main() {
  /// 造一张最小的菜谱截图：菜名 → 用料标题 → 若干用料行 → 步骤。
  /// 每行 100px 高，纵向依次往下排，够 `_medianLineHeight` 认出正常行距。
  OcrLayout layoutOf(List<String> ingLines) {
    final lines = <OcrLine>[];
    var y = 100.0;
    void add(String text) {
      lines.add(
        OcrLine(
          text: text,
          top: y,
          bottom: y + 60,
          left: 40,
          right: 900,
          score: 0.95,
          minScore: 0.95,
        ),
      );
      y += 100;
    }

    add('番茄牛腩汤');
    add('食材');
    for (final t in ingLines) {
      add(t);
    }
    add('步骤1 牛腩冷水下锅焯水');
    add('牛腩冷水下锅，煮开撇沫后捞出洗净。');
    return OcrLayout(lines: lines, width: 1080, height: (y + 200).toInt());
  }

  List<String> namesOf(List<String> ingLines) {
    final r = parseScreenRecipe(layoutOf(ingLines));
    return [for (final i in r.ingredients) i.name];
  }

  group('中段的分组标题不成用料', () {
    test('原料', () {
      final names = namesOf(['主料', '牛腩 600 克', '原料', '番茄 4 个']);
      expect(names, isNot(contains('原料')));
      expect(names, containsAll(<String>['牛腩', '番茄']));
    });

    test('材料', () {
      final names = namesOf(['主料', '牛腩 600 克', '材料', '番茄 4 个']);
      expect(names, isNot(contains('材料')));
    });

    test('用料清单', () {
      final names = namesOf(['主料', '牛腩 600 克', '用料清单', '番茄 4 个']);
      expect(names, isNot(contains('用料清单')));
    });

    test('佐料（分组词表里没有的同义词）', () {
      final names = namesOf(['主料', '牛腩 600 克', '佐料', '番茄 4 个']);
      expect(names, isNot(contains('佐料')));
    });

    test('步骤（1.9.105 已挡，回归保住）', () {
      final names = namesOf(['主料', '牛腩 600 克', '步骤', '克', '番茄 4 个']);
      expect(names, isNot(contains('步骤')));
    });
  });

  group('标题词带数量时也不收', () {
    test('步骤 适量 走 vague 分支', () {
      final names = namesOf(['主料', '牛腩 600 克', '步骤 适量', '番茄 4 个']);
      expect(names, isNot(contains('步骤')));
    });

    test('原料 少许 走 vague 分支', () {
      final names = namesOf(['主料', '牛腩 600 克', '原料 少许', '番茄 4 个']);
      expect(names, isNot(contains('原料')));
    });
  });

  group('真食材不能被误伤', () {
    test('调料包 / 材料包 这类带后缀的照收', () {
      final names = namesOf(['主料', '牛腩 600 克', '调料包 1 包', '材料包 1 份']);
      expect(names, containsAll(<String>['调料包', '材料包']));
    });

    test('普通用料照常收，分组标题照常切组', () {
      final r = parseScreenRecipe(
        layoutOf(['主料', '牛腩 600 克', '辅料', '洋葱 1 个', '调料', '盐 5 克']),
      );
      final byName = {for (final i in r.ingredients) i.name: i.group};
      expect(byName['牛腩'], '主料');
      expect(byName['洋葱'], '辅料');
      expect(byName['盐'], '调料');
    });
  });
}

