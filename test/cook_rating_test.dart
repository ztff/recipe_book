import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/data/db.dart';

RecipeDraft _draft() => RecipeDraft(
      name: '红烧排骨',
      ingredients: [DraftIngredient(name: '排骨', qty: 800, unit: '克')],
      steps: [DraftStep(text: '焯水')],
    );

void main() {
  test('跳过评分（rating 为 null）不会产生评分', () {
    final db = AppDb.memory();
    final id = db.saveRecipe(_draft(), 'hongshaopaigu');
    db.markCooked(id, null, null);

    expect(db.queryStats().averageRating, isNull,
        reason: '没打分就不该有平均分，不能变成 0.0');
    expect(db.detail(id)!.recipe.lastRating, isNull);
    expect(db.detail(id)!.recipe.cookCount, 1, reason: '跳过也算做过一次');
  });

  test('老数据里的 0 分不算进平均分', () {
    final db = AppDb.memory();
    final id = db.saveRecipe(_draft(), 'hongshaopaigu');
    // 旧版本「跳过」写的就是 0，这里模拟已经存在的脏数据。
    db.markCooked(id, 0, null);

    expect(db.queryStats().averageRating, isNull);
  });

  test('正常评分照旧算出平均分', () {
    final db = AppDb.memory();
    final a = db.saveRecipe(_draft(), 'a');
    final b = db.saveRecipe(RecipeDraft(
      name: '葱油拌面',
      ingredients: [DraftIngredient(name: '面', qty: 200, unit: '克')],
      steps: [DraftStep(text: '煮面')],
    ), 'b');
    db.markCooked(a, 5, null);
    db.markCooked(b, 4, null);

    expect(db.queryStats().averageRating, 4.5);
  });

  test('跳过不会清掉上一次的评分', () {
    final db = AppDb.memory();
    final id = db.saveRecipe(_draft(), 'hongshaopaigu');
    db.markCooked(id, 5, null);
    db.markCooked(id, null, null);

    expect(db.detail(id)!.recipe.lastRating, 5);
    expect(db.queryStats().averageRating, 5.0);
  });
}
