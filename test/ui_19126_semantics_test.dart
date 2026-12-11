// 1.9.126 · U20s：设置页的读屏边界。
//
// 现场：`设置 → 外观与列表` 在 `uiautomator dump` 里是**一整页一条**
// content-desc——「主题模式 / 主题色 / 跟随壁纸取色 / … / 字号 / 135%」
// 全串在一起，读屏只能从头念到尾，开关的"开/关"更是读不出来。
// 根因在组件层：`AppSwitchTile` 从不给语义，`AppListTile` 只在调用点
// 显式传了 `semanticLabel` 时才包一层 `Semantics`。
//
// 四条钉住：
//   1. 开关行是一个独立的开关节点，开/关状态读得出、双击能切；
//   2. 没写 `semanticLabel` 的普通行也自动拼出整行标签；
//   3. 同一页两个开关是两个节点，不合并；
//   4. `keepTrailingSemantics` 的行不吞掉行尾按钮。

import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: Scaffold(body: ListView(children: [child])),
);

void main() {
  testWidgets('开关行是一个独立的开关节点，状态读得出、双击能切', (tester) async {
    final handle = tester.ensureSemantics();
    var value = true;
    await tester.pumpWidget(
      _host(
        AppSwitchTile(
          title: const Text('跟随壁纸取色'),
          subtitle: const Text('正跟着壁纸走'),
          value: value,
          onChanged: (v) => value = v,
        ),
      ),
    );

    final finder = find.bySemanticsLabel('跟随壁纸取色，正跟着壁纸走');
    expect(finder, findsOneWidget, reason: '整行没有独立标签，读屏就只会念整页');

    final node = tester.getSemantics(finder);
    expect(
      node.flagsCollection.isToggled,
      ui.Tristate.isTrue,
      reason: '开关的"已开启"没写进语义树，读屏念不出状态',
    );

    tester.semantics.tap(
      find.semantics.byLabel('跟随壁纸取色，正跟着壁纸走'),
    );
    await tester.pump();
    expect(value, isFalse, reason: '读屏双击没有触发切换');
    handle.dispose();
  });

  testWidgets('没写 semanticLabel 的普通行自动拼出整行标签', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        AppListTile(
          title: const Text('导出整库备份'),
          subtitle: const Text('自己选保存位置'),
          onTap: () {},
        ),
      ),
    );

    final finder = find.bySemanticsLabel('导出整库备份，自己选保存位置');
    expect(finder, findsOneWidget);
    expect(tester.getSemantics(finder).flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('同一页两个开关是两个节点，不合并成一条', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              AppSwitchTile(
                title: const Text('跟随壁纸取色'),
                subtitle: const Text('正跟着壁纸走'),
                value: true,
                onChanged: (_) {},
              ),
              AppSwitchTile(
                title: const Text('记住上次的位置'),
                subtitle: const Text('下次进来直接落到上次那一页'),
                value: false,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );

    final first = find.bySemanticsLabel('跟随壁纸取色，正跟着壁纸走');
    final second = find.bySemanticsLabel('记住上次的位置，下次进来直接落到上次那一页');
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(
      tester.getSemantics(second).flagsCollection.isToggled,
      ui.Tristate.isFalse,
      reason: '关着的开关被读成开着的',
    );
    handle.dispose();
  });

  testWidgets('keepTrailingSemantics 的行不吞掉行尾按钮', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        AppListTile(
          title: const Text('菜谱'),
          subtitle: const Text('底部第一个入口'),
          keepTrailingSemantics: true,
          trailing: IconButton(
            tooltip: '上移',
            onPressed: () {},
            icon: const Icon(Icons.arrow_upward),
          ),
        ),
      ),
    );

    // 行尾按钮还在自己的语义节点里（tooltip 会进 label，不同版本略有差别，
    // 所以只认「这里有一个按钮」，不认具体文案）。
    final button = find.byType(IconButton);
    expect(button, findsOneWidget);
    expect(
      tester.getSemantics(button).flagsCollection.isButton,
      isTrue,
      reason: '上移按钮被整行的 excludeSemantics 吃掉了',
    );
    handle.dispose();
  });
}
