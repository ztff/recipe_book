import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/paths.dart';
import '../core/pinyin.dart';
import 'db.dart';

/// 一道菜谱的局域网传输格式：菜谱字段 + 食材 + 步骤 + 图片（base64）。
///
/// 只带「菜谱本身」：做过几次、评分这些本机的记录不跟着走，
/// 免得把别人的口味偏好混进来。

/// 单张图上限：8MB 原文件（base64 后约 11MB），超过就不带图，别让一条消息卡住。
const int _maxImageBytes = 8 * 1024 * 1024;

/// 一条菜谱最多带几张图（封面 + 步骤图合计）。
///
/// 1.7.48 加的：以前只限单张大小、不限张数，一条 8MB 的请求里塞几十张图
/// 就能把手机存储写满。20 张对「截图识别 + 自己拍照」的正常用法够用。
const int kMaxIncomingImages = 20;

Map<String, dynamic>? encodeRecipeForShare(AppDb db, int recipeId) {
  final d = db.detail(recipeId);
  if (d == null) return null;
  final r = d.recipe;
  return {
    'v': 1,
    'name': r.name,
    'description': r.description,
    'cuisine': r.cuisine,
    'taste': r.taste,
    'difficulty': r.difficulty,
    'minutes': r.minutes,
    'servings': r.servings,
    'tips': r.tips,
    'tags': r.tags,
    // 手动定过的荤/素/主食跟着走，不然对方收到就退回自动判定
    'kind': r.kind,
    'cover': _readImage(r.imagePath),
    'ingredients': [
      for (final i in d.ingredients)
        {'name': i.name, 'grp': i.grp, 'qty': i.qty, 'unit': i.unit},
    ],
    'steps': [
      for (final s in d.steps)
        {'text': s.text, 'timer': s.timerSeconds, 'image': _readImage(s.imagePath)},
    ],
  };
}

String? _readImage(String? fileName) {
  if (fileName == null || fileName.isEmpty) return null;
  try {
    final f = File(imageFullPath(fileName));
    if (!f.existsSync()) return null;
    if (f.lengthSync() > _maxImageBytes) return null;
    return base64Encode(f.readAsBytesSync());
  } catch (_) {
    return null;
  }
}

/// 把收到的菜谱存进库。重名自动加后缀，图片落盘后改名。
/// 名字是空的、或者根本不像一份菜谱，直接抛错让发送端看到原因。
///
/// 1.7.48 起这里是异步的：图片解码 + 落盘搬到后台 isolate，不再卡主线程。
/// 顺序也改了——先把文字部分解析校验完、确认不是坏包，才动图片，
/// 免得一个必然失败的请求在磁盘上留一堆孤儿图。
Future<({int id, String name})> saveIncomingRecipe(
  AppDb db,
  Map<String, dynamic> json,
) async {
  final rawName = (json['name'] as String?)?.trim() ?? '';
  if (rawName.isEmpty) throw const FormatException('收到的菜谱没有名字');

  final parsedSteps = <({String text, int? timer, String? image})>[];
  final rawSteps = json['steps'];
  if (rawSteps is List) {
    for (final s in rawSteps) {
      if (s is! Map) continue;
      final text = (s['text'] as String?)?.trim() ?? '';
      if (text.isEmpty) continue;
      parsedSteps.add((
        text: text,
        timer: (s['timer'] as num?)?.toInt(),
        image: s['image'] is String && (s['image'] as String).isNotEmpty
            ? s['image'] as String
            : null,
      ));
    }
  }

  final parsedIngredients = <({String name, String grp, double? qty, String? unit})>[];
  final rawIngredients = json['ingredients'];
  if (rawIngredients is List) {
    for (final i in rawIngredients) {
      if (i is! Map) continue;
      final n = (i['name'] as String?)?.trim() ?? '';
      if (n.isEmpty) continue;
      final grp = (i['grp'] as String?)?.trim() ?? '';
      final unit = (i['unit'] as String?)?.trim() ?? '';
      parsedIngredients.add((
        name: n,
        grp: grp.isEmpty ? '主料' : grp,
        qty: (i['qty'] as num?)?.toDouble(),
        unit: unit.isEmpty ? null : unit,
      ));
    }
  }

  if (parsedIngredients.isEmpty && parsedSteps.isEmpty) {
    throw const FormatException('收到的菜谱是空的');
  }

  final images = _ImageWriter();
  final cover = await images.write(json['cover']);
  final steps = <DraftStep>[];
  for (final s in parsedSteps) {
    steps.add(DraftStep(
      text: s.text,
      timerSeconds: s.timer,
      imagePath: await images.write(s.image),
    ));
  }

  final tags = <String>[];
  final rawTags = json['tags'];
  if (rawTags is List) {
    for (final t in rawTags) {
      if (t is String && t.trim().isNotEmpty) tags.add(t.trim());
    }
  }

  final name = _uniqueName(db, rawName);
  final id = db.saveRecipe(
    RecipeDraft(
      name: name,
      description: _str(json['description']),
      cuisine: _str(json['cuisine']) ?? '家常',
      taste: _str(json['taste']) ?? '咸鲜',
      difficulty: ((json['difficulty'] as num?)?.toInt() ?? 1).clamp(1, 5),
      minutes: ((json['minutes'] as num?)?.toInt() ?? 30).clamp(1, 600),
      servings: ((json['servings'] as num?)?.toInt() ?? 2).clamp(1, 20),
      imagePath: cover,
      tips: _str(json['tips']),
      tags: tags,
      kind: _str(json['kind']) ?? '',
      ingredients: [
        for (final i in parsedIngredients)
          DraftIngredient(name: i.name, grp: i.grp, qty: i.qty, unit: i.unit),
      ],
      steps: steps,
    ),
    searchKey(name),
  );
  return (id: id, name: name);
}

String? _str(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

String _uniqueName(AppDb db, String base) {
  final taken = db.allRecipes().map((r) => r.name).toSet();
  if (!taken.contains(base)) return base;
  for (var i = 2; i < 1000; i++) {
    final candidate = base + ' ' + i.toString();
    if (!taken.contains(candidate)) return candidate;
  }
  return base + ' ' + DateTime.now().millisecondsSinceEpoch.toString();
}

/// 收图：限张数、后台 isolate 解码落盘。
class _ImageWriter {
  int _count = 0;

  Future<String?> write(Object? b64) async {
    if (b64 is! String || b64.isEmpty) return null;
    if (_count >= kMaxIncomingImages) {
      throw const FormatException(
        '图片太多：一条菜谱最多 20 张，请分成两次发',
      );
    }
    _count++;
    final dir = appImageDir.path;
    return Isolate.run(() {
      final bytes = base64Decode(b64);
      if (bytes.length > _maxImageBytes) return null;
      final n = const Uuid().v4() + '.jpg';
      File(p.join(dir, n)).writeAsBytesSync(bytes, flush: true);
      return n;
    });
  }
}
