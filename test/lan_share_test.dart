import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/lan_share.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/lan_payload.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  late AppDb db;
  late Directory imgDir;

  setUpAll(() {
    imgDir = Directory.systemTemp.createTempSync('recipe_lan_test');
    appImageDir = imgDir;
    db = AppDb.memory();
    app.appDb = db;
  });

  setUp(() {
    db.wipeAll();
    for (final f in imgDir.listSync()) {
      f.deleteSync(recursive: true);
    }
  });

  /// 造一张假的「封面图」-- 内容是不是真 JPEG 不重要，只要字节能原样过去。
  String seedWithCover() {
    final bytes = List<int>.generate(2048, (i) => i % 251);
    File(imageFullPath('cover_src.jpg')).writeAsBytesSync(bytes);
    return 'cover_src.jpg';
  }

  test('编码再解码回来，菜谱、食材、步骤、图片都在', () async {
    final cover = seedWithCover();
    File(imageFullPath('step_src.jpg')).writeAsBytesSync(List<int>.filled(512, 7));
    db.saveRecipe(
      RecipeDraft(
        name: '糖醋里脊',
        description: '酸甜口',
        cuisine: '鲁菜',
        taste: '酸甜',
        minutes: 40,
        servings: 3,
        tips: '复炸更脆',
        tags: const ['硬菜', '小孩爱吃'],
        imagePath: cover,
        ingredients: [
          DraftIngredient(name: '里脊', qty: 400, unit: '克'),
          DraftIngredient(name: '番茄酱', qty: 3, unit: '汤匙', grp: '调料'),
        ],
        steps: [
          DraftStep(text: '切条腌制', timerSeconds: 600, imagePath: 'step_src.jpg'),
          DraftStep(text: '下锅炸'),
        ],
      ),
      'tangculiji',
    );

    final src = db.allRecipes().single;
    final payload = encodeRecipeForShare(db, src.id)!;
    expect(payload['name'], '糖醋里脊');
    expect((payload['ingredients'] as List).length, 2);
    expect((payload['steps'] as List).length, 2);
    expect(payload['cover'], isNotNull);

    final saved = await saveIncomingRecipe(db, payload);
    expect(saved.name, '糖醋里脊 2', reason: '本机原来的那道还在，收到的是新的一道');
    final got = db.detail(saved.id)!;
    expect(got.recipe.cuisine, '鲁菜');
    expect(got.recipe.servings, 3);
    expect(got.recipe.tags, ['硬菜', '小孩爱吃']);
    expect(got.ingredients.map((e) => e.name), ['里脊', '番茄酱']);
    expect(got.ingredients.last.grp, '调料');
    expect(got.steps.first.timerSeconds, 600);
    expect(got.steps.first.imagePath, isNotNull);
    // 图片内容是新的文件名，但字节要和原来一致
    expect(File(imageFullPath(got.recipe.imagePath!)).lengthSync(), 2048);
    expect(File(imageFullPath(got.steps.first.imagePath!)).lengthSync(), 512);
    expect(got.recipe.imagePath, isNot(cover), reason: '要存成新文件名，别覆盖本机的图');
  });

  test('手动定的荤/素/主食跟着分享出去，对方不用再自己猜', () async {
    db.saveRecipe(
      RecipeDraft(
        name: '自制汉堡',
        kind: '荤',
        ingredients: [DraftIngredient(name: '牛肉饼', qty: 1, unit: '块')],
        steps: [DraftStep(text: '煎')],
      ),
      'zizhihanbao',
    );
    final payload = encodeRecipeForShare(db, db.allRecipes().single.id)!;
    expect(payload['kind'], '荤');
    final got = db.detail((await saveIncomingRecipe(db, payload)).id)!;
    expect(got.recipe.kind, '荤');
  });

  test('重名的菜自动加编号', () async {
    final payload = {
      'name': '蛋炒饭',
      'ingredients': [
        {'name': '米饭', 'grp': '主料', 'qty': 1, 'unit': '碗'},
      ],
      'steps': [
        {'text': '炒'},
      ],
    };
    expect((await saveIncomingRecipe(db, payload)).name, '蛋炒饭');
    expect((await saveIncomingRecipe(db, payload)).name, '蛋炒饭 2');
    expect((await saveIncomingRecipe(db, payload)).name, '蛋炒饭 3');
  });

  test('空菜谱直接报错，不往库里塞垃圾', () async {
    await expectLater(
      saveIncomingRecipe(db, {'name': '', 'ingredients': [], 'steps': []}),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      saveIncomingRecipe(db, {'name': '空气', 'ingredients': [], 'steps': []}),
      throwsA(isA<FormatException>()),
    );
    expect(db.allRecipes(), isEmpty);
  });

  test('一条菜谱超过 20 张图直接拒收', () async {
    final steps = <Map<String, Object>>[
      for (var i = 0; i < kMaxIncomingImages; i++)
        {'text': '步骤 ' + i.toString(), 'image': base64Encode([1, 2, 3])},
    ];
    final payload = <String, Object?>{
      'name': '图特别多',
      'cover': base64Encode([4, 5, 6]),
      'ingredients': [
        {'name': '水', 'qty': 1, 'unit': '杯'},
      ],
      'steps': steps,
    };
    await expectLater(
      saveIncomingRecipe(db, payload),
      throwsA(isA<FormatException>()),
    );
    expect(db.allRecipes(), isEmpty, reason: '拒收就不能留半份数据');
  });

  test('真发一次：HTTP 送过去，对方落库', () async {
    final cover = seedWithCover();
    db.saveRecipe(
      RecipeDraft(
        name: '清蒸鱼',
        imagePath: cover,
        ingredients: [DraftIngredient(name: '鲈鱼', qty: 1, unit: '条')],
        steps: [DraftStep(text: '上锅蒸 8 分钟', timerSeconds: 480)],
      ),
      'qingzhengyu',
    );

    final rx = LanReceiver.instance;
    rx.save = (json) async => saveIncomingRecipe(db, json);
    rx.askAccept = (_) async => true;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);
    expect(rx.port, isNotNull);

    final payload = encodeRecipeForShare(db, db.allRecipes().single.id)!;
    await sendRecipeTo(
      FoundDevice(name: '测试机', host: '127.0.0.1', port: rx.port!),
      payload,
    );

    final names = db.allRecipes().map((r) => r.name).toList();
    expect(names, contains('清蒸鱼 2'), reason: '发送端这道菜还在，收到的自动加编号');
    final got = db.allRecipes().firstWhere((r) => r.name == '清蒸鱼 2');
    expect(db.detail(got.id)!.steps.single.timerSeconds, 480);
    expect(File(imageFullPath(got.imagePath!)).existsSync(), isTrue);
  });

  test('对方出错时，发送端能拿到原因', () async {
    final rx = LanReceiver.instance;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);
    rx.askAccept = (_) async => true;
    rx.save = (json) async => throw StateError('磁盘满了');
    await expectLater(
      sendRecipeTo(
        FoundDevice(name: '测试机', host: '127.0.0.1', port: rx.port!),
        {'name': '随便'},
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('没人点接收就不落库，发送端拿到「对方没有接收」', () async {
    final rx = LanReceiver.instance;
    rx.save = (json) async => saveIncomingRecipe(db, json);
    // 没注入 askAccept，等于「没有界面可问」
    rx.askAccept = null;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);

    await expectLater(
      sendRecipeTo(
        FoundDevice(name: '测试机', host: '127.0.0.1', port: rx.port!),
        {
          'name': '不该进来的菜',
          'ingredients': [
            {'name': '盐', 'qty': 1, 'unit': '克'},
          ],
          'steps': [
            {'text': '撒'},
          ],
        },
      ),
      throwsA(predicate((e) => e.toString().contains('没有接收'))),
    );
    expect(db.allRecipes(), isEmpty);
  });

  test('用户点了拒绝，同网的发送端也只会收到失败', () async {
    final rx = LanReceiver.instance;
    rx.save = (json) async => saveIncomingRecipe(db, json);
    rx.askAccept = (_) async => false;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);

    await expectLater(
      sendRecipeTo(
        FoundDevice(name: '测试机', host: '127.0.0.1', port: rx.port!),
        {
          'name': '被拒绝的菜',
          'ingredients': [
            {'name': '盐', 'qty': 1, 'unit': '克'},
          ],
          'steps': [
            {'text': '撒'},
          ],
        },
      ),
      throwsA(isA<Exception>()),
    );
    expect(db.allRecipes(), isEmpty);
  });

  test('/hello 只报应用名，不回设备名', () async {
    final rx = LanReceiver.instance;
    rx.askAccept = (_) async => true;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);

    final client = HttpClient();
    try {
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:' + rx.port!.toString() + '/hello'),
      );
      final res = await req.close();
      final body = jsonDecode(await res.transform(utf8.decoder).join())
          as Map<String, dynamic>;
      expect(body['app'], 'recipe_book');
      expect(body.containsKey('name'), isFalse);
    } finally {
      client.close(force: true);
    }
  });

  test('第一条还在读请求体时，第二条并发请求直接 429', () async {
    final rx = LanReceiver.instance;
    var askCount = 0;
    var saveCount = 0;
    rx.askAccept = (_) async {
      askCount++;
      return true;
    };
    rx.save = (json) async {
      saveCount++;
      return (id: 1, name: (json['name'] as String?) ?? '无名');
    };
    rx.onArrived = null;
    await rx.start(forceLoopback: true);
    addTearDown(rx.stop);

    final port = rx.port!;
    final payload = jsonEncode({
      'name': '慢请求',
      'ingredients': [
        {'name': '盐', 'qty': 1, 'unit': '克'},
      ],
      'steps': [
        {'text': '撒'},
      ],
    });
    final bytes = utf8.encode(payload);
    final cut = bytes.length ~/ 2;

    // 第一条请求只发一半 body，让接收端卡在 await _readBody(req)。
    final slow = await Socket.connect(InternetAddress.loopbackIPv4, port);
    addTearDown(() => slow.destroy());
    slow.add(utf8.encode(
      'POST /recipe HTTP/1.1\r\n'
      'Host: 127.0.0.1:$port\r\n'
      'Content-Type: application/json; charset=utf-8\r\n'
      'Content-Length: ${bytes.length}\r\n'
      'Connection: close\r\n\r\n',
    ));
    slow.add(bytes.sublist(0, cut));
    await slow.flush();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    // 第二条在第一条读完 body 前到达，必须被并发闸门挡掉。
    final client = HttpClient();
    try {
      final req = await client.postUrl(
        Uri.parse('http://127.0.0.1:$port/recipe'),
      );
      req.headers.contentType = ContentType.json;
      req.write(payload);
      final res = await req.close();
      expect(res.statusCode, 429);
      final body = jsonDecode(await res.transform(utf8.decoder).join())
          as Map<String, dynamic>;
      expect(body['error'], contains('正在接收另一条'));
    } finally {
      client.close(force: true);
    }
    expect(askCount, 0, reason: '第二条不该进入确认流程');
    expect(saveCount, 0, reason: '第二条不该落库');

    // 补完第一条 body：它应正常走完，且释放 _busy。
    slow.add(bytes.sublist(cut));
    await slow.flush();
    final response = await utf8.decoder.bind(slow).join().timeout(
      const Duration(seconds: 5),
    );
    expect(response, startsWith('HTTP/1.1 200'));
    expect(askCount, 1, reason: '只有第一条进入确认流程');
    expect(saveCount, 1, reason: '只有第一条落库');
  });
}
