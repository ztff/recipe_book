import 'package:recipe_book/platform/material_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/widgets/cover_actions.dart';

/// 放一个按钮，点了弹封面菜单，把用户选的结果记进 [picked]。
Future<void> pumpPicker(
  WidgetTester tester,
  List<CoverAction?> picked, {
  required bool allowCamera,
  required bool hasImage,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final a = await showCoverActions(
                ctx,
                allowCamera: allowCamera,
                hasImage: hasImage,
              );
              picked.add(a);
            },
            child: const Text('换封面'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('换封面'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手机上有图时三项都在，点拍一张返回 camera', (tester) async {
    final picked = <CoverAction?>[];
    await pumpPicker(tester, picked, allowCamera: true, hasImage: true);

    expect(find.text('拍一张'), findsOneWidget);
    expect(find.text('从相册/文件选'), findsOneWidget);
    expect(find.text('移除图片'), findsOneWidget);

    await tester.tap(find.text('拍一张'));
    await tester.pumpAndSettle();

    expect(picked, <CoverAction?>[CoverAction.camera]);
    expect(find.text('拍一张'), findsNothing);
  });

  testWidgets('桌面端没有拍一张', (tester) async {
    final picked = <CoverAction?>[];
    await pumpPicker(tester, picked, allowCamera: false, hasImage: true);

    expect(find.text('拍一张'), findsNothing);
    expect(find.text('从相册/文件选'), findsOneWidget);
    expect(find.text('移除图片'), findsOneWidget);
  });

  testWidgets('没有封面时不显示移除图片，选相册返回 gallery', (tester) async {
    final picked = <CoverAction?>[];
    await pumpPicker(tester, picked, allowCamera: true, hasImage: false);

    expect(find.text('移除图片'), findsNothing);

    await tester.tap(find.text('从相册/文件选'));
    await tester.pumpAndSettle();

    expect(picked, <CoverAction?>[CoverAction.gallery]);
  });

  testWidgets('有封面时点移除返回 remove', (tester) async {
    final picked = <CoverAction?>[];
    await pumpPicker(tester, picked, allowCamera: true, hasImage: true);

    await tester.tap(find.text('移除图片'));
    await tester.pumpAndSettle();

    expect(picked, <CoverAction?>[CoverAction.remove]);
  });

  testWidgets('点空白遮罩关掉，返回 null', (tester) async {
    final picked = <CoverAction?>[];
    await pumpPicker(tester, picked, allowCamera: true, hasImage: true);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(picked, <CoverAction?>[null]);
  });

  testWidgets('动图步骤图菜单隐藏「调整这张图」并给出提示', (tester) async {
    StepImageAction? picked;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                picked = await showStepImageActions(ctx, allowEdit: false);
              },
              child: const Text('编辑步骤图'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('编辑步骤图'));
    await tester.pumpAndSettle();

    expect(find.text('调整这张图'), findsNothing);
    expect(find.text('换一张'), findsOneWidget);
    expect(find.text('移除图片'), findsOneWidget);
    expect(find.textContaining('不支持裁剪'), findsOneWidget);

    await tester.tap(find.text('换一张'));
    await tester.pumpAndSettle();
    expect(picked, StepImageAction.replace);
  });

  testWidgets('静态步骤图菜单仍保留「调整这张图」', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showStepImageActions(ctx),
              child: const Text('编辑步骤图'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('编辑步骤图'));
    await tester.pumpAndSettle();

    expect(find.text('调整这张图'), findsOneWidget);
    expect(find.textContaining('不支持裁剪'), findsNothing);
  });
}
