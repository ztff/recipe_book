import 'dart:io';
import 'dart:math' as math;

import 'ingredient_rules.dart';
import 'link_fetch.dart';
import 'link_recipe.dart';
import 'ocr.dart';
import 'screenshot_parser.dart';

/// 把多张笔记图片的 OCR 结果按图片顺序纵向拼成一张「长图」布局。
///
/// 小红书图文笔记的用料 / 步骤常常被拆到多张图片里；现有截图解析器按
/// 一张长截图的坐标工作，这里把每张图的 y 坐标累加平移，图片之间留出
/// 明显的段间距，让它按同一套规则识别用料和步骤。
OcrLayout mergeXiaohongshuOcrLayouts(List<OcrLayout> layouts, {int gap = 80}) {
  final usable = layouts.where((l) => l.lines.isNotEmpty).toList();
  if (usable.isEmpty) {
    return const OcrLayout(lines: [], width: 1, height: 1);
  }
  var width = 1;
  var y = 0.0;
  final lines = <OcrLine>[];
  final dropped = <OcrLine>[];
  for (final layout in usable) {
    width = math.max(width, layout.width);
    final offset = y;
    for (final line in layout.lines) {
      lines.add(_shiftLine(line, offset));
    }
    for (final line in layout.droppedLines) {
      dropped.add(_shiftLine(line, offset));
    }
    y += layout.height + gap;
  }
  return OcrLayout(
    lines: lines,
    width: width,
    height: math.max(1, (y - gap).round()),
    droppedLines: dropped,
  );
}

OcrLine _shiftLine(OcrLine line, double offset) => OcrLine(
  text: line.text,
  top: line.top + offset,
  bottom: line.bottom + offset,
  left: line.left,
  right: line.right,
  score: line.score,
  minScore: line.minScore,
  tile: line.tile,
  alt: line.alt,
);

String _cleanTextLine(String raw) {
  var text = raw
      .trim()
      .replaceAll('<', '')
      .replaceAll('>', '')
      .replaceAll('＜', '')
      .replaceAll('＞', '')
      .trim();
  text = text.replaceAll(RegExp(r'^[·•\-—*]+'), '').trim();
  return text;
}

int _countChinese(String s) => RegExp(r'[\u4e00-\u9fa5]').allMatches(s).length;

String _textKey(String raw) {
  return _cleanTextLine(raw)
      .replaceAll(
        RegExp(r'''[\s，。、！？!?：:；;,.()（）\[\]【】《》<>「」『』“”'"\-—…~～@#]+'''),
        '',
      )
      .toLowerCase();
}

String _stripTrailingPunctuation(String text) {
  return text.replaceAll(RegExp(r'[、,，;；。.：:]+$'), '').trim();
}

bool _isValidIngredientName(String name) {
  final t = _stripTrailingPunctuation(name);
  if (t.isEmpty) return false;
  if (RegExp(r'^[\d０-９]').hasMatch(t)) return false;
  if (_countChinese(t) == 0) return false;
  const noise = {'量', '每', '克', '毫升', '个', '勺', '份', '人份'};
  return !noise.contains(t);
}
/// 小红书图文笔记跑图集 OCR：逐张下载图片、写到系统临时目录，调本地
/// PP-OCRv4，再把多张图的布局合并解析回草稿。最多处理 [maxImages] 张。
Future<LinkRecipeDraft> ocrXiaohongshuGallery(
  LinkRecipeDraft draft, {
  IngredientRuleSet? rules,
  int maxImages = 12,
  void Function(int index, int total)? onImage,
  void Function(int index, int total, int done, int intraTotal)? onProgress,
}) async {
  if (!ocrAvailable || draft.isVideo || draft.galleryImageUrls.isEmpty) {
    return draft;
  }
  final urls = draft.galleryImageUrls.length > maxImages
      ? draft.galleryImageUrls.sublist(0, maxImages)
      : draft.galleryImageUrls;
  Directory? tmp;
  final layouts = <OcrLayout>[];
  try {
    tmp = await Directory.systemTemp.createTemp('xhs_ocr_');
    for (var i = 0; i < urls.length; i++) {
      onImage?.call(i, urls.length);
      final bytes = await downloadLinkImage(urls[i]);
      if (bytes == null || bytes.isEmpty) continue;
      final file = File('${tmp.path}/img_$i.jpg');
      await file.writeAsBytes(bytes, flush: true);
      final layout = await recognizeLayout(
        file,
        onProgress: (done, total) =>
            onProgress?.call(i, urls.length, done, total),
      );
      if (layout != null && !layout.isEmpty) layouts.add(layout);
    }
  } catch (_) {
    // 单张下载/识别失败直接跳过；有哪张算哪张。
  } finally {
    try {
      await tmp?.delete(recursive: true);
    } catch (_) {}
  }
  if (layouts.isEmpty) return draft;
  return applyXiaohongshuGalleryOcr(draft, layouts, rules: rules);
}

