import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/share_intake.dart';

void main() {
  group('sharedXiachufangLink', () {
    test('整段下厨房分享文案里能认出链接', () {
      const text = '别找了，这才是【鱼香肉丝】百试百灵的方子！ '
          '来自下厨房 https://m.xiachufang.com/recipe/103924989/ 点击查看';
      expect(sharedXiachufangLink(text), text);
    });

    test('纯链接也认', () {
      expect(
        sharedXiachufangLink('http://www.xiachufang.com/recipe/103924989/'),
        'http://www.xiachufang.com/recipe/103924989/',
      );
    });

    test('不是下厨房链接返回 null', () {
      expect(sharedXiachufangLink('今天吃什么 https://example.com/a'), isNull);
      expect(sharedXiachufangLink('下厨房首页 https://m.xiachufang.com/'), isNull);
      expect(sharedXiachufangLink(''), isNull);
      expect(sharedXiachufangLink('   '), isNull);
    });
  });

  group('sharedRecipeLink（下厨房 + 懒饭 + 豆果 + 美食杰 + 日日煮 + 小红书）', () {
    test('六家链接都能挑出来', () {
      const x = '【下厨房】鱼香肉丝 https://m.xiachufang.com/recipe/103924989/';
      const l = '【懒饭】甜蜜红薯牛奶 https://lanfanapp.com/recipe/1165/';
      const d = '【豆果美食】黑松露黄油鸡 https://m.douguo.com/cookbook/3361525.html';
      const m = '【美食杰】葱油卷饼 https://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html';
      const c = '【日日煮】传统红三剁 https://www.daydaycook.com/zh-Hans/recipe/traditional-three-red-minces-2-3-servings';
      const xs = '【小红书】电饭煲番茄牛腩饭 https://xhslink.com/o/abc123XYZ 复制打开';
      expect(sharedRecipeLink(x), x);
      expect(sharedRecipeLink(l), l);
      expect(sharedRecipeLink(d), d);
      expect(sharedRecipeLink(m), m);
      expect(sharedRecipeLink(c), c);
      expect(sharedRecipeLink(xs), xs);
      expect(
        sharedRecipeLink('https://lanfanapp.com/recipe/4266?share=1'),
        'https://lanfanapp.com/recipe/4266?share=1',
      );
    });

    test('微信小程序短链 / 别的站返回 null', () {
      expect(sharedRecipeLink('#小程序://下厨房/菜谱/abcdef'), isNull);
      expect(sharedRecipeLink('今天吃什么 https://example.com/a'), isNull);
      expect(sharedRecipeLink('   '), isNull);
    });
  });

  test('AndroidManifest 带系统分享入口（ACTION_SEND text/plain）', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.intent.action.SEND'));
    expect(manifest, contains('android.intent.category.DEFAULT'));
    expect(manifest, contains('android:mimeType="text/plain"'));
  });

  test('MainActivity 挂了 yg/share 通道并覆写 onNewIntent', () {
    final kt = File(
      'android/app/src/main/kotlin/com/yg/recipe_book/MainActivity.kt',
    ).readAsStringSync();
    expect(kt, contains('"yg/share"'));
    expect(kt, contains('override fun onNewIntent'));
    expect(kt, contains('getSharedText'));
    expect(kt, contains('"shared"'));
  });
}