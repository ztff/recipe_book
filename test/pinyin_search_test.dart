import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/pinyin.dart';

/// 搜索键的三段：首字母 | 全拼 | 原文。
///
/// 这组测试是补的——原来 `test/ui_1941_test.dart` 里手写了一条
/// `searchKey: 'fanqieniunantang'`，看上去像全拼，但 `searchKey()` 实际
/// 只产出首字母 `fqnnt|番茄牛腩汤`。假数据骗过了测试，真机上输 `fanqie`
/// 一条都搜不到，提示却写着「搜菜名、拼音、标签、用料」。
void main() {
  test('拼音键同时含首字母、全拼、原文', () {
    final k = searchKey('番茄牛腩汤');
    expect(k, contains('fqnnt'));
    expect(k, contains('fanqieniunantang'));
    expect(k, contains('番茄牛腩汤'));
  });

  test('提示里承诺的几种输入都要能命中', () {
    final key = searchKey('番茄牛腩汤');
    for (final q in ['fanqie', 'niunan', 'fqnnt', '番茄']) {
      expect(key.contains(q), isTrue, reason: '输入「$q」应该能搜到');
    }
  });

  test('红烧排骨：首字母和全拼都对得上', () {
    final k = searchKey('红烧排骨');
    expect(k, contains('hspg'));
    expect(k, contains('hongshaopaigu'));
  });

  test('纯英文名：原文只出现一次', () {
    final k = searchKey('Pizza');
    expect(k, contains('pizza'));
    expect(k.split('pizza').length - 1, 1, reason: '原文只该出现一次：$k');
  });

  test('空白名字给空键，不炸', () {
    expect(searchKey('   '), '');
    expect(searchKey(''), '');
  });
}
