import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/data/db.dart';

RecipeDraft _draft(String name) => RecipeDraft(
      name: name,
      ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
      steps: [DraftStep(text: '放盐')],
    );

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('watch_stream_'));
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('连接关闭期间订阅的流不会带着错误结束，重开后照常拿到数据', () async {
    final db = await AppDb.open(dataDir: Directory(p.join(tmp.path, 'data')));
    db.saveRecipe(_draft('原菜'), 'yuancai');
    db.closeConnection();

    final events = <List<String>>[];
    Object? streamError;
    final sub = db.watchRecipes().listen(
      (rows) => events.add(rows.map((r) => r.name).toList()),
      onError: (Object e) => streamError = e,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(streamError, isNull, reason: '空窗期的查询失败不能让流报错、更不能结束');
    expect(events, isEmpty, reason: '连接还关着，拿不到数据是对的');

    // 导入成功后的动作：重开 + 广播
    db.reopen();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(events.last, ['原菜'], reason: '重开之后要能拿到数据');

    // 流本身还活着：再写一笔还能收到
    db.saveRecipe(_draft('新菜'), 'xincai');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(events.last, unorderedEquals(['原菜', '新菜']));

    // cancel 必须能立刻收尾，否则页面销毁时订阅会一直挂着
    await sub.cancel().timeout(const Duration(seconds: 2));
    db.close();
  });
}
