import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/link_recipe.dart';
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/xiaohongshu_ocr.dart';

OcrLine line(String text, double top, {double left = 40, double right = 700}) =>
    OcrLine(text: text, top: top, bottom: top + 34, left: left, right: right);

void main() {
  test('多张图片 OCR 纵向拼接后能解析用料和步骤', () {
    final img1 = OcrLayout(
      width: 900,
      height: 1300,
      lines: [
        line('电饭煲番茄牛腩饭', 40),
        line('用料', 260),
        line('牛腩 300克', 340),
        line('番茄 2个', 420),
      ],
    );
    final img2 = OcrLayout(
      width: 900,
      height: 1400,
      lines: [
        line('步骤 1', 60),
        line('牛腩切块焯水，捞出洗净。', 130),
        line('步骤 2', 260),
        line('番茄炒出汁，倒入牛腩和米饭。', 330),
      ],
    );

    final merged = mergeXiaohongshuOcrLayouts([img1, img2]);
    expect(merged.height, 1300 + 80 + 1400);
    expect(merged.lines[4].top, 60 + 1300 + 80);

    final draft = LinkRecipeDraft(
      sourceUrl: 'https://www.xiaohongshu.com/explore/abc',
      name: 'HTML 菜名',
      description: '#美食教程[话题]# #电饭煲[话题]#',
      galleryImageUrls: const ['https://img/1.jpg', 'https://img/2.jpg'],
    );
    final out = applyXiaohongshuOcr(draft, [img1, img2]);
    expect(out.name, 'HTML 菜名');
    expect(out.ingredients.map((e) => e.name), containsAll(['牛腩', '番茄']));
    expect(out.ingredients.length, 2);
    expect(out.steps.length, 2);
    expect(out.steps[0].text, contains('焯水'));
    expect(out.steps[1].text, contains('番茄炒出汁'));
    expect(out.galleryImageUrls, draft.galleryImageUrls);
  });

  test('HTML 正文只有话题标签时用 OCR 的说明兜底', () {
    final img = OcrLayout(
      width: 900,
      height: 900,
      lines: [
        line('番茄牛腩饭', 40),
        line('今天分享一道懒人焖饭，米饭吸满汤汁特别香。', 110),
        line('用料', 260),
        line('牛腩 300克', 340),
      ],
    );
    final draft = LinkRecipeDraft(
      sourceUrl: 'https://www.xiaohongshu.com/explore/abc',
      name: '番茄牛腩饭',
      description: '#美食教程[话题]# #懒人菜谱[话题]#',
      isVideo: false,
    );
    final out = applyXiaohongshuOcr(draft, [img]);
    expect(out.description, contains('懒人焖饭'));
    expect(out.ingredients.single.name, '牛腩');
  });

  test('没有 OCR 结果时原样返回草稿', () {
    final draft = LinkRecipeDraft(
      sourceUrl: 'https://www.xiaohongshu.com/explore/abc',
      name: '图文笔记',
      galleryImageUrls: const ['https://img/cover.jpg'],
    );
    expect(applyXiaohongshuOcr(draft, const []).name, '图文笔记');
  });

  test('图文卡片：左右两栏 1~6 步按编号归并', () {
    final layout = OcrLayout(
      width: 1080,
      height: 1440,
      lines: [
        line('1.藜麦杂粮饭提前煮熟', 364, left: 64, right: 453),
        line('2.虾仁洗净擦干水分', 375, left: 650, right: 915),
        line('玉米笋切半备用', 415, left: 119, right: 395),
        line('加少许盐和胡椒抓匀', 421, left: 549, right: 1067),
        line('3.彩椒切条', 821, left: 48, right: 492),
        line('4.平底锅喷油下虾仁', 816, left: 610, right: 983),
        line('牛油果切片备用', 873, left: 140, right: 400),
        line('煎到卷起变色', 870, left: 677, right: 917),
      ],
    );
    final draft = LinkRecipeDraft(
      sourceUrl: 'https://www.xiaohongshu.com/explore/g',
      name: '减脂餐',
    );
    final out = applyXiaohongshuGalleryOcr(draft, [layout]);
    expect(out.steps.map((e) => e.text).toList(), [
      '藜麦杂粮饭提前煮熟 玉米笋切半备用',
      '虾仁洗净擦干水分 加少许盐和胡椒抓匀',
      '彩椒切条 牛油果切片备用',
      '平底锅喷油下虾仁 煎到卷起变色',
    ]);
    expect(out.ingredients.map((e) => e.name), contains('盐'));
  });
}
