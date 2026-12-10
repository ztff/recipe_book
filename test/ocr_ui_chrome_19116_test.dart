import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/screenshot_parser.dart';

/// 1.9.116 / B15-P1：截图里的界面元素不许进菜谱。
///
/// 三件事分开钉：
///   1. 对话页底部输入栏那串按钮文字（`快速照片动起来打电话发消息或按住说话...`）
///      以前会被并进最后一步的尾巴 —— 现在按 `_uiKeywords` 整行丢掉
///   2. 头部第一行是噪声（`豆包〉`、`34`、`封面测试图16：9`）时，
///      菜名不许整栏留白，要往下两行里认回来
///   3. 认菜名时不能把食材词劈开：`孜然土豆炒牛肉` 以前会截成 `豆炒牛肉`

OcrLayout _load(String name) {
  final f = File('test/fixtures/ocr/$name.json');
  final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  OcrLine line(Map<String, dynamic> m) => OcrLine(
    text: (m['text'] ?? '') as String,
    top: (m['top'] as num).toDouble(),
    bottom: (m['bottom'] as num).toDouble(),
    left: (m['left'] as num).toDouble(),
    right: (m['right'] as num).toDouble(),
    score: (m['score'] as num?)?.toDouble(),
    tile: (m['tile'] as num?)?.toInt() ?? -1,
    alt: m['alt'] as String?,
  );
  return OcrLayout(
    lines: [
      for (final e in (map['lines'] as List)) line(e as Map<String, dynamic>),
    ],
    width: (map['width'] as num).toInt(),
    height: (map['height'] as num).toInt(),
    downscaled: map['downscaled'] == true,
  );
}

OcrLayout _build(List<String> texts) {
  final lines = <OcrLine>[];
  for (var i = 0; i < texts.length; i++) {
    final top = 40.0 + i * 60;
    lines.add(
      OcrLine(
        text: texts[i],
        top: top,
        bottom: top + 46,
        left: 40,
        right: 960,
        score: 0.95,
        tile: -1,
      ),
    );
  }
  return OcrLayout(lines: lines, width: 1000, height: 1600 + lines.length * 60);
}

void main() {
  group('底部输入栏不许并进步骤', () {
    test('A1 最后一步的尾巴是干净的', () {
      final r = parseScreenRecipe(_load('A1-豆包对话-孜然土豆炒牛肉'));
      expect(r.steps, isNotEmpty);
      final last = r.steps.last.text;
      expect(last, isNot(contains('按住说话')));
      expect(last, isNot(contains('发消息')));
      expect(last, isNot(contains('照片动起来')));
      expect(last, isNot(contains('打电话')));
      // 正文本身要留住
      expect(last, contains('关火出锅前'));
    });

    test('任何一步都不含界面按钮词', () {
      final r = parseScreenRecipe(_load('A1-豆包对话-孜然土豆炒牛肉'));
      const ui = ['按住说话', '发消息', '照片动起来', 'AI创作', '打电话'];
      for (final s in r.steps) {
        for (final w in ui) {
          expect(s.text, isNot(contains(w)), reason: '步骤里混进了「$w」');
        }
      }
    });

    test('单独一行的按钮文字整行丢掉', () {
      final r = parseScreenRecipe(
        _build([
          '番茄牛腩汤',
          '用料',
          '牛腩 500克',
          '番茄 4个',
          '步骤',
          '1.牛腩冷水下锅焯水，撇掉浮沫后捞出冲净。',
          '2.番茄切块下锅炒出汁，倒入牛腩炖四十分钟。',
          '快速照片动起来打电话发消息或按住说话...',
        ]),
      );
      expect(r.steps.length, 2);
      expect(r.steps.last.text, isNot(contains('按住说话')));
    });
  });

  group('头部第一行是噪声时，菜名要认回来', () {
    test('A1：跳过发送者标签', () {
      final r = parseScreenRecipe(_load('A1-豆包对话-孜然土豆炒牛肉'));
      expect(r.name, '孜然土豆炒牛肉');
    });

    test('A6：跳过海报栏目标签', () {
      final r = parseScreenRecipe(_load('A6-海报-奶香泡菜炒饭'));
      expect(r.name, '奶香泡菜炒饭');
    });

    test('B1：跳过合成图的水印标签', () {
      final r = parseScreenRecipe(_load('B1-合成-标准长截图'));
      expect(r.name, '番茄牛腩汤');
    });

    test('顶上两行是状态栏和时钟也能认出来', () {
      final r = parseScreenRecipe(
        _build([
          '34',
          '22:28',
          '番茄牛腩汤',
          '用料',
          '牛腩 500克',
          '步骤',
          '1.牛腩冷水下锅焯水，撇掉浮沫后捞出冲净。',
        ]),
      );
      expect(r.name, '番茄牛腩汤');
    });

    test('认不出就留空，不许硬塞一个界面词', () {
      final r = parseScreenRecipe(
        _build([
          '准备食材②处理食材',
          '番茄2个，鸡蛋3个，盐，糖，葱花，食用油',
          '番茄切块，鸡蛋打散加少许盐',
          '炒鸡蛋 4炒番茄',
          '热锅冷油，倒入蛋液，炒至凝固盛出',
        ]),
      );
      expect(r.name, isNull);
    });
  });

  group('菜名截断不许劈开食材词', () {
    test('孜然土豆炒牛肉 整串留住', () {
      expect(cleanDishName('孜然土豆炒牛肉'), '孜然土豆炒牛肉');
    });

    test('长了十几个字的标题还是照常截', () {
      expect(cleanDishName('脆嫩好吃的清炒红薯叶'), '清炒红薯叶');
    });

    test('两栏合并行只挑一个是错的方向，整行过不了闸', () {
      // 这不是「挑错段」，是要它整行不被当成菜名候选
      expect(cleanDishName('炒鸡蛋 4炒番茄'), isNot('炒鸡蛋 4炒番茄'));
    });
  });
}
