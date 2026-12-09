import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/vocab.dart';

void main() {
  test('保守纠错：形近字换成词表里的词', () {
    expect(fixTypos('渍炒红薯叶'), '清炒红薯叶');
    expect(fixTypos('卤味护盘'), '卤味拼盘');
  });

  test('不该动的不动', () {
    // 正确词原样保留
    expect(fixTypos('清炒红薯叶'), '清炒红薯叶');
    // 词表外的专有名词不动
    expect(fixTypos('然福子的薇'), '然福子的薇');
    // 单个形近字不在两字词里也不动
    expect(fixTypos('清'), '清');
    // 数字与标点不动
    expect(fixTypos('50克，2~3片'), '50克，2~3片');
  });

  test('词表打分能区分更像中文的结果', () {
    final good = vocabScore('清炒红薯叶');
    final bad = vocabScore('渍炒红薯叶');
    expect(good, greaterThan(bad));
    expect(vocabScore(' Ingredients '), 0);
  });

  // 1.9.111：这四条是 20 张真机留档里剩下的错字，逐条钉住。
  // 前三条走单字替换（正字都在词表里，换完就能命中），
  // 后两条两个字的错法换一个仍然不命中，只能整词认。
  test('低清截图里的形近字能纠回来', () {
    expect(fixTypos('再投入齐蓝花雷跟叶菜'), '再投入芥蓝花蕾跟叶菜');
    expect(fixTypos('生描 2 勺'), '生抽 2 勺');
    expect(fixTypos('耗油 1 勺'), '蚝油 1 勺');
    expect(fixTypos('獴十、备用'), '捞出、备用');
    expect(fixTypos('忽姜蒜、八角、十三香爆香'), '葱姜蒜、八角、十三香爆香');
    expect(fixTypos('朝汕'), '潮汕');
  });

  // 加了新表就得确认没把正常词改坏：这些字本身是常用字，
  // 只有在换成形近正字后命中词表时才允许替换。
  test('新加的单字替换没有误伤常用词', () {
    expect(fixTypos('消耗'), '消耗');
    expect(fixTypos('整齐'), '整齐');
    expect(fixTypos('描写'), '描写');
    expect(fixTypos('柚子'), '柚子');
    expect(fixTypos('朝代'), '朝代');
  });
}
