// 1.9.127 · 间隙里不许再出现没名字的数字（6 / 10 / 14 / 18 ……）。
//
// 1.9.127 复核时全仓扫出 60 处裸数字：竖直 26、横向 23、spacing 11。
// 其中 6 和 10 最可疑——烹饪模式计时行同一行里同时是 10 / 10 / 6，
// 三种缝说不出任何语义依据，纯粹是不同时期手调的残留。
//
// 这一轮的处理：
//   6  → AppSpace.pair（配对：图标↔文字、标签↔控件、同一段的两行）
//   10 → 竖直收进 AppSpace.md、横向收进 AppSpace.pair、网格收进 AppSpace.md
//
// 旧账还没收完：4 / 8 / 12 / 16 / 20 / 24 / 32 这些裸数字在 lib 里仍有几百处，
// 它们数值上就是 token 的值，改与不改不影响像素，所以这条测试先放行，
// 只拦"不在档位上的数字"——那才是会裂开的地方。
//
// **EdgeInsets 不在这条测试的管辖范围。** 那是控件自己的脚垫（`fromLTRB(12, 6, 12, 0)`
// 里的 6 是"文字上方留一点"），不是"两个元素隔多远"，两件事不该共用一把尺。
// 框架 §2 写了这条边界。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 允许保留裸数字的档位：都是 AppSpace 已有的值，改不改不掉像素。
///
/// 0–3 是另一类：光学微调（避开文字基线粘连、图标光学中心偏 1dp、
/// 亚像素回避）。它们小到构不成"间距体系"，也不该被塞进档位，但这几个
/// 数字是刻意的，不是手抖留下的。
///
/// 用 `<num>` 而不是 `<double>`：Dart 的 const set 不认 `double` 当元素
/// （`==` 不是原始相等）。元素写成 int，`contains(4.0)` 仍然命中。
const _gridValues = <num>{0, 1, 2, 3, 4, 8, 12, 16, 20, 24, 32};

void main() {
  test('lib 下的 SizedBox 间隙 / spacing 只允许 AppSpace 引用或档位值', () {
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

    final patterns = <RegExp>[
      // 数字后面必须直接是右括号：`SizedBox(width: 150, child: unitField)`
      // 这种是定宽容器，不是间隙，不该被这条测试管。
      RegExp(r'SizedBox\(\s*(?:height|width):\s*([0-9.]+)\s*\)'),
      RegExp(
        r'\b(?:spacing|runSpacing|mainAxisSpacing|crossAxisSpacing):\s*([0-9.]+)\s*[,)]',
      ),
    ];

    final offenders = <String>[];

    for (final file in dartFiles) {
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        // 注释里引用旧值不算违规——这轮就是这样把 6/10 的来历记下来的。
        if (line.trimLeft().startsWith('//')) continue;
        for (final pattern in patterns) {
          for (final m in pattern.allMatches(line)) {
            final value = double.parse(m.group(1)!);
            if (_gridValues.contains(value)) continue;
            offenders.add('${file.path}:${i + 1}  间隙 ${m.group(1)}');
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          '这些间隙不在档位上，也没有走 AppSpace（配对用 pair=6，块间用 md=12）：\n'
          '${offenders.join('\n')}',
    );
  });

  test('AppSpace.pair 存在且等于 6', () {
    // 值本身是约束：6 是"图标挨着文字但不粘住"的实测距离，改成 4 会粘、
    // 改成 8 会浮。要动这个数得先改框架 §2 和这条测试。
    final tokens = File('lib/core/design_tokens.dart').readAsStringSync();
    expect(
      RegExp(r'static const double pair = 6;').hasMatch(tokens),
      isTrue,
      reason: 'AppSpace.pair 不见了或被改了值，框架 §2 的配对档要跟着重定',
    );
  });
}