/// 图文笔记里常见「一张图一道菜，左右两栏写 1~6 步」的卡片。
/// 先按栏读取再按步骤编号归并；普通单列截图仍走原来的长图解析。
LinkRecipeDraft applyXiaohongshuGalleryOcr(
  LinkRecipeDraft draft,
  List<OcrLayout> layouts, {
  IngredientRuleSet? rules,
}) {
  if (layouts.isEmpty) return draft;
  final cards = [for (final l in layouts) _extractGalleryCard(l)];
  if (cards.every((c) => c == null)) {
    return applyXiaohongshuOcr(draft, layouts, rules: rules);
  }
  final ingredients = <LinkIngredient>[];
  final steps = <LinkStep>[];
  final seenIng = <String>{};

  void appendIngredient(LinkIngredient ing) {
    final key = _textKey(ing.name);
    if (key.isEmpty || !seenIng.add(key)) return;
    ingredients.add(ing);
  }

  void appendStep(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    steps.add(LinkStep(text: clean, imageUrl: null));
  }

  for (var i = 0; i < layouts.length; i++) {
    final card = cards[i];
    if (card != null) {
      for (final s in card.steps) {
        appendStep(s);
      }
      for (final ing in card.ingredients) {
        appendIngredient(ing);
      }
      continue;
    }
    final layout = layouts[i];
    if (layout.lines.isEmpty) continue;
    final parsed = parseScreenRecipe(layout, rules: rules);
    for (final s in parsed.steps) {
      appendStep(s.text);
    }
    for (final ing in parsed.ingredients) {
      appendIngredient(
        LinkIngredient(
          name: ing.name,
          qty: ing.qty,
          unit: ing.unit,
          group: ing.group.isEmpty ? '主料' : ing.group,
        ),
      );
    }
  }
  if (ingredients.isEmpty && steps.isEmpty) return draft;
  return LinkRecipeDraft(
    sourceUrl: draft.sourceUrl,
    name: draft.name,
    description: draft.description,
    tips: draft.tips,
    coverImageUrl: draft.coverImageUrl,
    galleryImageUrls: draft.galleryImageUrls,
    isVideo: draft.isVideo,
    ingredients: ingredients.isEmpty ? draft.ingredients : ingredients,
    steps: steps.isEmpty ? draft.steps : steps,
  );
}

class _GalleryCardData {
  const _GalleryCardData(this.steps, this.ingredients);
  final List<String> steps;
  final List<LinkIngredient> ingredients;
}

_GalleryCardData? _extractGalleryCard(OcrLayout layout) {
  final stepHead = RegExp(r'^\s*(\d{1,2})\s*[.、．:：)）]\s*(.*)$');
  final numbered = layout.lines
      .where((l) => stepHead.hasMatch(l.text.trim()))
      .toList();
  if (numbered.length < 2) return null;

  List<OcrLine> readingOrder(Iterable<OcrLine> input) {
    final list = input.toList();
    list.sort((a, b) {
      final byTop = (a.top - b.top).round();
      return byTop != 0 ? byTop : (a.left - b.left).round();
    });
    return list;
  }

  final width = layout.width > 0 ? layout.width.toDouble() : 1080.0;
  final left = layout.lines
      .where((l) => (l.left + l.right) / 2 < width * 0.5)
      .toList();
  final right = layout.lines
      .where((l) => (l.left + l.right) / 2 >= width * 0.5)
      .toList();
  final leftNumbered = numbered.where(left.contains).length;
  final rightNumbered = numbered.where(right.contains).length;
  final List<OcrLine> ordered;
  if (leftNumbered >= 1 && rightNumbered >= 1) {
    ordered = [...readingOrder(left), ...readingOrder(right)];
  } else {
    ordered = readingOrder(layout.lines);
  }

  final byNum = <int, String>{};
  var current = 0;
  final parts = <String>[];
  void flush() {
    if (current > 0 && parts.isNotEmpty) {
      byNum.putIfAbsent(current, () => parts.join(' ').trim());
    }
  }

  for (final line in ordered) {
    final t = line.text.trim();
    if (t.isEmpty) continue;
    final m = stepHead.firstMatch(t);
    if (m != null) {
      flush();
      current = int.parse(m[1]!);
      parts.clear();
      final rest = (m[2] ?? '').trim();
      if (rest.isNotEmpty) parts.add(rest);
    } else if (current > 0 && _countChinese(t) > 0) {
      parts.add(t);
    }
  }
  flush();
  if (byNum.length < 2) return null;
  final nums = byNum.keys.toList()..sort();
  final steps = <String>[];
  for (final n in nums) {
    final text = (byNum[n] ?? '').trim();
    if (text.isNotEmpty) steps.add(text);
  }
  if (steps.isEmpty) return null;

  final ingredients = _extractInlineGalleryIngredients(steps);
  return _GalleryCardData(steps, ingredients);
}

