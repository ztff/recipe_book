import 'dart:convert';
import 'dart:io';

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
({int id, String name}) saveIncomingRecipe(
  AppDb db,
  Map<String, dynamic> json,
) {
  final rawName = (json['name'] as String?)?.trim() ?? '';
  if (rawName.isEmpty) throw const FormatException('收到的菜谱没有名字');
  final name = _uniqueName(db, rawName);

  final cover = _writeImage(json['cover']);
  final steps = <DraftStep>[];
  final rawSteps = json['steps'];
  if (rawSteps is List) {
    for (final s in rawSteps) {
      if (s is! Map) continue;
      final text = (s['text'] as String?)?.trim() ?? '';
      if (text.isEmpty) continue;
      steps.add(DraftStep(
        text: text,
        timerSeconds: (s['timer'] as num?)?.toInt(),
        imagePath: _writeImage(s['image']),
      ));
    }
  }
  final ingredients = <DraftIngredient>[];
  final rawIngs = json['ingredients'];
  if (rawIngs is List) {
    for (final i in rawIngs) {
      if (i is! Map) continue;
      final n = (i['name'] as String?)?.trim() ?? '';
      if (n.isEmpty) continue;
      final grp = (i['grp'] as String?)?.trim() ?? '';
      final unit = (i['unit'] as String?)?.trim() ?? '';
      ingredients.add(DraftIngredient(
        name: n,
        grp: grp.isEmpty ? '主料' : grp,
        qty: (i['qty'] as num?)?.toDouble(),
        unit: unit.isEmpty ? null : unit,
      ));
    }
  }
  if (ingredients.isEmpty && steps.isEmpty) {
    throw const FormatException('收到的菜谱是空的');
  }

  final tags = <String>[];
  final rawTags = json['tags'];
  if (rawTags is List) {
    for (final t in rawTags) {
      if (t is String && t.trim().isNotEmpty) tags.add(t.trim());
    }
  }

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
      ingredients: ingredients,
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

String? _writeImage(Object? b64) {
  if (b64 is! String || b64.isEmpty) return null;
  try {
    final bytes = base64Decode(b64);
    if (bytes.length > _maxImageBytes) return null;
    final n = const Uuid().v4() + '.jpg';
    File(imageFullPath(n)).writeAsBytesSync(bytes, flush: true);
    return n;
  } catch (_) {
    return null;
  }
}
