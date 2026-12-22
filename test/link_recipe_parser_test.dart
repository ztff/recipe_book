import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/ingredient_rules.dart';
import 'package:recipe_book/core/link_recipe.dart';

/// 下厨房分享链接导入：识别 + HTML 解析（1.9.128）。
///
/// 夹具是真页面的正文片段（`test/fixtures/xiachufang_103924989.html`，
/// 取自 archive.org 的 2020-06-11 手机站快照，只裁掉脚本与样式）。
/// 页面哪天改版，先在这里红，再去改解析器。
void main() {
  group('认链接', () {
    test('手机站整条链接', () {
      expect(
        xiachufangRecipeId('https://m.xiachufang.com/recipe/103924989/'),
        '103924989',
      );
    });

    test('带分享参数的链接', () {
      expect(
        xiachufangRecipeId(
          'https://m.xiachufang.com/recipe/103924989/?share_token=abc&from=app',
        ),
        '103924989',
      );
    });

    test('www 链接与不带协议的链接', () {
      expect(
        xiachufangRecipeId('https://www.xiachufang.com/recipe/103924989/'),
        '103924989',
      );
      expect(
        xiachufangRecipeId('m.xiachufang.com/recipe/103924989'),
        '103924989',
      );
    });

    test('整段分享文案里也能挑出来', () {
      const share =
          '【下厨房】别找了，这才是【鱼香肉丝】百试百灵的方子！ https://m.xiachufang.com/recipe/103924989/ 打开下厨房看做法';
      expect(xiachufangRecipeId(share), '103924989');
    });

    test('别的站 / 空文本认不出', () {
      expect(xiachufangRecipeId('https://www.lanfan.com/recipe/123'), isNull);
      expect(
        xiachufangRecipeId('https://m.xiachufang.com/category/123/'),
        isNull,
      );
      expect(xiachufangRecipeId(''), isNull);
    });
  });

  group('认懒饭与统一入口', () {
    test('懒饭网页链接：带尾斜杠 / 分享参数 / 整段文案', () {
      expect(lanfanRecipeId('https://lanfanapp.com/recipe/1165/'), '1165');
      expect(
        lanfanRecipeId(
          'https://lanfanapp.com/recipe/5183?share_token=abc&from=app',
        ),
        '5183',
      );
      expect(
        lanfanRecipeId('【懒饭】甜蜜红薯牛奶 https://lanfanapp.com/recipe/1165 打开看做法'),
        '1165',
      );
    });

    test('不带协议的网页链接与 vcook 深链也认', () {
      expect(lanfanRecipeId('lanfanapp.com/recipe/4266'), '4266');
      expect(lanfanRecipeId('vcook://lanfanapp.com/recipe/15043'), '15043');
    });

    test('别的站 / 非数字 id / 空文本认不出', () {
      expect(lanfanRecipeId('https://www.lanfan.com/recipe/123'), isNull);
      expect(lanfanRecipeId('https://lanfanapp.com/recipe/abc'), isNull);
      expect(lanfanRecipeId(''), isNull);
    });

    test('parseRecipeLink 统一认两家，并给对应抓取地址', () {
      expect(
        parseRecipeLink('https://m.xiachufang.com/recipe/103924989/'),
        const RecipeLink(RecipeLinkSource.xiachufang, '103924989'),
      );
      expect(
        parseRecipeLink('https://lanfanapp.com/recipe/4266/'),
        const RecipeLink(RecipeLinkSource.lanfan, '4266'),
      );
      expect(
        recipeLinkUri(
          const RecipeLink(RecipeLinkSource.xiachufang, '103924989'),
        ).toString(),
        'https://m.xiachufang.com/recipe/103924989/',
      );
      expect(
        recipeLinkUri(const RecipeLink(RecipeLinkSource.lanfan, '4266'))
            .toString(),
        'https://lanfanapp.com/recipe/4266/',
      );
      expect(parseRecipeLink('https://example.com/recipe/1'), isNull);
    });

    test('微信小程序短链单独识别，不混进菜谱链接', () {
      const mini = '#小程序://下厨房/菜谱/abcdef123456';
      expect(isWechatMiniProgramLink(mini), isTrue);
      expect(
        isWechatMiniProgramLink('看这个 https://lanfanapp.com/recipe/1'),
        isFalse,
      );
      expect(parseRecipeLink(mini), isNull);
      expect(kWechatMiniProgramLinkHint, '这是微信小程序短链，请改用截图识别或网页链接');
    });
  });

  group('拆数量', () {
    test('适量 / 少许：没有数字，词本身进单位', () {
      final a = parseLinkAmount('适量');
      expect(a.qty, isNull);
      expect(a.unit, '适量');
      final b = parseLinkAmount('少许');
      expect(b.qty, isNull);
      expect(b.unit, '少许');
    });

    test('1根 / 2个 / 6朵 这种数字 + 单位', () {
      expect(parseLinkAmount('1根').qty, 1);
      expect(parseLinkAmount('1根').unit, '根');
      expect(parseLinkAmount('2个').qty, 2);
      expect(parseLinkAmount('6朵').qty, 6);
      expect(parseLinkAmount('6朵').unit, '朵');
    });

    test('区间取下限，和截图识别一个口径', () {
      final r = parseLinkAmount('3-4勺');
      expect(r.qty, 3);
      expect(r.unit, '勺');
      final r2 = parseLinkAmount('2~3片');
      expect(r2.qty, 2);
      expect(r2.unit, '片');
    });

    test('中文数字与括号说明', () {
      expect(parseLinkAmount('半勺').qty, 0.5);
      expect(parseLinkAmount('半勺').unit, '勺');
      final b = parseLinkAmount('1点点（有点底味就行）');
      expect(b.qty, 1);
      expect(b.unit, '点点');
    });
  });

  group('解析真实页面', () {
    late String html;
    late LinkRecipeDraft draft;

    setUpAll(() {
      html = File('test/fixtures/xiachufang_103924989.html').readAsStringSync();
      final d = parseXiachufangHtml(html, rules: IngredientRuleSet.builtin);
      expect(d, isNotNull);
      draft = d!;
    });

    test('菜名', () {
      expect(draft.name, '别找了，这才是【鱼香肉丝】百试百灵的方子！');
    });

    test('用料 7 条：名字、数量、单位都对得上', () {
      expect(draft.ingredients.length, 7);
      final rows = {
        for (final i in draft.ingredients)
          i.name: '${i.qty ?? ''}|${i.unit ?? ''}',
      };
      expect(rows['瘦肉丝'], '|适量');
      expect(rows['红萝卜'], '1.0|根');
      expect(rows['青椒'], '2.0|个');
      expect(rows['木耳'], '6.0|朵');
      expect(rows['葱'], '1.0|小段');
      expect(rows['【万能鱼香汁】'], '1.0|份');
      expect(rows['【腌肉料】'], '1.0|份');
    });

    test('用料分组走现有规则：葱归辅料，其余归主料', () {
      final byName = {for (final i in draft.ingredients) i.name: i.group};
      expect(byName['葱'], '辅料');
      expect(byName['瘦肉丝'], '主料');
      expect(byName['红萝卜'], '主料');
    });

    test('步骤 15 步，顺序与正文一致', () {
      expect(draft.steps.length, 15);
      expect(draft.steps[0].text, contains('准备好的食材有'));
      expect(draft.steps[0].text, contains('【万能鱼香汁】'));
      expect(draft.steps[1].text, '热锅凉油，肉丝滑熟，盛出备用。');
      expect(draft.steps[2].text, contains('凉油下葱块'));
      expect(draft.steps[13].text, contains('鱼香肉丝做好啦'));
      expect(draft.steps[14].text, contains('做菜愉快'));
    });

    test('每一步都配到了自己的图，且升到了大图规格', () {
      for (final s in draft.steps) {
        expect(s.imageUrl, isNotNull);
        expect(s.imageUrl, startsWith('https://i2.chuimg.com/'));
        expect(s.imageUrl, contains('/w/1280/h/960/'));
      }
      // 步骤 2 的图（归档页里的文件名是 89d13…）
      expect(
        draft.steps[1].imageUrl,
        contains('89d13db06cbf40b38ce2c8239fdcd461'),
      );
      // 不同步骤不能是同一张图
      expect(
        draft.steps.take(14).map((s) => s.imageUrl).toSet().length,
        greaterThan(10),
      );
    });

    test('封面图升到了大图规格', () {
      expect(draft.coverImageUrl, isNotNull);
      expect(draft.coverImageUrl, contains('25c7a84b3e494c3499267d00941d2c1f'));
      expect(draft.coverImageUrl, contains('/w/1280/h/1040/'));
    });

    test('小贴士', () {
      expect(draft.tips, startsWith('好吃的鱼香肉丝，出红油才算成功'));
      expect(draft.tips, isNot(contains('<p')));
    });
  });

  group('改版容错', () {
    test('说明只在 __NUXT__ 里也能读出来', () {
      const h =
          '<h1 class="recipe-name">测试菜</h1>'
          '<script>window.__NUXT__={data:[{recipe:{desc:"第一行\\n第二行\\u002F尾"}}]}</script>';
      final d = parseXiachufangHtml(h);
      expect(d, isNotNull);
      expect(d!.name, '测试菜');
      expect(d.description, '第一行\n第二行/尾');
    });

    test('名字和数量紧贴着输出也能拆', () {
      const h =
          '<h1 class="recipe-name">测试菜</h1>'
          '<section id="ings"><a class="ing">瘦肉丝适量</a>'
          '<a class="ing">老抽1勺</a></section>';
      final d = parseXiachufangHtml(h)!;
      expect(d.ingredients.length, 2);
      expect(d.ingredients[0].name, '瘦肉丝');
      expect(d.ingredients[0].unit, '适量');
      expect(d.ingredients[1].name, '老抽');
      expect(d.ingredients[1].qty, 1);
      expect(d.ingredients[1].unit, '勺');
    });

    test('没有 step 块时按 step-text 与图片顺序配对', () {
      const h =
          '<h1 class="recipe-name">测试菜</h1>'
          '<section id="steps">'
          '<img src="https://i2.chuimg.com/a.jpg?imageView2/1/w/800/h/600/q/90/format/jpg">'
          '<p class="step-text">第一步</p>'
          '<img src="https://i2.chuimg.com/b.jpg?imageView2/1/w/800/h/600/q/90/format/jpg">'
          '<p class="step-text">第二步</p>'
          '</section>';
      final d = parseXiachufangHtml(h)!;
      expect(d.steps.length, 2);
      expect(d.steps[0].text, '第一步');
      expect(d.steps[0].imageUrl, contains('i2.chuimg.com/a.jpg'));
      expect(d.steps[1].text, '第二步');
      expect(d.steps[1].imageUrl, contains('i2.chuimg.com/b.jpg'));
    });

    test('不是菜谱页（没有菜名）返回 null', () {
      expect(parseXiachufangHtml('<html><body>滑动验证</body></html>'), isNull);
      expect(parseXiachufangHtml(''), isNull);
    });
  });

  group('懒饭真实页面', () {
    test('4266 砂锅煲仔饭：菜名 / 封面 / 用料分组 / 步骤小贴士 / 诀窍点', () {
      final html = File('test/fixtures/lanfan_4266.html').readAsStringSync();
      final d = parseLanfanHtml(
        html,
        rules: IngredientRuleSet.builtin,
        sourceUrl: 'https://lanfanapp.com/recipe/4266/',
      );
      expect(d, isNotNull);
      final draft = d!;
      expect(draft.name, '砂锅煲仔饭');
      expect(draft.sourceUrl, 'https://lanfanapp.com/recipe/4266/');

      // 视频 poster 作为封面，升到 https + 大图规格，避开下载横幅
      expect(draft.coverImageUrl, isNotNull);
      expect(draft.coverImageUrl, startsWith('https://i2.chuimg.com/'));
      expect(draft.coverImageUrl, contains('fa9dac19144f475d9dcc9ccfc100f27f'));
      expect(draft.coverImageUrl, contains('/w/1280/h/1040/'));
      expect(draft.coverImageUrl, isNot(contains('ac4c7bee')));

      // 15 条用料：无分组 + 酱汁分组
      expect(draft.ingredients.length, 15);
      final rows = {
        for (final i in draft.ingredients)
          '${i.group}|${i.name}': '${i.qty ?? ''}|${i.unit ?? ''}',
      };
      expect(rows['主料|大米'], '120.0|g');
      expect(rows['主料|腊肠'], '2.0|根');
      expect(rows['辅料|葱花'], '|根据口味添加');
      expect(rows['调料|食用油'], '3.0|g');
      expect(rows['调料|蒜'], '1.0|瓣');
      expect(rows['调料|生抽'], '15.0|g');

      // 6 步；第 1 / 3 步带小贴士，拼在正文后面
      expect(draft.steps.length, 6);
      expect(draft.steps[0].text, contains('大米用水淘洗干净，浸泡10分钟以上。\n腊肠斜切片'));
      expect(draft.steps[0].text, contains('\n小贴士：大米与水的比例约为1:1.2'));
      expect(
        draft.steps[1].text,
        '小锅中倒油，放入蒜瓣、葱白小火炒香，'
        '倒入生抽、老抽、蚝油、糖、水煮开，滤出葱蒜备用。',
      );
      expect(draft.steps[1].text, isNot(contains('小贴士')));
      expect(draft.steps[2].text, contains('\n小贴士：砂锅不能骤然预热'));

      expect(draft.tips, startsWith('1、砂锅煮饭是很快的'));
      expect(draft.tips, contains('2、煲仔饭的难点'));
    });

    test('15043 浇汁豆腐：整页无用料分组时走现有规则兜底', () {
      final html = File('test/fixtures/lanfan_15043.html').readAsStringSync();
      final d = parseLanfanHtml(html, rules: IngredientRuleSet.builtin)!;
      expect(d.name, '浇汁豆腐');
      expect(d.ingredients.length, 12);
      final byName = {for (final i in d.ingredients) i.name: i};
      expect(byName['老豆腐']!.group, '主料');
      expect(byName['老豆腐']!.qty, 1);
      expect(byName['老豆腐']!.unit, '块');
      expect(byName['盐']!.group, '调料');
      expect(byName['盐']!.qty, 1);
      expect(byName['盐']!.unit, '小撮');
      expect(byName['食用油']!.group, '调料');
      expect(byName['食用油']!.qty, isNull);
      expect(byName['食用油']!.unit, '适量');
      expect(byName['生抽']!.qty, 1);
      expect(byName['生抽']!.unit, '小勺');
      expect(byName['盐A']!.qty, 2);
      expect(byName['盐A']!.unit, 'g');
      expect(d.steps.length, 2);
      expect(d.steps[0].text, contains('200度20分钟左右中途翻面'));
      expect(d.steps[1].text, contains('搅至浓稠'));
      expect(d.tips, '豆腐先用淡盐水浸泡,既能有效去除豆腥味,又能提前入味');
    });

    test('改版兜底：没有 ing-unit 结构时把整条 .ing 文本拆开', () {
      const h =
          '<h1 class="recipe-name">测试菜</h1>'
          '<section class="recipe-ings"><div class="ing-group">'
          '<div class="ing-group-name">腌料</div><div class="ing-group-ings">'
          '<div class="ing"><div class="ing-name">牛肉 200g</div></div>'
          '</div></div></section>'
          '<section class="steps"><div class="step">'
          '<div class="step-text">第一步</div></div></section>';
      final d = parseLanfanHtml(h)!;
      expect(d.ingredients.length, 1);
      expect(d.ingredients[0].name, '牛肉');
      expect(d.ingredients[0].qty, 200);
      expect(d.ingredients[0].unit, 'g');
      expect(d.ingredients[0].group, '调料');
    });

    test('不是菜谱页返回 null', () {
      expect(parseLanfanHtml(''), isNull);
      expect(parseLanfanHtml('<html><body>页面不存在</body></html>'), isNull);
    });
  });

  group('认豆果、美食杰与日日煮', () {
    test('豆果：移动站 / www / 不带 .html / 整段文案', () {
      expect(
        douguoRecipeId('https://m.douguo.com/cookbook/3361518.html'),
        '3361518',
      );
      expect(
        douguoRecipeId('https://www.douguo.com/cookbook/3361525'),
        '3361525',
      );
      expect(douguoRecipeId('douguo.com/recipe/3361520.html'), '3361520');
      expect(
        douguoRecipeId(
          '【豆果美食】黑松露黄油鸡 https://m.douguo.com/cookbook/3361525.html?f=share',
        ),
        '3361525',
      );
      // /recipe/imgs/... 是图片页，不是菜谱
      expect(
        douguoRecipeId('https://m.douguo.com/recipe/imgs/3361518'),
        isNull,
      );
      expect(
        douguoRecipeId('https://example.com/cookbook/3361518.html'),
        isNull,
      );
    });

    test('美食杰：移动站 / 旧域名 / html5 路径 / 整段文案', () {
      expect(
        meishiRecipeId(
          'https://m.meishi.cc/html5/zuofa/lanrenbanhongshaorou_5.html',
        ),
        'lanrenbanhongshaorou_5',
      );
      expect(
        meishiRecipeId(
          'https://m.meishij.net/html5/zuofa/congyoujuanbing_3.html?from=share',
        ),
        'congyoujuanbing_3',
      );
      expect(
        meishiRecipeId('www.meishij.net/zuofa/huajiafensi_5.html'),
        'huajiafensi_5',
      );
      expect(
        meishiRecipeId(
          '【美食杰】葱油卷饼 https://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html',
        ),
        'congyoujuanbing_3',
      );
      expect(meishiRecipeId('https://m.meishi.cc/caipudaquan/'), isNull);
      expect(meishiRecipeId('https://example.com/zuofa/a_1.html'), isNull);
    });

    test('日日煮：网页链接 / 繁体与英文 locale / 整段文案', () {
      expect(
        daydaycookRecipeId(
          'https://www.daydaycook.com/zh-Hans/recipe/traditional-three-red-minces-2-3-servings',
        ),
        'traditional-three-red-minces-2-3-servings',
      );
      expect(
        daydaycookRecipeId(
          'https://www.daydaycook.com/zh-Hant/recipe/banana-peanut-butter-toast?from=share',
        ),
        'banana-peanut-butter-toast',
      );
      expect(
        daydaycookRecipeId(
          'daydaycook.com/en/recipe/monk-fruit-lotus-root-soup',
        ),
        'monk-fruit-lotus-root-soup',
      );
      expect(
        daydaycookRecipeId(
          '【日日煮】传统红三剁 https://www.daydaycook.com/zh-Hans/recipe/traditional-three-red-minces-2-3-servings',
        ),
        'traditional-three-red-minces-2-3-servings',
      );
      expect(
        daydaycookRecipeId('https://www.daydaycook.com/zh-Hans/recipes'),
        isNull,
      );
      expect(
        daydaycookRecipeId('https://example.com/zh-Hans/recipe/abc'),
        isNull,
      );
    });

    test('parseRecipeLink 统一认五家，并给对应抓取地址', () {
      expect(
        parseRecipeLink('https://m.douguo.com/cookbook/3361518.html'),
        const RecipeLink(RecipeLinkSource.douguo, '3361518'),
      );
      expect(
        parseRecipeLink(
          'https://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html',
        ),
        const RecipeLink(RecipeLinkSource.meishi, 'congyoujuanbing_3'),
      );
      expect(
        parseRecipeLink(
          'https://www.daydaycook.com/zh-Hant/recipe/traditional-three-red-minces-2-3-servings',
        ),
        const RecipeLink(
          RecipeLinkSource.daydaycook,
          'traditional-three-red-minces-2-3-servings',
        ),
      );
      expect(
        recipeLinkUri(const RecipeLink(RecipeLinkSource.douguo, '3361518'))
            .toString(),
        'https://m.douguo.com/cookbook/3361518.html',
      );
      expect(
        recipeLinkUri(
          const RecipeLink(RecipeLinkSource.meishi, 'congyoujuanbing_3'),
        ).toString(),
        'http://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html',
      );
      expect(
        recipeLinkUri(
          const RecipeLink(
            RecipeLinkSource.daydaycook,
            'banana-peanut-butter-toast',
          ),
        ).toString(),
        'https://www.daydaycook.com/zh-Hans/recipe/banana-peanut-butter-toast',
      );
    });
  });

  group('豆果真实页面', () {
    test('3361518 莲藕花生排骨汤：菜名 / 简介 / 封面 / 用料 / 步骤 / 小贴士去推广', () {
      final html = File('test/fixtures/douguo_3361518.html').readAsStringSync();
      final d = parseDouguoHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '每一口都是秋冬的治愈—莲藕花生排骨汤（好运连连）');
      expect(d.description, startsWith('今天炖了一锅莲藕花生排骨汤'));
      expect(
        d.coverImageUrl,
        'https://cp1.douguo.com/upload/caiku/4/c/2/750_4c54ed8d8d907c4b80c90a5bfe62ed72.jpg',
      );

      expect(d.ingredients.length, 8);
      expect(d.ingredients[0].name, '排骨');
      expect(d.ingredients[0].qty, 300);
      expect(d.ingredients[0].unit, 'g');
      // 第二条是 <span class="catename">，不是 <a>
      expect(d.ingredients[1].name, '莲藕');
      expect(d.ingredients[1].qty, 1);
      expect(d.ingredients[1].unit, '节');
      expect(d.ingredients[2].name, '花生（干）');
      expect(d.ingredients[2].qty, 50);
      expect(d.ingredients[2].unit, 'g');
      expect(d.ingredients[4].name, '盐');
      expect(d.ingredients[4].qty, 1);
      expect(d.ingredients[4].unit, '小勺');
      expect(d.ingredients[7].name, '盐');
      expect(d.ingredients[7].qty, 2);
      expect(d.ingredients[7].unit, '小勺');

      expect(d.steps.length, 9);
      expect(d.steps[0].text, '准备食材。');
      expect(d.steps[0].imageUrl, isNotNull);
      expect(
        d.steps[0].imageUrl,
        startsWith('https://cp1.douguo.com/upload/caiku/'),
      );
      expect(d.steps.every((s) => s.imageUrl != null), isTrue);

      expect(d.tips, isNotNull);
      expect(d.tips, contains('小火慢炖'));
      expect(d.tips, contains('花生与莲藕搭配'));
      expect(d.tips, isNot(contains('做菜好吃都有技巧')));
      expect(d.tips, isNot(contains('大家搜索“豆果”')));
    });

    test('3361525 黑松露黄油鸡：用量写在名字里时自动拆开', () {
      final html = File('test/fixtures/douguo_3361525.html').readAsStringSync();
      final d = parseDouguoHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '黑松露黄油鸡');
      expect(d.ingredients.length, 10);

      expect(d.ingredients[0].name, '剔骨鸡腿');
      expect(d.ingredients[0].qty, 2);
      expect(d.ingredients[0].unit, '个');
      expect(d.ingredients[1].name, '洋葱');
      expect(d.ingredients[1].qty, 1);
      expect(d.ingredients[1].unit, '小块');
      expect(d.ingredients[3].name, '黑胡椒');
      expect(d.ingredients[3].qty, isNull);
      expect(d.ingredients[3].unit, '适量');
      expect(d.ingredients[7].name, '白葡萄酒');
      expect(d.ingredients[7].qty, 100);
      expect(d.ingredients[7].unit, 'ml');
      expect(d.ingredients[9].name, '盐');
      expect(d.ingredients[9].qty, isNull);
      expect(d.ingredients[9].unit, '适量');

      expect(d.steps.length, 8);
      expect(d.steps[0].text, '洋葱切丁备用');
      expect(d.steps[0].imageUrl, isNotNull);
      expect(d.tips, contains('白玉菇可换成口蘑'));
      expect(d.tips, isNot(contains('做菜好吃都有技巧')));
    });

    test('不是菜谱页返回 null', () {
      expect(parseDouguoHtml(''), isNull);
      expect(parseDouguoHtml('<html><body>页面不存在</body></html>'), isNull);
    });
  });

  group('美食杰真实页面', () {
    test('lanrenbanhongshaorou_5 懒人版红烧肉：基础字段 / 用料 / 步骤 / 无小贴士', () {
      final html = File('test/fixtures/meishi_lanrenbanhongshaorou_5.html')
          .readAsStringSync();
      final d = parseMeishiHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '懒人版红烧肉');
      expect(d.description, '懒人版红烧肉做法，你学会了吗？');
      expect(
        d.coverImageUrl,
        'http://st-cn.meishi.cc/r/102/131/13407852/s13407852_156576296693923.jpg',
      );

      expect(d.ingredients.length, 6);
      expect(d.ingredients[0].name, '五花肉');
      expect(d.ingredients[0].qty, isNull);
      expect(d.ingredients[0].unit, '适量');
      expect(d.ingredients[2].name, '五花肉调料包');
      expect(d.ingredients[2].qty, 1);
      expect(d.ingredients[2].unit, '袋');

      expect(d.steps.length, 4);
      expect(d.steps[0].text, '五花肉切块，冷水下锅加料酒焯水捞出');
      expect(d.steps[0].imageUrl, isNotNull);
      expect(d.steps[0].imageUrl, contains('n_156575325115972.jpg'));
      expect(d.steps.every((s) => s.imageUrl != null), isTrue);
      expect(d.tips, isNull);
    });

    test('congyoujuanbing_3 葱油卷饼：跳过 3 个分组标题，保留分组和小贴士', () {
      final html = File('test/fixtures/meishi_congyoujuanbing_3.html')
          .readAsStringSync();
      final d = parseMeishiHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '葱油卷饼');
      expect(d.description, contains('早餐还去外面小摊买吗'));
      expect(
        d.coverImageUrl,
        'http://st-cn.meishi.cc/r/57/175/8481307/s8481307_152281926463512.jpg',
      );

      expect(d.ingredients.length, 10);
      expect(
        d.ingredients.any(
          (i) => i.name.contains('主面团') || i.name == '油酥' || i.name == '夹料',
        ),
        isFalse,
      );
      expect(d.ingredients[0].name, '面粉');
      expect(d.ingredients[0].qty, 400);
      expect(d.ingredients[0].unit, '克');
      expect(d.ingredients[0].group, '主料');
      // 油酥分组 → 调料
      expect(d.ingredients[3].name, '玉米油');
      expect(d.ingredients[3].qty, 40);
      expect(d.ingredients[3].unit, '克');
      expect(d.ingredients[3].group, '调料');
      expect(d.ingredients[4].name, '面粉（油酥）');
      expect(d.ingredients[4].group, '调料');
      // 夹料分组 → 辅料
      expect(d.ingredients[6].name, '生菜');
      expect(d.ingredients[6].group, '辅料');
      expect(d.ingredients[7].name, '蒜蓉酱');
      expect(d.ingredients[7].group, '辅料');

      expect(d.steps.length, 25);
      expect(d.steps[0].text, '将面粉称量好，慢慢加热热水，快速搅拌均匀，再加入冷水');
      expect(d.steps[0].imageUrl, isNotNull);
      expect(d.steps[0].imageUrl, startsWith('http://st-cn.meishi.cc/rs/'));
      expect(d.steps[0].imageUrl, contains('n8481307_152281950713429.jpg'));
      expect(d.steps[24].text, '成品');
      expect(d.steps.every((s) => s.imageUrl != null), isTrue);

      expect(d.tips, '面团非常粘手，所以揉至看不到干粉即可，醒发之后再次揉就会光滑的');
    });

    test('不是菜谱页返回 null', () {
      expect(parseMeishiHtml(''), isNull);
      expect(parseMeishiHtml('<html><body>页面不存在</body></html>'), isNull);
    });
  });

  group('日日煮真实页面', () {
    test('传统红三剁：双布局只取一份 / 用料 / 步骤 / 封面解 next/image', () {
      final html = File('test/fixtures/daydaycook_three_red_minces.html')
          .readAsStringSync();
      final d = parseDaydaycookHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '传统红三剁');
      expect(d.description, startsWith('带云南的土产回去'));
      expect(
        d.coverImageUrl,
        startsWith('https://cdn.sanity.io/images/0ue7ztht/production/'),
      );
      expect(
        d.coverImageUrl,
        contains('2bc5f8c473689c82cdae43996c04496a75866bd3'),
      );
      expect(d.coverImageUrl, contains('w=1920'));

      expect(d.ingredients.length, 9);
      expect(d.ingredients[0].name, '猪里脊肉');
      expect(d.ingredients[0].qty, 200);
      expect(d.ingredients[0].unit, 'g');
      expect(d.ingredients[0].group, '主料');
      expect(d.ingredients[1].name, '西红柿');
      expect(d.ingredients[1].qty, 2);
      expect(d.ingredients[1].unit, '个');
      expect(d.ingredients[2].name, '红尖椒');
      expect(d.ingredients[2].qty, 1);
      expect(d.ingredients[2].unit, '条');
      expect(d.ingredients[3].name, '青尖椒');
      expect(d.ingredients[3].unit, '个');
      expect(d.ingredients[5].name, '大蒜');
      expect(d.ingredients[5].qty, 3);
      expect(d.ingredients[5].unit, '个');
      expect(d.ingredients[6].name, '盐');
      expect(d.ingredients[6].qty, 10);
      expect(d.ingredients[6].unit, 'g');
      expect(d.ingredients[6].group, '调料');
      expect(d.ingredients[7].name, '料酒');
      expect(d.ingredients[7].qty, 4);
      expect(d.ingredients[7].unit, '汤匙');
      expect(d.ingredients[7].group, '调料');
      expect(d.ingredients[8].name, '水淀粉');
      expect(d.ingredients[8].qty, isNull);
      expect(d.ingredients[8].unit, isNull);

      expect(d.steps.length, 13);
      expect(d.steps[0].text, '青、红尖椒切碎');
      expect(d.steps[0].imageUrl, isNotNull);
      expect(
        d.steps[0].imageUrl,
        contains('4dd5ee467ba0858127a2e24752a22da8dcd581c0'),
      );
      expect(d.steps[0].imageUrl, isNot(contains('/_next/image')));
      expect(d.steps[12].text, '然后加入炒好的肉末，炒匀即可。');
      expect(d.steps.every((s) => s.imageUrl != null), isTrue);
      expect(d.tips, isNull);
    });

    test('香蕉花生酱多士：用量为空 / 步骤 6 步', () {
      final html = File('test/fixtures/daydaycook_banana_toast.html')
          .readAsStringSync();
      final d = parseDaydaycookHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '香蕉花生酱多士');
      expect(d.description, contains('超简易亲子食谱'));
      expect(d.coverImageUrl, startsWith('https://cdn.sanity.io/'));

      expect(d.ingredients.length, 3);
      expect(d.ingredients[0].name, '白面包');
      expect(d.ingredients[0].qty, 2);
      expect(d.ingredients[0].unit, '片');
      expect(d.ingredients[1].name, '香蕉');
      expect(d.ingredients[1].qty, isNull);
      expect(d.ingredients[2].name, '花生酱');
      expect(d.ingredients[2].qty, 1);
      expect(d.ingredients[2].unit, '汤匙');

      expect(d.steps.length, 6);
      expect(d.steps[0].text, '香蕉，面包和花生酱');
      expect(d.steps[5].text, '可以搭配牛奶食用');
      expect(d.steps.every((s) => s.imageUrl != null), isTrue);
    });

    test('不是菜谱页返回 null', () {
      expect(parseDaydaycookHtml(''), isNull);
      expect(parseDaydaycookHtml('<html><body>页面不存在</body></html>'), isNull);
    });
  });

  group('小红书链接与最小原型解析', () {
    const noteId = '65f0a1b2c3d4e5f60718293a';

    test('短链 / 长链 / 探索页 / 主页笔记路径都能认，保留完整参数', () {
      const short = 'https://xhslink.com/o/abc123XYZ';
      expect(xiaohongshuShareUrl('【小红书】番茄牛腩饭 ' + short + ' 复制打开'), short);
      expect(parseXiaohongshuLink(short)?.source, RecipeLinkSource.xiaohongshu);
      expect(parseXiaohongshuLink(short)?.rawUrl, short);

      const long =
          'https://www.xiaohongshu.com/explore/' +
          noteId +
          '?xsec_token=ABCdef123&xsec_source=pc_share';
      final parsed = parseXiaohongshuLink('推荐 ' + long + '，快看');
      expect(parsed, isNotNull);
      expect(parsed!.source, RecipeLinkSource.xiaohongshu);
      expect(parsed.id, noteId);
      expect(parsed.rawUrl, long);
      expect(recipeLinkUri(parsed).toString(), long);

      expect(
        parseXiaohongshuLink(
          'https://www.xiaohongshu.com/discovery/item/' +
              noteId +
              '?xsec_token=t1',
        )?.id,
        noteId,
      );
      expect(
        parseXiaohongshuLink(
          'https://www.xiaohongshu.com/user/profile/5f0000000000000000000001/' +
              noteId +
              '?xsec_token=t2',
        )?.id,
        noteId,
      );
      expect(
        parseXiaohongshuLink('https://xhslink.cn/a/xyz789')?.rawUrl,
        'https://xhslink.cn/a/xyz789',
      );
      expect(
        parseXiaohongshuLink('xhslink.com/o/noscheme1')?.rawUrl,
        'https://xhslink.com/o/noscheme1',
      );
    });

    test('个人主页 / 别的站 / 空文本认不出', () {
      expect(
        parseXiaohongshuLink(
          'https://www.xiaohongshu.com/user/profile/5f0000000000000000000001',
        ),
        isNull,
      );
      expect(
        parseXiaohongshuLink('https://example.com/explore/' + noteId),
        isNull,
      );
      expect(parseXiaohongshuLink(''), isNull);
    });

    test('真实结构夹具：优先读 __INITIAL_STATE__ 的标题 / 完整正文 / 封面，并抽出正文用料步骤', () {
      final html = File('test/fixtures/xiaohongshu_note.html')
          .readAsStringSync();
      final d = parseXiaohongshuHtml(
        html,
        sourceUrl: 'https://www.xiaohongshu.com/explore/' + noteId,
      );
      expect(d, isNotNull);
      expect(d!.name, '电饭煲番茄牛腩饭');
      expect(d.description, contains('零失败的快手焖饭'));
      expect(d.description, contains('牛腩 300g'));
      expect(d.description, contains('1. 牛腩切块焯水'));
      expect(
        d.coverImageUrl,
        'https://sns-webpic-qc.xhscdn.com/202612/main-cover.jpg',
      );
      expect(d.galleryImageUrls, [
        'https://sns-webpic-qc.xhscdn.com/202612/main-cover.jpg',
        'https://sns-webpic-qc.xhscdn.com/202612/step-1.jpg',
      ]);
      expect(d.isVideo, isFalse);
      expect(d.ingredients.map((e) => e.name).toList(), ['牛腩', '番茄', '大米']);
      expect(d.ingredients[0].qty, 300);
      expect(d.ingredients[0].unit, 'g');
      expect(d.ingredients[1].qty, 2);
      expect(d.steps.map((e) => e.text).toList(), [
        '牛腩切块焯水',
        '番茄炒出汁',
        '全部倒进电饭煲按煮饭键',
      ]);
      expect(d.tips, isNull);
    });

    test('视频笔记带 video 标记，仅保留封面不解析视频流', () {
      const html =
          '<html><head></head><body><script>'
              'window.__INITIAL_STATE__ = {"note":{"noteDetailMap":{"' +
          noteId +
          '":{"note":{"noteId":"' +
          noteId +
          '","type":"video","title":"视频菜谱","desc":"视频做法","imageList":[{"urlDefault":"https://sns-webpic-qc.xhscdn.com/cover.jpg"}],"video":{"media":{"stream":{"h264":[{"masterUrl":"http://sns-video-v6.xhscdn.com/stream/1/test.mp4?sign=abc"}]}}}}}}};'
              '</script></body></html>';
      final d = parseXiaohongshuHtml(html);
      expect(d, isNotNull);
      expect(d!.isVideo, isTrue);
      expect(d.galleryImageUrls, [
        'https://sns-webpic-qc.xhscdn.com/cover.jpg',
      ]);
    });

    test('正文里带「材料 / 步骤」的图文笔记直接抽出用料和步骤', () {
      const html =
          '<html><head></head><body><script>'
              'window.__INITIAL_STATE__ = {"note":{"noteDetailMap":{"' +
          noteId +
          '":{"note":{"noteId":"' +
          noteId +
          '","type":"normal","title":"番茄炒蛋","desc":"番茄炒蛋\\n\\n1、材料：\\n四个鸡蛋\\n两个番茄\\n两根葱\\n\\n2、步骤：\\n1、番茄切块，鸡蛋打散\\n2、热锅倒油倒入蛋液\\n3、倒回番茄翻炒出锅","imageList":[]}}}}};'
              '</script></body></html>';
      final d = parseXiaohongshuHtml(html);
      expect(d, isNotNull);
      expect(d!.ingredients.map((e) => e.name).toList(), ['鸡蛋', '番茄', '葱']);
      expect(d.ingredients[0].qty, 4);
      expect(d.ingredients[0].unit, '个');
      expect(d.ingredients[1].qty, 2);
      expect(d.steps.map((e) => e.text).toList(), [
        '番茄切块，鸡蛋打散',
        '热锅倒油倒入蛋液',
        '倒回番茄翻炒出锅',
      ]);
    });

    test('state 里含 undefined / 缺图时仍能解析，并有 meta 兜底', () {
      const stateHtml =
          '<html><head>'
              '<meta property="og:title" content="meta 标题 - 小红书">'
              '<meta property="og:description" content="meta 正文">'
              '<meta property="og:image" content="http://sns-webpic-qc.xhscdn.com/cover.jpg">'
              '</head><body><script>'
              'window.__INITIAL_STATE__ = {"note":{"noteDetailMap":{"' +
          noteId +
          '":{"note":{"noteId":"' +
          noteId +
          '","title":"state 标题","desc":undefined,"imageList":[]}}}}};'
              '</script></body></html>';
      final d = parseXiaohongshuHtml(stateHtml);
      expect(d, isNotNull);
      expect(d!.name, 'state 标题');
      expect(d.description, 'meta 正文');
      expect(d.coverImageUrl, 'https://sns-webpic-qc.xhscdn.com/cover.jpg');

      const metaOnly =
          '<html><head>'
          '<meta property="og:title" content="只有 meta 的笔记 - 小红书">'
          '<meta name="description" content="只有摘要也能先落到正文">'
          '<meta property="og:image" content="//sns-webpic-qc.xhscdn.com/meta-cover.jpg">'
          '</head><body></body></html>';
      final m = parseXiaohongshuHtml(metaOnly);
      expect(m, isNotNull);
      expect(m!.name, '只有 meta 的笔记');
      expect(m.description, '只有摘要也能先落到正文');
      expect(
        m.coverImageUrl,
        'https://sns-webpic-qc.xhscdn.com/meta-cover.jpg',
      );
    });

    test('完整 state 夹带 new Set 等 JS 语法时仍能挖出 noteDetailMap，封面跳过站点 logo', () {
      const html =
          '<html><head>'
              '<meta property="og:title" content="meta 标题 - 小红书">'
              '<meta property="og:image" content="//picasso-static.xiaohongshu.com/fe-platform/logo.png">'
              '<meta property="og:image" content="//sns-webpic-qc.xhscdn.com/real-cover.jpg">'
              '</head><body><script>'
              'window.__INITIAL_STATE__ = {"global":{"pendingNoteIds":new Set([])},"note":{"noteDetailMap":{"' +
          noteId +
          '":{"currentTime":1,"note":{"noteId":"' +
          noteId +
          '","title":"真页 state 标题","desc":"真页正文","imageList":[{"urlDefault":"http:\\u002F\\u002Fsns-webpic-qc.xhscdn.com\\u002Ffrom-state.jpg"}]}}}}};'
              '</script></body></html>';
      final d = parseXiaohongshuHtml(html);
      expect(d, isNotNull);
      expect(d!.name, '真页 state 标题');
      expect(d.description, '真页正文');
      expect(
        d.coverImageUrl,
        'https://sns-webpic-qc.xhscdn.com/from-state.jpg',
      );

      const metaOnly =
          '<html><head>'
          '<meta property="og:title" content="只有 logo 和真图的 meta - 小红书">'
          '<meta property="og:description" content="正文">'
          '<meta property="og:image" content="//picasso-static.xiaohongshu.com/fe-platform/logo.png">'
          '<meta property="og:image" content="//sns-webpic-qc.xhscdn.com/meta-real.jpg">'
          '</head><body></body></html>';
      final m = parseXiaohongshuHtml(metaOnly);
      expect(m, isNotNull);
      expect(
        m!.coverImageUrl,
        'https://sns-webpic-qc.xhscdn.com/meta-real.jpg',
      );
    });

    test('登录页 / 空页面 / 无标题正文返回 null', () {
      expect(parseXiaohongshuHtml(''), isNull);
      expect(
        parseXiaohongshuHtml(
          '<html><head><title>登录 - 小红书</title>'
          '<meta property="og:title" content="登录 - 小红书"></head>'
          '<body>扫码验证</body></html>',
        ),
        isNull,
      );
      expect(parseXiaohongshuHtml('<html><body>页面不存在</body></html>'), isNull);
    });

    test('404 / 权限受限页不把推荐卡片标题当成笔记', () {
      const html =
          '<html><head>'
          '<title>用万能旅行拍照姿势美美出片 - 小红书</title>'
          '<meta property="og:title" content="用万能旅行拍照姿势美美出片 - 小红书">'
          '</head><body>当前笔记暂时无法浏览'
          '<a href="/explore/other">用万能旅行拍照姿势美美出片</a></body></html>';
      expect(
        parseXiaohongshuHtml(
          html,
          sourceUrl: 'https://www.xiaohongshu.com/404/sec_xxx?error_code=300031&error_msg=当前笔记暂时无法浏览',
        ),
        isNull,
      );
      expect(
        parseXiaohongshuHtml(
          '<html><head><meta property="og:title" content="推荐 - 小红书"></head>'
          '<body>当前内容因权限或已被删除，无法查看</body></html>',
        ),
        isNull,
      );
      expect(
        isXiaohongshuUnavailableHtml(
          '',
          sourceUrl: 'https://www.xiaohongshu.com/404/sec_1?error_code=300031',
        ),
        isTrue,
      );
      expect(
        isXiaohongshuUnavailableHtml(
          '<html><head><meta property="og:title" content="正常菜谱 - 小红书"></head>'
          '<body>番茄炒蛋</body></html>',
          sourceUrl: 'https://www.xiaohongshu.com/explore/65f0a1b2',
        ),
        isFalse,
      );
    });
  });
}