List<LinkIngredient> _extractInlineGalleryIngredients(List<String> steps) {
  final out = <LinkIngredient>[];
  final seen = <String>{};
  final qtyUnitRe = RegExp(
    r'(少许|适量|半|[\d]+(?:\.[\d]+)?)\s*(个|颗|片|根|瓣|勺|汤匙|茶匙|克|g|毫升|ml|碗|杯|块|条|包|袋|瓶|盒|把)\s*([\u4e00-\u9fa5]{1,6}?)(?=加|和|、|，|,|[+＋]|$|少许|适量|半|[\d])',
  );
  final qtyOnlyRe = RegExp(
    r'(少许|适量)\s*([\u4e00-\u9fa5]{1,6}?)(?=和|、|，|,|[+＋]|$|加|少许|适量)',
  );
  void add(String name, double? qty, String? unit) {
    final clean = _stripTrailingPunctuation(name);
    if (!_isValidIngredientName(clean)) return;
    final key = _textKey(clean);
    if (key.isEmpty || !seen.add(key)) return;
    out.add(
      LinkIngredient(
        name: clean,
        qty: qty,
        unit: unit,
        group: unit == '勺' || unit == '汤匙' || unit == '茶匙' ? '调料' : '主料',
      ),
    );
  }

  for (final text in steps) {
    for (final m in qtyUnitRe.allMatches(text)) {
      final qtyRaw = m[1]!;
      final unit = m[2]!;
      final name = m[3]!;
      if (qtyRaw == '半') {
        add(name, 0.5, unit);
      } else if (qtyRaw == '少许' || qtyRaw == '适量') {
        add(name, null, qtyRaw);
      } else {
        add(name, double.tryParse(qtyRaw), unit);
      }
    }
    for (final m in qtyOnlyRe.allMatches(text)) {
      final qtyRaw = m[1]!;
      final name = m[2]!;
      // 已经被「少许 + 单位」匹配过的跳过，避免重复。
      if (seen.contains(_textKey(_stripTrailingPunctuation(name)))) {
        continue;
      }
      add(name, null, qtyRaw);
    }
  }
  return out;
}

/// 把多张图片的 OCR 结果合并解析，并回填到小红书草稿。
///
/// 标题和封面以网页解析结果为准；正文为空或只有话题标签时用 OCR 正文兜底；
/// 用料和步骤优先用 OCR 解析结果。
LinkRecipeDraft applyXiaohongshuOcr(
  LinkRecipeDraft draft,
  List<OcrLayout> layouts, {
  IngredientRuleSet? rules,
}) {
  if (layouts.isEmpty) return draft;
  final merged = mergeXiaohongshuOcrLayouts(layouts);
  if (merged.isEmpty) return draft;
  final parsed = parseScreenRecipe(merged, rules: rules);

  final rawDesc = (draft.description ?? '').trim();
  final ocrDesc = (parsed.description ?? '').trim();
  final description =
      (rawDesc.isEmpty || _isOnlyTags(rawDesc)) && ocrDesc.isNotEmpty
      ? ocrDesc
      : draft.description;

  final ingredients = parsed.ingredients
      .map(
        (i) => LinkIngredient(
          name: i.name,
          qty: i.qty,
          unit: i.unit,
          group: i.group.isEmpty ? '主料' : i.group,
        ),
      )
      .toList();
  final steps = parsed.steps
      .map((s) => LinkStep(text: s.text, imageUrl: null))
      .toList();

  return LinkRecipeDraft(
    sourceUrl: draft.sourceUrl,
    name: draft.name.trim().isEmpty && (parsed.name ?? '').trim().isNotEmpty
        ? parsed.name!.trim()
        : draft.name,
    description: description,
    tips: (parsed.tips ?? '').trim().isNotEmpty ? parsed.tips : draft.tips,
    coverImageUrl: draft.coverImageUrl,
    galleryImageUrls: draft.galleryImageUrls,
    isVideo: draft.isVideo,
    ingredients: ingredients.isEmpty ? draft.ingredients : ingredients,
    steps: steps.isEmpty ? draft.steps : steps,
  );
}

/// 正文是不是只有 `#话题[话题]#` 这种标签，没有可读正文。
bool _isOnlyTags(String text) {
  final stripped = text
      .replaceAll(RegExp(r'#[^#\s]+#?'), '')
      .replaceAll(RegExp(r'\[话题\]#?'), '')
      .replaceAll(RegExp(r'[\s#]+'), '');
  return stripped.isEmpty;
}
