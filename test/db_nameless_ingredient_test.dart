import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/data/db.dart';

/// 1.9.127 A8（甲）：清掉 OCR 导入留下的「没有名字」的用料行。
///
/// 现场是回锅肉那道菜：一条 `名称空 / 数量空 / 单位「克」` 的记录，
/// 详情页显示「食材 0 种」，用料面板里是一行空白，采购清单里是一条
/// 没有名字的待买项。
///
/// 判据只有一条：`name.trim()` 为空就删。「名字有、数量或单位空」的
/// （盐适量）必须原样留着——那是正常写法，不是残行。
void main() {
  AppDb freshDb() => AppDb.memory();

  RecipeDraft draftOf(List<DraftIngredient> ings) => RecipeDraft(
    name: '回锅肉',
    ingredients: ings,
    steps: [DraftStep(text: '连皮猪肉，去毛洗净')],
  );

  test('空名行被删掉，正常行一条不少', () {
    final db = freshDb();
    db.saveRecipe(
      draftOf([
        DraftIngredient(name: '', qty: null, unit: '克', grp: '主料'),
        DraftIngredient(name: '回锅肉', qty: 200, unit: '克'),
        // 只有名字、没数量没单位：这是「盐适量」，不许动。
        DraftIngredient(name: '盐', grp: '调料'),
      ]),
      'huiguorou',
    );
    final before = db.ingredientsOf(db.allRecipes().first.id);
    expect(before.length, 3);

    final r = db.purgeNamelessIngredients();

    expect(r.rows, 1, reason: '只删那条没名字的');
    expect(r.recipes, ['回锅肉'], reason: '日志要能说出是哪道菜');
    final after = db.ingredientsOf(db.allRecipes().first.id);
    expect(after.length, 2);
    expect(after.map((e) => e.name), ['回锅肉', '盐']);
    db.close();
  });

  test('空白字符（空格、全角空格）也算没名字', () {
    final db = freshDb();
    db.saveRecipe(
      draftOf([
        DraftIngredient(name: '  ', unit: '克'),
        DraftIngredient(name: '\u3000', unit: '克'),
        DraftIngredient(name: '五花肉', qty: 300, unit: '克'),
      ]),
      'x',
    );
    expect(db.purgeNamelessIngredients().rows, 2);
    expect(db.ingredientsOf(db.allRecipes().first.id).length, 1);
    db.close();
  });

  test('干净库返回 0，且重复调用幂等', () {
    final db = freshDb();
    db.saveRecipe(
      draftOf([DraftIngredient(name: '五花肉', qty: 300, unit: '克')]),
      'x',
    );
    final first = db.purgeNamelessIngredients();
    expect(first.rows, 0);
    expect(first.recipes, isEmpty);

    db.saveRecipe(
      draftOf([DraftIngredient(name: '', unit: '克')]),
      'y',
    );
    expect(db.purgeNamelessIngredients().rows, 1);
    // 第二次已经没有可删的了，不会重复计数。
    expect(db.purgeNamelessIngredients().rows, 0);
    db.close();
  });
}
