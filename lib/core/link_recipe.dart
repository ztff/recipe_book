/// 从下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书分享链接导入菜谱：认链接 + 解析页面。
///
/// 这里不联网、不碰文件，只做纯文本 → 结构化的转换，方便单测。
/// 抓页面、下载图片在 `link_fetch.dart`，WebView 人机验证在
/// `features/recipes/link_verify_page.dart`。
///
/// 下厨房手机站（m.xiachufang.com）是 Nuxt SSR：菜谱正文直接渲染在 HTML 里，
/// 不需要跑 JS。页面结构按 2020 年的归档页和 2026 年仍可见的正文核对过：
/// - 菜名：`<h1 class="recipe-name">`
/// - 用料：`<section id="ings">` 里的 `<a class="ing">瘦肉丝 适量</a>`
/// - 步骤：`<section id="steps">` 里的 `<div class="step ...">`，每步一个
///   `step-cover` 图和一段 `<p class="step-text">`
/// - 小贴士：`<section id="tips">` 里的 `.tips-text`
/// - 说明：正文里不一定渲染，兜底读 `window.__NUXT__` 里的 `desc:"…"`
///
/// 懒饭网页（lanfanapp.com/recipe/{id}）也是 Nuxt SSR，正文同样直接渲染：
/// - 菜名：`<h1 class="recipe-name title-1">`
/// - 封面：`#recipe-media` 的 `poster`（视频菜谱的封面），兜底 `square_image`
/// - 用料：`<section class="recipe-ings">` 里的多个 `.ing-group`，
///   分组名可选（`.ing-group-name`），每条 `.ing` 含 `.ing-name` + `.ing-unit`
/// - 步骤：`<section class="steps">` 里的 `.step`，`.step-text` + 可选 `.step-tips`
/// - 小贴士：`<section class="tips">` 里的 `.tips-content`
///
/// 豆果美食移动站（m.douguo.com/cookbook/{id}.html）是服务端渲染：
/// - 菜名：`<h1 class="detail-name">`
/// - 说明：`.text-17d`
/// - 封面：`og:image`（兜底 `.header_pic`）
/// - 用料：`.catelink` 里的 `.catename` + 可选 `.catenum`
///   （有的菜谱把用量写在名字里，如「剔骨鸡腿2个」）
/// - 步骤：`<li class="buzhou…">` 里的 `p.text-17` + 内联 background 图
/// - 小贴士：`.tipx` 里的 `p.text-17`（末尾带豆果推广语，解析时截掉）
///
/// 美食杰移动站（m.meishi.cc/html5/zuofa/{slug}.html）也是服务端渲染：
/// - 菜名：`.cpc_c1 h1`；说明：`.cpdes`
/// - 封面：`img.headerimg`（兜底 `video[poster]`）
/// - 用料：`.c_mtr_li` 里的 `.t` / `.t1` + `.a`；
///   分组标题行（如「主面团：」）只更新当前分组，不当食材
/// - 步骤：`.stepitem` 里的 `p.stepdes` + `img.stepimg`
/// - 小贴士：`.skillw` 里的 `p.skilldes`
///
/// 日日煮（www.daydaycook.com/zh-Hans/recipe/{slug}）是 Next.js 服务端渲染：
/// - 菜名：`<h1>`；简介：`meta[name=description]`
/// - 封面：`<img alt="菜名">` 的主图（`/_next/image?url=…` 包了一层，解析出原图）
/// - 用料：配料区块的 `h3` 分组 + `div.flex.justify-between` 里的名称/用量；
///   页面会把移动端和桌面端 DOM 各渲染一遍，只取第一份，避免重复
/// - 步骤：第一份里的步骤卡片（`h4` 编号 + `p` 正文 + 步骤图）
///
/// 小红书（1.9.141 最小原型）：页面是动态渲染的，优先由 WebView 读完页面后
/// 取 `outerHTML` 再解析；只要能拿标题、正文、封面三样，用料和步骤留给用户补。
/// - 菜名：`window.__INITIAL_STATE__` 里的 `title`，兜底 `og:title` / `<title>`
/// - 正文：同一份 state 里的 `desc`，兜底 `og:description`
/// - 封面：state 里的 `imageList` 第一张，兜底 `og:image`
library;

import 'dart:convert';

import 'constants.dart';
import 'ingredient_rules.dart';

/// 抓到一个下厨房菜谱之后、还没入库的草稿。
class LinkRecipeDraft {
  const LinkRecipeDraft({
    required this.sourceUrl,
    required this.name,
    this.description,
    this.tips,
    this.coverImageUrl,
    this.galleryImageUrls = const [],
    this.isVideo = false,
    this.ingredients = const [],
    this.steps = const [],
  });

  final String sourceUrl;
  final String name;
  final String? description;
  final String? tips;

  /// 封面图地址（已升到 https、并尽量换成了大图规格）。
  final String? coverImageUrl;

  /// 笔记图集里的全部图片（按原文顺序）。目前小红书会用它做逐张图片 OCR；
  /// 其它来源留空。
  final List<String> galleryImageUrls;

  /// 笔记是不是视频笔记。视频笔记不做画面识别，只导入标题、正文和封面。
  final bool isVideo;

  final List<LinkIngredient> ingredients;
  final List<LinkStep> steps;
}

class LinkIngredient {
  const LinkIngredient({
    required this.name,
    this.qty,
    this.unit,
    this.group = '主料',
  });

  final String name;
  final double? qty;
  final String? unit;
  final String group;
}

class LinkStep {
  const LinkStep({required this.text, this.imageUrl});

  final String text;
  final String? imageUrl;
}

/// 从一段分享文案/链接里认出下厨房菜谱 id。
///
/// 分享文案常常是「【下厨房】菜名 https://m.xiachufang.com/recipe/103924989/」
/// 这种一整段，所以是在任意文本里找，不要求整段就是一个 URL。
String? xiachufangRecipeId(String input) {
  final m = RegExp(
    r'(?:https?://)?(?:[\w-]+\.)*xiachufang\.com/recipe/(\d+)',
    caseSensitive: false,
  ).firstMatch(input);
  return m?.group(1);
}

/// 统一抓手机站：`www` 和 `m` 的菜谱页都可以从 id 归一成这一个地址。
Uri xiachufangRecipeUri(String id) =>
    Uri.parse('https://m.xiachufang.com/recipe/' + id + '/');

/// 支持导入的菜谱站点。
enum RecipeLinkSource {
  xiachufang,
  lanfan,
  douguo,
  meishi,
  daydaycook,
  xiaohongshu,
}

/// 认出来的一条菜谱链接：哪个站点 + 站内标识（id 或 slug）。
class RecipeLink {
  const RecipeLink(this.source, this.id, {this.rawUrl});

  final RecipeLinkSource source;
  final String id;

  /// 原始分享链接（小红书需要保留 `xsec_token` 或短链地址）。
  final String? rawUrl;

  bool get isLanfan => source == RecipeLinkSource.lanfan;
  bool get isDouguo => source == RecipeLinkSource.douguo;
  bool get isMeishi => source == RecipeLinkSource.meishi;
  bool get isDaydaycook => source == RecipeLinkSource.daydaycook;
  bool get isXiaohongshu => source == RecipeLinkSource.xiaohongshu;

  @override
  bool operator ==(Object other) =>
      other is RecipeLink && other.source == source && other.id == id;

  @override
  int get hashCode => Object.hash(source, id);

  @override
  String toString() => '${source.name}:$id';
}

/// 微信小程序短链（`#小程序://下厨房/…`）没有公开接口能换成网页地址。
const String kWechatMiniProgramLinkHint = '这是微信小程序短链，请改用截图识别或网页链接';

/// 一段文本里是不是带了微信小程序短链。
bool isWechatMiniProgramLink(String input) =>
    input.contains('#小程序://') || input.contains('小程序://');

/// 从一段分享文案/链接里认出支持导入的菜谱
/// （下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书）。
///
/// 微信小程序短链认不了，返回 null；调用方可用 [isWechatMiniProgramLink]
/// 单独给提示。
RecipeLink? parseRecipeLink(String input) {
  final x = xiachufangRecipeId(input);
  if (x != null) return RecipeLink(RecipeLinkSource.xiachufang, x);
  final l = lanfanRecipeId(input);
  if (l != null) return RecipeLink(RecipeLinkSource.lanfan, l);
  final d = douguoRecipeId(input);
  if (d != null) return RecipeLink(RecipeLinkSource.douguo, d);
  final m = meishiRecipeId(input);
  if (m != null) return RecipeLink(RecipeLinkSource.meishi, m);
  final c = daydaycookRecipeId(input);
  if (c != null) return RecipeLink(RecipeLinkSource.daydaycook, c);
  final xs = parseXiaohongshuLink(input);
  if (xs != null) return xs;
  return null;
}

/// 从一段分享文案/链接里认出豆果菜谱 id。
String? douguoRecipeId(String input) {
  final m = RegExp(
    r'(?:https?://)?(?:[\w-]+\.)*douguo\.com/(?:cookbook|recipe)/(\d+)(?:\.html)?',
    caseSensitive: false,
  ).firstMatch(input);
  return m?.group(1);
}

/// 豆果统一抓移动站菜谱页。
Uri douguoRecipeUri(String id) =>
    Uri.parse('https://m.douguo.com/cookbook/' + id + '.html');

/// 从一段分享文案/链接里认出美食杰菜谱 slug（如 `lanrenbanhongshaorou_5`）。
///
/// 移动站是 `m.meishi.cc/html5/zuofa/<slug>.html`；旧域名 `meishij.net`
/// 的 `/zuofa/<slug>.html` 链接也认，抓取时统一归一成移动站地址。
String? meishiRecipeId(String input) {
  final m = RegExp(
    r'(?:https?://)?(?:(?:[\w-]+\.)*meishi\.cc|(?:[\w-]+\.)*meishij\.net)'
    r'/(?:html5/)?zuofa/([A-Za-z0-9_-]+)\.html',
    caseSensitive: false,
  ).firstMatch(input);
  return m?.group(1);
}

/// 美食杰统一抓移动站菜谱页。
///
/// 注意用 http：`m.meishi.cc` 的 HTTPS 证书链在 BoringSSL/Dart 下缺中间证书
/// （`CERTIFICATE_VERIFY_FAILED`），而 HTTP 直接返回同一份服务端渲染页面；
/// 图片 CDN 同理统一换到 `st-cn.meishi.cc` 走 HTTP。
/// AndroidManifest 已因局域网收菜谱开着 usesCleartextTraffic。
Uri meishiRecipeUri(String slug) =>
    Uri.parse('http://m.meishi.cc/html5/zuofa/' + slug + '.html');

/// 从一段分享文案/链接里认出日日煮菜谱 slug。
///
/// 网页地址形如 `https://www.daydaycook.com/zh-Hans/recipe/<slug>`，
/// 繁体 / 英文 locale 也认，抓取时统一归到简体中文页。
String? daydaycookRecipeId(String input) {
  final m = RegExp(
    r'(?:https?://)?(?:[\w-]+\.)*daydaycook\.com/'
    r'(?:(?:zh-Hans|zh-Hant|en)/)?recipe/([A-Za-z0-9_-]+)',
    caseSensitive: false,
  ).firstMatch(input);
  return m?.group(1);
}

/// 日日煮菜谱页统一抓简体中文地址（Next.js 服务端渲染）。
Uri daydaycookRecipeUri(String slug) =>
    Uri.parse('https://www.daydaycook.com/zh-Hans/recipe/' + slug);

/// 从一段分享文案里挑出小红书链接（短链或带 `xsec_token` 的笔记长链）。
///
/// 小红书链接的 `xsec_token` 是通行证，必须原样保留，不能裁剪查询参数。
String? xiaohongshuShareUrl(String input) {
  final short = RegExp(
    r'(?:https?://)?(?:www\.)?xhslink\.(?:com|cn)/[A-Za-z0-9_\-/]+'
    r'(?:[?#][^\s\u4e00-\u9fff，。！？；：、（）【】]*)?',
    caseSensitive: false,
  ).firstMatch(input);
  if (short != null) return _xhsNormalizeShareUrl(short.group(0)!);

  final note = RegExp(
    r'(?:https?://)?(?:www\.)?xiaohongshu\.com/'
    r'(?:explore|discovery/item|notes?|user/profile/[A-Za-z0-9_-]+)/'
    r'([0-9a-fA-F]{24})'
    r'(?:[?#][^\s\u4e00-\u9fff，。！？；：、（）【】]*)?',
    caseSensitive: false,
  ).firstMatch(input);
  if (note != null) return _xhsNormalizeShareUrl(note.group(0)!);
  return null;
}

String _xhsNormalizeShareUrl(String raw) {
  var s = raw.trim();
  if (!s.toLowerCase().startsWith('http://') &&
      !s.toLowerCase().startsWith('https://')) {
    s = 'https://' + s;
  }
  // 分享文案里链接后常跟标点，去掉尾部残留
  s = s.replaceFirst(RegExp(r'[)\]}>.,，。！？；;]+$'), '');
  return s;
}

/// 认出一条小红书笔记链接。
///
/// 短链保留整段 URL 作为 `rawUrl`，`id` 取短链路径；长链 `id` 取笔记 24 位 id。
RecipeLink? parseXiaohongshuLink(String input) {
  final url = xiaohongshuShareUrl(input);
  if (url == null) return null;
  final noteId = RegExp(
    r'/(?:explore|discovery/item|notes?|user/profile/[^/]+)/([0-9a-fA-F]{24})',
    caseSensitive: false,
  ).firstMatch(url)?.group(1);
  final shortCode = RegExp(
    r'xhslink\.(?:com|cn)/(.+)',
    caseSensitive: false,
  ).firstMatch(url)?.group(1);
  return RecipeLink(
    RecipeLinkSource.xiaohongshu,
    noteId ?? shortCode ?? url,
    rawUrl: url,
  );
}

/// 从一段分享文案/链接里认出懒饭菜谱 id。
///
/// 分享链接形如 `https://lanfanapp.com/recipe/1165/`（可能带尾斜杠/参数），
/// 页面里还有 `vcook://lanfanapp.com/recipe/1165` 这种 App 深链，也一并认。
String? lanfanRecipeId(String input) {
  final m = RegExp(
    r'(?:https?://)?(?:[\w-]+\.)*lanfanapp\.com/recipe/(\d+)',
    caseSensitive: false,
  ).firstMatch(input);
  return m?.group(1);
}

/// 懒饭菜谱页统一用这个地址抓（Nuxt SSR，不需要跑 JS）。
Uri lanfanRecipeUri(String id) =>
    Uri.parse('https://lanfanapp.com/recipe/' + id + '/');

/// 认出链接后归一成实际要抓的地址。
Uri recipeLinkUri(RecipeLink link) => switch (link.source) {
  RecipeLinkSource.xiachufang => xiachufangRecipeUri(link.id),
  RecipeLinkSource.lanfan => lanfanRecipeUri(link.id),
  RecipeLinkSource.douguo => douguoRecipeUri(link.id),
  RecipeLinkSource.meishi => meishiRecipeUri(link.id),
  RecipeLinkSource.daydaycook => daydaycookRecipeUri(link.id),
  RecipeLinkSource.xiaohongshu => Uri.parse(
    link.rawUrl ?? 'https://www.xiaohongshu.com/explore/' + link.id,
  ),
};

/// 解析下厨房手机站菜谱页。不是菜谱页（认不出菜名）返回 null。
LinkRecipeDraft? parseXiachufangHtml(
  String html, {
  IngredientRuleSet? rules,
  String sourceUrl = '',
}) {
  if (html.isEmpty) return null;
  final name = _parseName(html);
  if (name == null || name.isEmpty) return null;
  final ingredients = _parseIngredients(_sectionById(html, 'ings'), rules);
  final steps = _parseSteps(_sectionById(html, 'steps'));
  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: _parseDescription(html),
    tips: _parseTips(_sectionById(html, 'tips')),
    coverImageUrl: _parseCoverUrl(html),
    ingredients: ingredients,
    steps: steps,
  );
}

/// 解析懒饭网页版菜谱页。不是菜谱页（认不出菜名）返回 null。
LinkRecipeDraft? parseLanfanHtml(
  String html, {
  IngredientRuleSet? rules,
  String sourceUrl = '',
}) {
  if (html.isEmpty) return null;
  final name = _parseName(html);
  if (name == null || name.isEmpty) return null;
  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: null,
    tips: _parseLanfanTips(_sectionByClass(html, 'tips')),
    coverImageUrl: _parseLanfanCoverUrl(html),
    ingredients: _parseLanfanIngredients(
      _sectionByClass(html, 'recipe-ings'),
      rules,
    ),
    steps: _parseLanfanSteps(_sectionByClass(html, 'steps')),
  );
}

/// 解析豆果美食移动站菜谱页。不是菜谱页（认不出菜名）返回 null。
LinkRecipeDraft? parseDouguoHtml(
  String html, {
  IngredientRuleSet? rules,
  String sourceUrl = '',
}) {
  if (html.isEmpty) return null;
  final name = _parseDouguoName(html);
  if (name == null || name.isEmpty) return null;
  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: _parseDouguoDescription(html),
    tips: _parseDouguoTips(html),
    coverImageUrl: _parseDouguoCoverUrl(html),
    ingredients: _parseDouguoIngredients(html, rules),
    steps: _parseDouguoSteps(html),
  );
}

/// 解析美食杰移动站菜谱页。不是菜谱页（认不出菜名）返回 null。
LinkRecipeDraft? parseMeishiHtml(
  String html, {
  IngredientRuleSet? rules,
  String sourceUrl = '',
}) {
  if (html.isEmpty) return null;
  final name = _parseMeishiName(html);
  if (name == null || name.isEmpty) return null;
  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: _parseMeishiDescription(html),
    tips: _parseMeishiTips(html),
    coverImageUrl: _parseMeishiCoverUrl(html),
    ingredients: _parseMeishiIngredients(html, rules),
    steps: _parseMeishiSteps(html),
  );
}

/// 解析日日煮菜谱页。不是菜谱页（认不出菜名）返回 null。
LinkRecipeDraft? parseDaydaycookHtml(
  String html, {
  IngredientRuleSet? rules,
  String sourceUrl = '',
}) {
  if (html.isEmpty) return null;
  final name = _parseDaydaycookName(html);
  if (name == null || name.isEmpty) return null;
  final scope = _daydaycookFirstScreen(html);
  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: _parseDaydaycookDescription(html),
    tips: null,
    coverImageUrl: _parseDaydaycookCoverUrl(scope, name),
    ingredients: _parseDaydaycookIngredients(scope, rules),
    steps: _parseDaydaycookSteps(scope),
  );
}

/// 小红书笔记 404 / 权限受限页（如 `/404/sec_xxx?...error_code=300031`）。
///
/// 这类页面仍带推荐卡片和通用 og:title，不能当笔记内容解析。
bool isXiaohongshuUnavailableHtml(String html, {String sourceUrl = ''}) {
  final u = sourceUrl.toLowerCase();
  if (u.contains('/404/') || u.contains('error_code=300031')) return true;
  return html.contains('当前笔记暂时无法浏览') ||
      html.contains('当前内容因权限或已被删除') ||
      html.contains('error_code=300031');
}

/// 小红书很多图文笔记把「材料 / 步骤」直接写在正文里（如 `1、材料：四个鸡蛋…2、步骤：…`）。
/// 这里保守地按小节标题抽一次，抽不到就返回空，不影响标题/正文/封面导入。
({List<LinkIngredient> ingredients, List<LinkStep> steps})
_parseXiaohongshuDescRecipe(String? desc) {
  const empty = (ingredients: <LinkIngredient>[], steps: <LinkStep>[]);
  if (desc == null || desc.trim().isEmpty) return empty;
  final lines = desc
      .split(RegExp(r'[\r\n]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final ingLines = <String>[];
  final stepLines = <String>[];
  var mode = 0; // 0 未知，1 用料，2 步骤
  final ingHeader = RegExp(
    r'^(?:[0-9０-９一二三四五六七八九十]+\s*[、.．)）]\s*)?'
    r'(?:材料|食材|用料|配料|调料|原料|主料|辅料|腌料)\s*[:：]?\s*(.*)$',
  );
  final stepHeader = RegExp(
    r'^(?:[0-9０-９一二三四五六七八九十]+\s*[、.．)）]\s*)?'
    r'(?:步骤|做法|制作步骤|烹饪步骤|做法步骤|流程)\s*[:：]?\s*(.*)$',
  );
  for (final line in lines) {
    final im = ingHeader.firstMatch(line);
    if (im != null && im.group(1)!.length <= 24) {
      mode = 1;
      final rest = im.group(1)!.trim();
      if (rest.isNotEmpty) ingLines.add(rest);
      continue;
    }
    final sm = stepHeader.firstMatch(line);
    if (sm != null) {
      mode = 2;
      final rest = sm.group(1)!.trim();
      if (rest.isNotEmpty) stepLines.add(rest);
      continue;
    }
    if (mode == 1) {
      if (line.startsWith('#')) continue;
      if (line.length <= 24 && !RegExp(r'[。！？!?]').hasMatch(line)) {
        ingLines.add(line);
      }
    } else if (mode == 2) {
      if (line.startsWith('#')) continue;
      stepLines.add(line);
    }
  }
  if (ingLines.isEmpty && stepLines.isEmpty) return empty;

  final ingredients = <LinkIngredient>[];
  final seen = <String>{};
  const units = r'(?:个|只|根|颗|瓣|片|条|块|把|勺|汤匙|茶匙|碗|杯|克|千克|公斤|斤|两|升|毫升|ml|g|kg)';
  final cnQty = RegExp(
    r'^([一二两三四五六七八九十半]|[0-9]+(?:\.[0-9]+)?)\s*' + units + r'\s*(.{1,16})$',
  );
  for (var raw in ingLines) {
    var t = raw.replaceAll(RegExp(r'^[•·▪\-*\u2022]+\s*'), '').trim();
    t = t.replaceAll(RegExp(r'[，,；;。]+$'), '').trim();
    if (t.isEmpty || t.length > 24) continue;
    String? name;
    double? qty;
    String? unit;
    final cm = cnQty.firstMatch(t);
    if (cm != null) {
      final q = cm.group(1)!;
      qty = double.tryParse(q) ?? kCnNumber[q];
      // 取量词本身：在「数字 + 量词」后面切出食材名。
      final rest = t.substring(q.length).trim();
      final um = RegExp('^' + units).firstMatch(rest);
      unit = um?.group(0);
      name = rest.substring(unit?.length ?? 0).trim();
    } else {
      final sp = _splitIngredient(t);
      if (sp != null) {
        name = sp.name;
        qty = sp.qty;
        unit = sp.unit;
      }
    }
    if (name == null || name.isEmpty) continue;
    if (name.length > 12 || RegExp(r'[，,。；;]').hasMatch(name)) continue;
    if (!seen.add(name)) continue;
    ingredients.add(
      LinkIngredient(
        name: name,
        qty: qty,
        unit: unit,
        group: guessIngredientGroup(name),
      ),
    );
  }

  final steps = <LinkStep>[];
  final numbered = RegExp(
    r'^(?:[（(]?[0-9]{1,2}\s*[)）.、．:：]|[0-9]{1,2}\s+|[一二三四五六七八九十]+[、.．])\s*(.*)$',
  );
  final hasNumbering = stepLines.any(numbered.hasMatch);
  for (final line in stepLines) {
    final m = numbered.firstMatch(line);
    if (m != null) {
      final t = m.group(1)!.trim();
      if (t.isNotEmpty) steps.add(LinkStep(text: t, imageUrl: null));
    } else if (hasNumbering && steps.isNotEmpty) {
      final prev = steps.removeLast().text;
      steps.add(LinkStep(text: '$prev $line'.trim(), imageUrl: null));
    } else {
      steps.add(LinkStep(text: line, imageUrl: null));
    }
  }
  return (ingredients: ingredients, steps: steps);
}

/// 解析小红书笔记页（1.9.141 最小原型）：只取标题、正文、封面三样。
///
/// 页面可以是 WebView 落下来的 `outerHTML`，也可以是带首屏 state 的 HTML。
/// 识别不到笔记标题/正文（比如撞上登录页、验证页）返回 null。
LinkRecipeDraft? parseXiaohongshuHtml(String html, {String sourceUrl = ''}) {
  if (html.trim().isEmpty) return null;
  if (isXiaohongshuUnavailableHtml(html, sourceUrl: sourceUrl)) return null;

  final noteId = _xhsNoteIdFromUrl(sourceUrl);
  final state = _parseXiaohongshuState(html);
  final note = state == null ? null : _findXiaohongshuNote(state, noteId);

  var name = _xhsText(note?['title']);
  name ??= _xhsMetaContent(html, property: 'og:title');
  if (name == null) {
    final titleM = RegExp(r'<title[^>]*>([\s\S]*?)</title>').firstMatch(html);
    if (titleM != null) name = _htmlToText(titleM.group(1)!);
  }
  if (name != null) {
    name = name
        .replaceAll('\n', ' ')
        .replaceFirst(RegExp(r'\s*[-|–—]\s*小红书\s*$'), '')
        .trim();
  }
  if (name == null || name.isEmpty) {
    // 没有标题时，正文首行可以当菜名；正文也没有就说明没读到笔记
    final descFallback =
        _xhsText(note?['desc']) ??
        _xhsMetaContent(html, property: 'og:description') ??
        _xhsMetaContent(html, name: 'description');
    if (descFallback != null) {
      final first = descFallback.split('\n').first.trim();
      if (first.isNotEmpty) name = first;
    }
    if (name == null || name.isEmpty) return null;
  }
  // 登录页/错误页兜底的通用标题，不当成菜谱
  if (state == null &&
      (name == '小红书' || name.contains('你的生活指南') || name.contains('登录'))) {
    return null;
  }

  var desc = _xhsText(note?['desc']);
  desc ??= _xhsMetaContent(html, property: 'og:description');
  desc ??= _xhsMetaContent(html, name: 'description');

  final images = note == null ? <String>[] : _xhsImageUrls(note);
  var cover = note == null ? null : _xhsCoverUrl(note, images);
  cover ??= _xhsOgImage(html);
  cover = cover == null ? null : _normalizeXhsImageUrl(cover);
  final type = (note == null ? null : _xhsText(note['type']))?.toLowerCase();
  final fromDesc = _parseXiaohongshuDescRecipe(desc);

  return LinkRecipeDraft(
    sourceUrl: sourceUrl,
    name: name,
    description: desc,
    tips: null,
    coverImageUrl: cover,
    galleryImageUrls: images,
    isVideo: type != null && type.contains('video'),
    ingredients: fromDesc.ingredients,
    steps: fromDesc.steps,
  );
}

// ---------------------------------------------------------------------------
// 页面结构
// ---------------------------------------------------------------------------

String? _parseName(String html) {
  final m = RegExp(
    r'<h1[^>]*class="(?:[^"]*\s)?recipe-name(?:\s[^"]*)?"[^>]*>([\s\S]*?)</h1>',
  ).firstMatch(html);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
    if (t.isNotEmpty) return t;
  }
  // 兜底：任意 h1
  final h1 = RegExp(r'<h1[^>]*>([\s\S]*?)</h1>').firstMatch(html);
  if (h1 != null) {
    final t = _htmlToText(h1.group(1)!).replaceAll('\n', ' ').trim();
    if (t.isNotEmpty) return t;
  }
  // 再兜底：<title>【步骤图】菜名的做法_…</title>
  final title = RegExp(r'<title[^>]*>([\s\S]*?)</title>').firstMatch(html);
  if (title != null) {
    var t = _htmlToText(title.group(1)!).replaceAll('\n', ' ').trim();
    t = t.replaceFirst(RegExp(r'^【[^】]*】'), '');
    final i = t.indexOf('的做法');
    if (i > 0) t = t.substring(0, i).trim();
    if (t.isNotEmpty) return t;
  }
  return null;
}

/// 取 `<section id="xxx">…</section>` 的内部。模板里 section 不嵌套，
/// 所以找到下一个 `</section>` 就是结尾；找不到就返回 null（走兜底逻辑）。
String? _sectionById(String html, String id) {
  final open = RegExp('<section[^>]*\\bid="' + RegExp.escape(id) + r'"[^>]*>')
      .firstMatch(html);
  if (open == null) return null;
  final end = html.indexOf('</section>', open.end);
  return end < 0 ? html.substring(open.end) : html.substring(open.end, end);
}

/// 取 `<section class="xxx ...">…</section>` 的内部（class 里单独一个 xxx 词）。
String? _sectionByClass(String html, String cls) {
  final open = RegExp(
    '<section[^>]*class="(?:[^"]*\\s)?' +
        RegExp.escape(cls) +
        r'(?:\s[^"]*)?"[^>]*>',
  ).firstMatch(html);
  if (open == null) return null;
  final end = html.indexOf('</section>', open.end);
  return end < 0 ? html.substring(open.end) : html.substring(open.end, end);
}

List<LinkIngredient> _parseIngredients(
  String? section,
  IngredientRuleSet? rules,
) {
  if (section == null) return const [];
  // 优先精确命中 a.ing；改版只剩搜索链接时退到 href=/search/?keyword=
  var matches = RegExp(
    r'<a[^>]*class="(?:[^"]*\s)?ing(?:\s[^"]*)?"[^>]*>([\s\S]*?)</a>',
  ).allMatches(section).toList();
  if (matches.isEmpty) {
    matches = RegExp(
      r'<a[^>]*href="[^"]*/search/\?keyword=[^"]*"[^>]*>([\s\S]*?)</a>',
    ).allMatches(section).toList();
  }
  final out = <LinkIngredient>[];
  for (final m in matches) {
    final raw = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
    final parsed = _splitIngredient(raw);
    if (parsed == null) continue;
    final name = parsed.name;
    if (name.isEmpty) continue;
    final group = rules?.lookup(name)?.grp ?? guessIngredientGroup(name);
    out.add(
      LinkIngredient(
        name: name,
        qty: parsed.qty,
        unit: parsed.unit,
        group: group,
      ),
    );
  }
  return out;
}

List<LinkIngredient> _parseLanfanIngredients(
  String? section,
  IngredientRuleSet? rules,
) {
  if (section == null) return const [];
  final out = <LinkIngredient>[];
  final groups = section.split(
    RegExp(r'<div[^>]*class="(?:[^"]*\s)?ing-group(?:\s[^"]*)?"[^>]*>'),
  );
  final chunks = groups.length > 1 ? groups.skip(1) : groups;
  for (final chunk in chunks) {
    String? groupName;
    final gm = RegExp(
      r'<div[^>]*class="(?:[^"]*\s)?ing-group-name(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
    ).firstMatch(chunk);
    if (gm != null) {
      final g = _htmlToText(gm.group(1)!).replaceAll('\n', ' ').trim();
      if (g.isNotEmpty) groupName = g;
    }
    final items = RegExp(
      r'<div[^>]*class="(?:[^"]*\s)?ing-name(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>[\s\S]{0,160}?<div[^>]*class="(?:[^"]*\s)?ing-unit(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
    ).allMatches(chunk).toList();
    for (final m in items) {
      final name = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
      if (name.isEmpty) continue;
      final amountRaw = _htmlToText(m.group(2)!).replaceAll('\n', ' ').trim();
      final a = parseLinkAmount(amountRaw);
      out.add(
        LinkIngredient(
          name: name,
          qty: a.qty,
          unit: a.unit,
          group: _lanfanIngredientGroup(groupName, name, rules),
        ),
      );
    }
    if (items.isEmpty) {
      // 改版兜底：没有 ing-name/ing-unit 结构时，把每个 .ing 当一整条文本拆
      final ingChunks = chunk.split(
        RegExp(r'<div[^>]*class="(?:[^"]*\s)?ing(?:\s[^"]*)?"[^>]*>'),
      );
      for (var i = 1; i < ingChunks.length; i++) {
        final raw = _htmlToText(ingChunks[i]).replaceAll('\n', ' ').trim();
        final parsed = _splitIngredient(raw);
        if (parsed == null || parsed.name.isEmpty) continue;
        out.add(
          LinkIngredient(
            name: parsed.name,
            qty: parsed.qty,
            unit: parsed.unit,
            group: _lanfanIngredientGroup(groupName, parsed.name, rules),
          ),
        );
      }
    }
  }
  return out;
}

/// 懒饭的分组名（腌料/酱汁/调味汁…）折到 App 用的三档；
/// 没写分组或认不出的分组名走现有的用料规则兜底。
String _lanfanIngredientGroup(
  String? sourceGroup,
  String name,
  IngredientRuleSet? rules,
) {
  final g = (sourceGroup ?? '').trim();
  if (g.isNotEmpty && kIngredientGroups.contains(g)) return g;
  if (g.isNotEmpty) {
    if (RegExp(r'(辅|配|点缀|装饰|夹|馅)').hasMatch(g)) return '辅料';
    if (RegExp(r'(调|腌|酱|汁|汤料|油盐|油酥|面糊|料$)').hasMatch(g)) {
      return '调料';
    }
  }
  return rules?.lookup(name)?.grp ?? guessIngredientGroup(name);
}

List<LinkStep> _parseLanfanSteps(String? section) {
  if (section == null) return const [];
  final chunks = section.split(
    RegExp(r'<div[^>]*class="(?:[^"]*\s)?step(?:\s[^"]*)?"[^>]*>'),
  );
  final out = <LinkStep>[];
  for (var i = 1; i < chunks.length; i++) {
    final chunk = chunks[i];
    final textMatch = RegExp(
      r'<div[^>]*class="(?:[^"]*\s)?step-text(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
    ).firstMatch(chunk);
    var text = textMatch == null ? '' : _htmlToText(textMatch.group(1)!).trim();
    if (text.isEmpty) continue;
    final tipsMatch = RegExp(
      r'<div[^>]*class="(?:[^"]*\s)?step-tips(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
    ).firstMatch(chunk);
    if (tipsMatch != null) {
      final t = _htmlToText(tipsMatch.group(1)!).trim();
      if (t.isNotEmpty) text = '$text\n小贴士：$t';
    }
    out.add(LinkStep(text: text, imageUrl: _stepImageUrl(chunk)));
  }
  return out;
}

String? _parseLanfanTips(String? section) {
  if (section == null) return null;
  final m = RegExp(
    r'<p[^>]*class="(?:[^"]*\s)?tips-content(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
  ).firstMatch(section);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).trim();
    if (t.isNotEmpty) return t;
  }
  final body = section.replaceFirst(
    RegExp(r'<h[1-3][^>]*>[\s\S]*?</h[1-3]>'),
    '',
  );
  final t = _htmlToText(body).trim();
  return t.isEmpty ? null : t;
}

String? _parseLanfanCoverUrl(String html) {
  String? upgrade(String raw) {
    final n = _normalizeImageUrl(raw);
    return _coverSize(n ?? raw);
  }

  // 1) 视频菜谱的 poster（页面主媒体块）
  final media =
      RegExp(
        r'<div[^>]*id="recipe-media-container"[^>]*>([\s\S]{0,1200}?)</div>',
      ).firstMatch(html)?.group(1) ??
      '';
  final poster = RegExp(r'\bposter="([^"]+)"').firstMatch(media);
  if (poster != null) {
    final u = upgrade(poster.group(1)!);
    if (u != null) return u;
  }
  // 2) 主媒体块里的 img（图文菜谱）
  final img = RegExp(r'<img[^>]*\bsrc="([^"]+)"').firstMatch(media);
  if (img != null) {
    final u = upgrade(img.group(1)!);
    if (u != null) return u;
  }
  // 3) 整页里带 id="recipe-media" 的 video/img
  final tag = RegExp(
    r'<(?:video|img)[^>]*\bid="recipe-media"[^>]*\b(?:poster|src)="([^"]+)"',
  ).firstMatch(html);
  if (tag != null) {
    final u = upgrade(tag.group(1)!);
    if (u != null) return u;
  }
  // 4) __NUXT__ 里的 square_image.ident
  final nuxt = RegExp(r'square_image:\{[^}]*\bident:"([^"]+)"')
      .firstMatch(html);
  if (nuxt != null) {
    final u = upgrade('https://i2.chuimg.com/' + nuxt.group(1)!);
    if (u != null) return u;
  }
  return null;
}

// ---------------------------------------------------------------------------
// 豆果美食（m.douguo.com）
// ---------------------------------------------------------------------------

String? _parseDouguoName(String html) {
  final m = RegExp(
    r'<h1[^>]*class="(?:[^"]*\s)?detail-name(?:\s[^"]*)?"[^>]*>([\s\S]*?)</h1>',
  ).firstMatch(html);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
    if (t.isNotEmpty) return t;
  }
  return _parseName(html);
}

String? _parseDouguoDescription(String html) {
  final m = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?text-17d(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
  ).firstMatch(html);
  if (m == null) return null;
  final t = _htmlToText(m.group(1)!).trim();
  return t.isEmpty ? null : t;
}

String? _parseDouguoCoverUrl(String html) {
  String? fromTag(String tag) {
    final src = RegExp(
      r"""\bcontent=['"]([^'"]+)""",
      caseSensitive: false,
    ).firstMatch(tag);
    return src == null ? null : _normalizeImageUrl(src.group(1)!);
  }

  // og:image（属性顺序不固定，先取整段 meta 再找 content）
  for (final m in RegExp(
    r'<meta[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    if (tag.contains('og:image')) {
      final u = fromTag(tag);
      if (u != null) return _coverSize(u);
    }
  }
  // 兜底：页面头图 img.header_pic
  for (final m in RegExp(
    r'<img[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    if (!RegExp(r'class="[^"]*\bheader_pic\b').hasMatch(tag)) continue;
    final src = RegExp(
      r"""\bsrc=['"]([^'"]+)""",
      caseSensitive: false,
    ).firstMatch(tag);
    if (src != null) {
      final u = _normalizeImageUrl(src.group(1)!);
      if (u != null) return _coverSize(u);
    }
  }
  return null;
}

List<LinkIngredient> _parseDouguoIngredients(
  String html,
  IngredientRuleSet? rules,
) {
  final out = <LinkIngredient>[];
  final items = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?catelink(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
  ).allMatches(html);
  for (final m in items) {
    final inner = m.group(1)!;
    final nameM = RegExp(
      r'<(?:a|span)[^>]*class="(?:[^"]*\s)?catename(?:\s[^"]*)?"[^>]*>([\s\S]*?)</(?:a|span)>',
    ).firstMatch(inner);
    final name = nameM == null
        ? ''
        : _htmlToText(nameM.group(1)!).replaceAll('\n', ' ').trim();
    if (name.isEmpty) continue;
    final amountM = RegExp(
      r'<(?:a|span)[^>]*class="(?:[^"]*\s)?catenum(?:\s[^"]*)?"[^>]*>([\s\S]*?)</(?:a|span)>',
    ).firstMatch(inner);
    final amount = amountM == null
        ? ''
        : _htmlToText(amountM.group(1)!).replaceAll('\n', ' ').trim();

    String ingName = name;
    double? qty;
    String? unit;
    if (amount.isNotEmpty && !amount.contains('步骤')) {
      final a = parseLinkAmount(amount);
      qty = a.qty;
      unit = a.unit;
    } else {
      // 部分页面 catenum 里塞的是「查看步骤」之类，或干脆把用量写在名字里
      final s = _splitIngredient(name);
      if (s != null) {
        ingName = s.name;
        qty = s.qty;
        unit = s.unit;
      }
    }
    if (ingName.isEmpty) continue;
    out.add(
      LinkIngredient(
        name: ingName,
        qty: qty,
        unit: unit,
        group: _lanfanIngredientGroup(null, ingName, rules),
      ),
    );
  }
  return out;
}

List<LinkStep> _parseDouguoSteps(String html) {
  final chunks = html.split(
    RegExp(r'<li[^>]*class="[^"]*\bbuzhou[^"]*"[^>]*>'),
  );
  final out = <LinkStep>[];
  for (var i = 1; i < chunks.length; i++) {
    final chunk = chunks[i];
    final textMatch = RegExp(
      r'<p[^>]*class="(?:[^"]*\s)?text-17(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
    ).firstMatch(chunk);
    final text = textMatch == null
        ? ''
        : _htmlToText(textMatch.group(1)!).trim();
    if (text.isEmpty) continue;
    out.add(LinkStep(text: text, imageUrl: _stepImageUrl(chunk)));
  }
  return out;
}

String? _parseDouguoTips(String html) {
  final m = RegExp(
    r'<span[^>]*class="(?:[^"]*\s)?tipx(?:\s[^"]*)?"[^>]*>([\s\S]*?)</span>',
  ).firstMatch(html);
  if (m == null) return null;
  final inner = m.group(1)!;
  final p = RegExp(
    r'<p[^>]*class="(?:[^"]*\s)?text-17(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
  ).firstMatch(inner);
  var t = _htmlToText(p?.group(1) ?? inner).trim();
  // 截掉豆果自动附带的推广语
  final promo = t.indexOf('做菜好吃都有技巧');
  if (promo > 0) t = t.substring(0, promo).trim();
  final promo2 = t.indexOf('大家搜索“豆果”');
  if (promo2 > 0) t = t.substring(0, promo2).trim();
  return t.isEmpty ? null : t;
}

// ---------------------------------------------------------------------------
// 美食杰（m.meishi.cc）
// ---------------------------------------------------------------------------

String? _parseMeishiName(String html) {
  final m = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?cpc_c1(?:\s[^"]*)?"[^>]*>[\s\S]{0,800}?<h1[^>]*>([\s\S]*?)</h1>',
  ).firstMatch(html);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
    if (t.isNotEmpty) return t;
  }
  return _parseName(html);
}

String? _parseMeishiDescription(String html) {
  final m = RegExp(
    r'<p[^>]*class="(?:[^"]*\s)?cpdes(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
  ).firstMatch(html);
  if (m == null) return null;
  final t = _htmlToText(m.group(1)!).trim();
  return t.isEmpty ? null : t;
}

String? _parseMeishiCoverUrl(String html) {
  // img.headerimg 的 src / class 属性顺序不固定，先取整段标签再找 src
  for (final m in RegExp(
    r'<img[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    if (!RegExp(r'class="[^"]*\bheaderimg\b').hasMatch(tag)) continue;
    final src = RegExp(
      r"""\bsrc=['"]([^'"]+)""",
      caseSensitive: false,
    ).firstMatch(tag);
    if (src != null) {
      final u = _normalizeMeishiImageUrl(src.group(1)!);
      if (u != null) return _coverSize(u);
    }
  }
  final video = RegExp(r'<video[^>]*\bposter="([^"]+)"').firstMatch(html);
  if (video != null) {
    final u = _normalizeMeishiImageUrl(video.group(1)!);
    if (u != null) return _coverSize(u);
  }
  return null;
}

/// 美食杰图片：统一成 `http://st-cn.meishi.cc/...`（CDN 的 https 链在 Dart
/// 下握手失败，而 `st-cn.meishi.cc` 的 HTTP 可直接取到同路径图片）。
String? _normalizeMeishiImageUrl(String raw) {
  final n = _normalizeImageUrl(raw);
  if (n == null) return null;
  return n
      .replaceFirst('https://st-cn.meishij.net/', 'http://st-cn.meishi.cc/')
      .replaceFirst('https://st-cn.meishi.cc/', 'http://st-cn.meishi.cc/');
}

List<LinkIngredient> _parseMeishiIngredients(
  String html,
  IngredientRuleSet? rules,
) {
  final out = <LinkIngredient>[];
  String? currentGroup;
  final items = RegExp(
    r'<li[^>]*class="(?:[^"]*\s)?c_mtr_li(?:\s[^"]*)?"[^>]*>([\s\S]*?)</li>',
  ).allMatches(html);
  for (final m in items) {
    final inner = m.group(1)!;
    final nameM = RegExp(
      r'<span[^>]*class="[^"]*\bt1?\b[^"]*"[^>]*>([\s\S]*?)</span>',
    ).firstMatch(inner);
    final amountM = RegExp(
      r'<span[^>]*class="[^"]*\ba\b[^"]*"[^>]*>([\s\S]*?)</span>',
    ).firstMatch(inner);
    final name = nameM == null
        ? ''
        : _htmlToText(nameM.group(1)!).replaceAll('\n', ' ').trim();
    if (name.isEmpty) continue;
    final amount = amountM == null
        ? ''
        : _htmlToText(amountM.group(1)!).replaceAll('\n', ' ').trim();
    final isHeader =
        amount == '：' ||
        amount == ':' ||
        name.endsWith('：') ||
        name.endsWith(':');
    if (isHeader) {
      final g = name.replaceAll(RegExp(r'[：:]\s*$'), '').trim();
      if (g.isNotEmpty) currentGroup = g;
      continue;
    }

    String ingName = name;
    double? qty;
    String? unit;
    if (amount.isNotEmpty) {
      final a = parseLinkAmount(amount);
      qty = a.qty;
      unit = a.unit;
    } else {
      final s = _splitIngredient(name);
      if (s != null) {
        ingName = s.name;
        qty = s.qty;
        unit = s.unit;
      }
    }
    if (ingName.isEmpty) continue;
    out.add(
      LinkIngredient(
        name: ingName,
        qty: qty,
        unit: unit,
        group: _lanfanIngredientGroup(currentGroup, ingName, rules),
      ),
    );
  }
  return out;
}

List<LinkStep> _parseMeishiSteps(String html) {
  final chunks = html.split(
    RegExp(r'<div[^>]*class="(?:[^"]*\s)?stepitem(?:\s[^"]*)?"[^>]*>'),
  );
  final out = <LinkStep>[];
  for (var i = 1; i < chunks.length; i++) {
    final chunk = chunks[i];
    final textMatch = RegExp(
      r'<p[^>]*class="(?:[^"]*\s)?stepdes(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
    ).firstMatch(chunk);
    final text = textMatch == null
        ? ''
        : _htmlToText(textMatch.group(1)!).trim();
    if (text.isEmpty) continue;
    final rawImg = _stepImageUrlRaw(chunk);
    out.add(
      LinkStep(
        text: text,
        imageUrl: rawImg == null ? null : _normalizeMeishiImageUrl(rawImg),
      ),
    );
  }
  return out;
}

String? _parseMeishiTips(String html) {
  final startM = RegExp(r'class="[^"]*\bskillw\b').firstMatch(html);
  if (startM == null) return null;
  final start = startM.start;
  final endMark = html.indexOf('烹饪技巧 end', start);
  final end = endMark >= 0
      ? endMark
      : (start + 4000 < html.length ? start + 4000 : html.length);
  final scope = html.substring(start, end);
  final tips = <String>[];
  for (final m in RegExp(
    r'<p[^>]*class="(?:[^"]*\s)?skilldes(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
  ).allMatches(scope)) {
    final t = _htmlToText(m.group(1)!).trim();
    if (t.isNotEmpty) tips.add(t);
  }
  return tips.isEmpty ? null : tips.join('\n');
}

// ---------------------------------------------------------------------------
// 日日煮（www.daydaycook.com）
// ---------------------------------------------------------------------------

/// 页面同时渲染移动端和桌面端两份 DOM：截到第二个「配料」标题前，只留第一份。
String _daydaycookFirstScreen(String html) {
  final h2s = RegExp(r'<h2[^>]*>\s*配料\s*</h2>').allMatches(html).toList();
  if (h2s.length >= 2) return html.substring(0, h2s[1].start);
  return html;
}

String? _parseDaydaycookName(String html) {
  final m = RegExp(r'<h1[^>]*>([\s\S]*?)</h1>').firstMatch(html);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
    if (t.isNotEmpty) return t;
  }
  final title = RegExp(r'<title[^>]*>([\s\S]*?)</title>').firstMatch(html);
  if (title != null) {
    var t = _htmlToText(title.group(1)!).replaceAll('\n', ' ').trim();
    t = t.replaceFirst(
      RegExp(r'\s*\|\s*DayDayCook\s*$', caseSensitive: false),
      '',
    );
    if (t.isNotEmpty) return t;
  }
  return null;
}

String? _parseDaydaycookDescription(String html) {
  for (final m in RegExp(
    r'<meta[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    if (!RegExp(
      r'''name=["']description["']''',
      caseSensitive: false,
    ).hasMatch(tag)) {
      continue;
    }
    final c = RegExp(
      r'''content=["']([^"']*)["']''',
      caseSensitive: false,
    ).firstMatch(tag);
    if (c != null) {
      final t = _decodeEntities(c.group(1)!).trim();
      if (t.isNotEmpty) return t;
    }
  }
  return null;
}

/// 把 `/_next/image?url=https%3A%2F%2F…&amp;w=…` 拆回原始图片地址。
String? _normalizeDaydaycookImage(String raw) {
  var s = _decodeEntities(raw).trim();
  if (s.startsWith('/_next/image')) {
    final u = Uri.tryParse(s);
    final orig = u?.queryParameters['url'];
    if (orig != null && orig.isNotEmpty) s = orig;
  }
  return _normalizeImageUrl(s);
}

String? _parseDaydaycookCoverUrl(String scope, String name) {
  for (final m in RegExp(
    r'<img[^>]*>',
    caseSensitive: false,
  ).allMatches(scope)) {
    final tag = m.group(0)!;
    if (!tag.contains('alt="$name"') && !tag.contains("alt='$name'")) {
      continue;
    }
    final src = RegExp(
      r'''\bsrc=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(tag);
    if (src != null) {
      final u = _normalizeDaydaycookImage(src.group(1)!);
      if (u != null) return _coverSize(u);
    }
    final set = RegExp(
      r'''\bsrcSet=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(tag);
    if (set != null) {
      final first = set.group(1)!.split(',').first.trim().split(' ').first;
      final u = _normalizeDaydaycookImage(first);
      if (u != null) return _coverSize(u);
    }
  }
  return null;
}

List<LinkIngredient> _parseDaydaycookIngredients(
  String scope,
  IngredientRuleSet? rules,
) {
  final startM = RegExp(r'<h2[^>]*>\s*配料\s*</h2>').firstMatch(scope);
  if (startM == null) return const [];
  final rest = scope.substring(startM.end);
  final endM = RegExp(r'<h2[^>]*>\s*分步说明\s*</h2>').firstMatch(rest);
  final section = endM == null ? rest : rest.substring(0, endM.start);

  final out = <LinkIngredient>[];
  String? currentGroup;
  final token = RegExp(
    r'<h3[^>]*>([\s\S]*?)</h3>'
    r'|<div class="flex justify-between items-center text-base md:text-lg[^"]*">'
    r'\s*<span class="text-gray-700">([\s\S]*?)</span>'
    r'\s*<span class="text-gray-900">([\s\S]*?)</span>\s*</div>',
  );
  for (final m in token.allMatches(section)) {
    if (m.group(1) != null) {
      final g = _htmlToText(m.group(1)!).replaceAll('\n', ' ').trim();
      if (g.isNotEmpty) currentGroup = g;
      continue;
    }
    final name = _htmlToText(m.group(2) ?? '').replaceAll('\n', ' ').trim();
    if (name.isEmpty) continue;
    final amount = _htmlToText(m.group(3) ?? '').trim();
    double? qty;
    String? unit;
    if (amount.isNotEmpty) {
      final a = parseLinkAmount(amount);
      qty = a.qty;
      unit = _daydaycookUnit(a.unit);
    }
    out.add(
      LinkIngredient(
        name: name,
        qty: qty,
        unit: unit,
        group: _daydaycookIngredientGroup(currentGroup, name, rules),
      ),
    );
  }
  return out;
}

String? _daydaycookUnit(String? unit) {
  final u = (unit ?? '').trim();
  if (u.isEmpty) return null;
  const map = {
    'pc': '个',
    'pcs': '个',
    'piece': '个',
    'pieces': '个',
    'slice': '片',
    'slices': '片',
    'strip': '条',
    'strips': '条',
    'tbsp': '汤匙',
    'tsp': '茶匙',
    'clove': '瓣',
    'cloves': '瓣',
    'cup': '杯',
    'cups': '杯',
    'bunch': '把',
    'can': '罐',
    'pack': '包',
    'package': '包',
  };
  return map[u.toLowerCase()] ?? u;
}

String _daydaycookIngredientGroup(
  String? sourceGroup,
  String name,
  IngredientRuleSet? rules,
) {
  final g = (sourceGroup ?? '').trim();
  if (g.isEmpty || g.contains('基本') || g.contains('一般')) {
    return rules?.lookup(name)?.grp ?? guessIngredientGroup(name);
  }
  return _lanfanIngredientGroup(g, name, rules);
}

List<LinkStep> _parseDaydaycookSteps(String scope) {
  final out = <LinkStep>[];
  final card = RegExp(
    r'<div class="flex flex-col border-b border-gray-200 pb-4">'
    r'([\s\S]*?)<h4[^>]*>[\s\S]*?</h4>\s*'
    r'<p[^>]*>([\s\S]*?)</p></div>',
  );
  for (final m in card.allMatches(scope)) {
    final text = _htmlToText(m.group(2)!).trim();
    if (text.isEmpty) continue;
    final imgM = RegExp(
      r'''<img[^>]*\bsrc=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(m.group(1)!);
    final img = imgM == null ? null : _normalizeDaydaycookImage(imgM.group(1)!);
    out.add(LinkStep(text: text, imageUrl: img));
  }
  if (out.isNotEmpty) return out;
  // 兜底：卡片 class 改版时，至少把「步骤 N」后面的正文捞出来
  final fallback = RegExp(r'<h4[^>]*>步骤\s*\d+</h4>\s*<p[^>]*>([\s\S]*?)</p>');
  for (final m in fallback.allMatches(scope)) {
    final text = _htmlToText(m.group(1)!).trim();
    if (text.isNotEmpty) out.add(LinkStep(text: text));
  }
  return out;
}

// ---------------------------------------------------------------------------
// 小红书（最小原型：标题 / 正文 / 封面）
// ---------------------------------------------------------------------------

String? _xhsNoteIdFromUrl(String url) => RegExp(
  r'/(?:explore|discovery/item|notes?|user/profile/[^/]+)/([0-9a-fA-F]{24})',
  caseSensitive: false,
).firstMatch(url)?.group(1);

String? _xhsText(dynamic v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// 从 HTML 里截出 `marker = { ... }` 的平衡大括号对象。
String? _extractAssignedJsonObject(String html, String marker) {
  final at = html.indexOf(marker);
  if (at < 0) return null;
  return _extractBalancedObject(html, at + marker.length);
}

String? _extractBalancedObject(String text, int from) {
  final start = text.indexOf('{', from);
  if (start < 0) return null;
  var depth = 0;
  var inString = false;
  var quote = '';
  var escaped = false;
  for (var i = start; i < text.length; i++) {
    final ch = text[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == quote) {
        inString = false;
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      inString = true;
      quote = ch;
      continue;
    }
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) return text.substring(start, i + 1);
    }
  }
  return null;
}

String _cleanXhsJsJson(String raw) => raw
    .replaceAll('undefined', 'null')
    .replaceAll(RegExp(r'new\s+Set\s*\([^)]*\)'), '[]')
    .replaceAll(RegExp(r'new\s+Map\s*\([^)]*\)'), '{}');

Map<String, dynamic>? _decodeXhsJsonObject(String raw) {
  for (final text in [raw, _cleanXhsJsJson(raw)]) {
    try {
      final d = jsonDecode(text);
      if (d is Map<String, dynamic>) return d;
    } catch (_) {
      // 继续试下一份清洗后的文本
    }
  }
  return null;
}

Map<String, dynamic>? _parseXiaohongshuState(String html) {
  final raw = _extractAssignedJsonObject(html, 'window.__INITIAL_STATE__');
  if (raw != null) {
    final full = _decodeXhsJsonObject(raw);
    if (full != null) {
      // 有的页面状态完整可解，有的夹了 `new Set(...)` 解析失败；
      // 只要里面能挖出 noteDetailMap，就继续走它。
      final direct = _findXiaohongshuNote(full, null);
      if (direct != null) return full;
    }
  }
  // 兜底：直接从页面脚本里截 `"noteDetailMap":{...}` 这一段，单独解 JSON。
  final at = html.indexOf('"noteDetailMap":');
  if (at < 0) return null;
  final obj = _extractBalancedObject(html, at + '"noteDetailMap":'.length);
  if (obj == null) return null;
  final detail = _decodeXhsJsonObject(obj);
  if (detail == null) return null;
  return {
    'note': {'noteDetailMap': detail},
  };
}

Map<String, dynamic>? _stringKeyedMap(Map<dynamic, dynamic> m) {
  final out = <String, dynamic>{};
  for (final e in m.entries) {
    if (e.key is String) out[e.key as String] = e.value;
  }
  return out;
}

bool _looksLikeXhsNote(Map<String, dynamic> m) {
  final title = m['title'];
  final desc = m['desc'];
  final hasText =
      (title is String && title.trim().isNotEmpty) ||
      (desc is String && desc.trim().isNotEmpty);
  final hasShape =
      m.containsKey('imageList') ||
      m.containsKey('noteId') ||
      m.containsKey('video') ||
      m.containsKey('type');
  return hasText && hasShape;
}

Map<String, dynamic>? _findXiaohongshuNote(
  Map<String, dynamic> root,
  String? noteId,
) {
  Map<dynamic, dynamic>? detailMap;
  void findDetail(dynamic v) {
    if (detailMap != null) return;
    if (v is Map) {
      if (v['noteDetailMap'] is Map) {
        detailMap = v['noteDetailMap'] as Map;
        return;
      }
      for (final x in v.values) {
        findDetail(x);
      }
    } else if (v is List) {
      for (final x in v) {
        findDetail(x);
      }
    }
  }

  findDetail(root);
  if (detailMap != null) {
    if (noteId != null && detailMap![noteId] is Map) {
      final entry = detailMap![noteId] as Map;
      final n = entry['note'];
      if (n is Map) {
        final m = _stringKeyedMap(n);
        if (m != null && _looksLikeXhsNote(m)) return m;
      }
    }
    for (final entry in detailMap!.values) {
      if (entry is Map) {
        final n = entry['note'];
        if (n is Map) {
          final m = _stringKeyedMap(n);
          if (m != null && _looksLikeXhsNote(m)) return m;
        }
      }
    }
  }

  Map<String, dynamic>? hit;
  void walk(dynamic v) {
    if (hit != null) return;
    if (v is Map) {
      final m = _stringKeyedMap(v);
      if (m != null && _looksLikeXhsNote(m)) {
        hit = m;
        return;
      }
      for (final x in v.values) {
        walk(x);
      }
    } else if (v is List) {
      for (final x in v) {
        walk(x);
      }
    }
  }

  walk(root);
  return hit;
}

List<String> _xhsImageUrls(Map<String, dynamic> note) {
  final out = <String>[];
  final list = note['imageList'];
  if (list is List) {
    for (final item in list) {
      final u = _xhsImageUrlFrom(item);
      if (u != null) out.add(u);
    }
  }
  return out;
}

String? _xhsImageUrlFrom(dynamic item) {
  if (item is String) return _normalizeXhsImageUrl(item);
  if (item is Map) {
    for (final key in const [
      'urlDefault',
      'url_default',
      'urlPre',
      'url_pre',
      'url',
      'originalUrl',
    ]) {
      final u = _normalizeXhsImageUrl(item[key]?.toString() ?? '');
      if (u != null) return u;
    }
    final info = item['infoList'];
    if (info is List) {
      for (final x in info) {
        final u = _xhsImageUrlFrom(x);
        if (u != null) return u;
      }
    }
  }
  return null;
}

String? _xhsCoverUrl(Map<String, dynamic> note, List<String> images) {
  if (images.isNotEmpty) return images.first;
  final fromCover = _xhsImageUrlFrom(note['cover']);
  if (fromCover != null) return fromCover;
  final video = note['video'];
  if (video is Map) {
    for (final key in const ['coverUrl', 'cover', 'image', 'firstFrame']) {
      final u = _xhsImageUrlFrom(video[key]);
      if (u != null) return u;
    }
  }
  return null;
}

String? _normalizeXhsImageUrl(String raw) {
  var s = _decodeEntities(raw).trim();
  if (s.isEmpty) return null;
  if (s.startsWith('//')) s = 'https:' + s;
  if (s.startsWith('http://')) s = 'https://' + s.substring(7);
  if (!s.startsWith('https://')) return null;
  return s;
}

/// 小红书页面常带两个 `og:image`：第一个是站点 logo（picasso-static），
/// 第二个才是笔记封面；这里跳过站点静态图，取真正的封面。
String? _xhsOgImage(String html) {
  for (final m in RegExp(
    r'<meta[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    if (!RegExp(
      r'''\bproperty=["']og:image["']''',
      caseSensitive: false,
    ).hasMatch(tag)) {
      continue;
    }
    final c = RegExp(
      r'''\bcontent=["']([^"']*)["']''',
      caseSensitive: false,
    ).firstMatch(tag);
    if (c == null) continue;
    final u = _decodeEntities(c.group(1)!).trim();
    if (u.isEmpty) continue;
    if (u.contains('picasso-static.xiaohongshu.com') ||
        u.contains('/fe-platform/')) {
      continue;
    }
    return u;
  }
  return null;
}

String? _xhsMetaContent(String html, {String? property, String? name}) {
  for (final m in RegExp(
    r'<meta[^>]*>',
    caseSensitive: false,
  ).allMatches(html)) {
    final tag = m.group(0)!;
    final matchProp =
        property != null &&
        RegExp(
          r'''\bproperty=["']''' + RegExp.escape(property) + r'''["']''',
          caseSensitive: false,
        ).hasMatch(tag);
    final matchName =
        name != null &&
        RegExp(
          r'''\bname=["']''' + RegExp.escape(name) + r'''["']''',
          caseSensitive: false,
        ).hasMatch(tag);
    if (!matchProp && !matchName) continue;
    final c = RegExp(
      r'''\bcontent=["']([^"']*)["']''',
      caseSensitive: false,
    ).firstMatch(tag);
    if (c == null) continue;
    final t = _decodeEntities(c.group(1)!).trim();
    if (t.isNotEmpty) return t;
  }
  return null;
}

/// 一条用料文本（「瘦肉丝 适量」「【万能鱼香汁】 1份」）拆成名字 + 数量。
({String name, double? qty, String? unit})? _splitIngredient(String raw) {
  final t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  var name = t;
  String? amount;
  final sp = t.lastIndexOf(' ');
  if (sp > 0) {
    name = t.substring(0, sp).trim();
    amount = t.substring(sp + 1).trim();
  } else {
    // 没有空格（新版页面可能把名字和数量紧贴着输出）：
    // 试「名字 + 数量」的写法，只认明确的量词/适量结尾，避免切坏菜名。
    final m = RegExp(
      r'^(.+?)\s*(适量|少许|少量|若干|按口味|[0-9０-９]+(?:\.[0-9０-９]+)?\s*(?:[a-zA-Z]{1,5}|[个只根片朵瓣段块条粒勺匙杯碗把颗份小大汤茶中盒包袋罐瓶]{0,3}))$',
    ).firstMatch(t);
    if (m != null) {
      name = m.group(1)!.trim();
      amount = m.group(2)!.trim();
    }
  }
  final a = parseLinkAmount(amount ?? '');
  return (name: name, qty: a.qty, unit: a.unit);
}

/// 模糊量词：数量栏留空，单位栏写原文（和 App 里「盐 适量」的存法一致）。
const Set<String> _vagueAmounts = {'适量', '少许', '少量', '若干', '按口味', '适量即可', '随意'};

/// 「适量」/「1根」/「3-4勺」/「半勺」→ (数量, 单位)。
///
/// 区间取下限（和截图识别一个口径）：编辑页的数量栏只收数字，
/// 「3-4勺」存不进去，取 3 比整串丢掉强。
({double? qty, String? unit}) parseLinkAmount(String raw) {
  var t = raw.replaceAll('\u00a0', ' ').trim();
  if (t.isEmpty) return (qty: null, unit: null);
  // 「1根（切丝）」这种括号里的说明不进单位
  final bracket = RegExp(r'[（(]').firstMatch(t);
  if (bracket != null && bracket.start > 0) {
    t = t.substring(0, bracket.start).trim();
  }
  if (t.isEmpty) return (qty: null, unit: null);
  if (_vagueAmounts.contains(t) || kVagueUnits.contains(t)) {
    return (qty: null, unit: t);
  }
  final half = _toHalfWidth(t);
  final m = RegExp(
    r'^([0-9]+(?:\.[0-9]+)?)(?:\s*(?:[-~—至]|到)\s*[0-9]+(?:\.[0-9]+)?)?\s*(.*)$',
  ).firstMatch(half);
  if (m != null) {
    final q = double.tryParse(m.group(1)!);
    final unit = m.group(2)!.trim();
    return (qty: q, unit: unit.isEmpty ? null : unit);
  }
  // 中文数字开头：半勺、两片、一小勺
  final cn = kCnNumber[t[0]];
  if (cn != null && t.length > 1) {
    final unit = t.substring(1).trim();
    return (qty: cn, unit: unit.isEmpty ? null : unit);
  }
  // 不是数字也不是模糊量（比如「一点点」）：整串当单位，至少不丢信息
  return (qty: null, unit: t);
}

List<LinkStep> _parseSteps(String? section) {
  if (section == null) return const [];
  // 按步骤块切：class 里单独一个 step 词才算（step-cover / step-text 不匹配）
  final chunks = section.split(
    RegExp(r'<div[^>]*class="(?:[^"]*\s)?step(?:\s[^"]*)?"[^>]*>'),
  );
  final out = <LinkStep>[];
  for (var i = 1; i < chunks.length; i++) {
    final chunk = chunks[i];
    final textMatch = RegExp(
      r'<p[^>]*class="(?:[^"]*\s)?step-text(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
    ).firstMatch(chunk);
    final text = textMatch == null
        ? ''
        : _htmlToText(textMatch.group(1)!).trim();
    final image = _stepImageUrl(chunk);
    if (text.isEmpty && image == null) continue;
    if (text.isEmpty) continue; // 编辑页不允许空步骤，纯图块跳过
    out.add(LinkStep(text: text, imageUrl: image));
  }
  if (out.isNotEmpty) return out;
  // 兜底：没有包 step 块时，把 step-text 和步骤图按顺序配起来
  final texts = RegExp(
    r'<p[^>]*class="(?:[^"]*\s)?step-text(?:\s[^"]*)?"[^>]*>([\s\S]*?)</p>',
  ).allMatches(section).toList();
  final imgs = RegExp(r'<img[^>]*\bsrc="([^"]+)"')
      .allMatches(section)
      .map((m) => m.group(1)!)
      .toList();
  for (var i = 0; i < texts.length; i++) {
    final text = _htmlToText(texts[i].group(1)!).trim();
    if (text.isEmpty) continue;
    out.add(
      LinkStep(
        text: text,
        imageUrl: i < imgs.length ? _stepImage(imgs[i]) : null,
      ),
    );
  }
  return out;
}

String? _stepImageUrl(String chunk) {
  final raw = _stepImageUrlRaw(chunk);
  return raw == null ? null : _stepImage(raw);
}

/// 取步骤块里的原始图片地址（img → background / background-image → poster）。
String? _stepImageUrlRaw(String chunk) {
  final img = RegExp(r'<img[^>]*\bsrc="([^"]+)"').firstMatch(chunk);
  if (img != null) return img.group(1)!;
  final bg = RegExp(r"""background(?:-image)?:\s*url\(\s*['"]?([^'")]+)""")
      .firstMatch(chunk);
  if (bg != null) return bg.group(1)!;
  final poster = RegExp(r'\bposter="([^"]+)"').firstMatch(chunk);
  if (poster != null) return poster.group(1)!;
  return null;
}

String? _stepImage(String raw) {
  final n = _normalizeImageUrl(raw);
  return n == null ? null : _stepSize(n);
}

String? _parseTips(String? section) {
  if (section == null) return null;
  final m = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?tips-text(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
  ).firstMatch(section);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).trim();
    if (t.isNotEmpty) return t;
  }
  // 兜底：去掉标题，剩下整段当小贴士
  final body = section.replaceFirst(
    RegExp(r'<h[1-3][^>]*>[\s\S]*?</h[1-3]>'),
    '',
  );
  final t = _htmlToText(body).trim();
  return t.isEmpty ? null : t;
}

String? _parseDescription(String html) {
  // 1) 如果页面正文渲染了说明块
  final m = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?(?:recipe-desc|recipe-description|desc)(?:\s[^"]*)?"[^>]*>([\s\S]*?)</div>',
  ).firstMatch(html);
  if (m != null) {
    final t = _htmlToText(m.group(1)!).trim();
    if (t.isNotEmpty) return t;
  }
  // 2) Nuxt SSR 状态里的 desc（老版页面只在 __NUXT__ 里有）
  final n = RegExp(r'\bdesc:"((?:[^"\\]|\\.)*)"').firstMatch(html);
  if (n != null) {
    final t = _unescapeJsString(n.group(1)!).trim();
    if (t.isNotEmpty) return t;
  }
  return null;
}

String? _parseCoverUrl(String html) {
  // 1) 封面块的内联背景图
  final box = RegExp(
    r"""<div[^>]*class="(?:[^"]*\s)?recipe-cover(?:\s[^"]*)?"[^>]*style="[^"]*background-image:\s*url\(\s*['"]?([^'")]+)""",
  ).firstMatch(html);
  if (box != null) {
    final u = _coverSize(_normalizeImageUrl(box.group(1)!) ?? box.group(1)!);
    if (u != null) return u;
  }
  // 2) 封面块里的 img
  final img = RegExp(
    r'<div[^>]*class="(?:[^"]*\s)?recipe-cover(?:\s[^"]*)?"[^>]*>[\s\S]{0,500}?<img[^>]*\bsrc="([^"]+)"',
  ).firstMatch(html);
  if (img != null) {
    final u = _coverSize(_normalizeImageUrl(img.group(1)!) ?? img.group(1)!);
    if (u != null) return u;
  }
  // 3) og:image
  final og =
      RegExp(r'<meta[^>]*(?:property|name)="og:image"[^>]*content="([^"]+)"')
          .firstMatch(html) ??
      RegExp(r'<meta[^>]*content="([^"]+)"[^>]*(?:property|name)="og:image"')
          .firstMatch(html);
  if (og != null) {
    final u = _coverSize(_normalizeImageUrl(og.group(1)!) ?? og.group(1)!);
    if (u != null) return u;
  }
  // 4) 第一张 alt 带「的做法」的菜谱图
  final alt =
      RegExp(r'<img[^>]*\bsrc="([^"]+)"[^>]*\balt="[^"]*的做法[^"]*"')
          .firstMatch(html) ??
      RegExp(r'<img[^>]*\balt="[^"]*的做法[^"]*"[^>]*\bsrc="([^"]+)"')
          .firstMatch(html);
  if (alt != null) {
    return _coverSize(_normalizeImageUrl(alt.group(1)!) ?? alt.group(1)!);
  }
  return null;
}

// ---------------------------------------------------------------------------
// 小工具
// ---------------------------------------------------------------------------

/// 补全协议、统一 https、解码 `&amp;`。不是 http(s) 地址返回 null。
String? _normalizeImageUrl(String raw) {
  var s = _decodeEntities(raw).trim();
  s = s.replaceAll('&amp;', '&');
  if (s.startsWith('//')) s = 'https:' + s;
  if (s.startsWith('http://')) s = 'https://' + s.substring(7);
  if (!s.startsWith('https://')) return null;
  return s;
}

/// 页面给的图是缩略规格（封面 640×520、步骤 800×600），对 1080 屏偏小。
/// 七牛的 imageView2 接口改 w/h 就能拿到同图更大规格（实测 1280 可用）。
String? _coverSize(String? url) =>
    url == null ? null : _resizeChuimg(url, w: 1280, h: 1040);

String _stepSize(String url) => _resizeChuimg(url, w: 1280, h: 960);

String _resizeChuimg(String url, {required int w, required int h}) {
  if (!url.contains('chuimg.com') || !url.contains('imageView2')) return url;
  return url.replaceFirstMapped(RegExp(r'/w/\d+/h/\d+'), (_) => '/w/$w/h/$h');
}

String _toHalfWidth(String s) => s.replaceAllMapped(RegExp(r'[０-９．]'), (m) {
  final c = m.group(0)!.codeUnitAt(0);
  if (c == 0xFF0E) return '.';
  return String.fromCharCode(c - 0xFEE0);
});

String _unescapeJsString(String raw) {
  try {
    final decoded = jsonDecode('"' + raw + '"');
    if (decoded is String) return decoded;
  } catch (_) {}
  return raw
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', '\r')
      .replaceAll(r'\t', '\t')
      .replaceAll(r'\/', '/')
      .replaceAll(r'\"', '"')
      .replaceAll(r'\\', '\\');
}

String _decodeEntities(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|[a-zA-Z]+);'), (m) {
    final e = m.group(1)!;
    switch (e) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
      case 'nbsp':
        return ' ';
      case 'ldquo':
        return '“';
      case 'rdquo':
        return '”';
      case 'lsquo':
        return '‘';
      case 'rsquo':
        return '’';
      case 'hellip':
        return '…';
      case 'mdash':
        return '—';
      case 'ndash':
        return '–';
      case 'middot':
        return '·';
    }
    if (e.startsWith('#x') || e.startsWith('#X')) {
      final v = int.tryParse(e.substring(2), radix: 16);
      if (v != null && v > 0) return String.fromCharCode(v);
    } else if (e.startsWith('#')) {
      final v = int.tryParse(e.substring(1));
      if (v != null && v > 0) return String.fromCharCode(v);
    }
    return m.group(0)!;
  });
}

/// HTML 片段 → 纯文本：块级标签换行、去标签、解实体、压掉多余空行。
String _htmlToText(String html) {
  var s = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(?:p|div|li|h[1-6]|tr)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'<[^>]+>'), '');
  s = _decodeEntities(s);
  final lines = s
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((l) => l.replaceAll('\u00a0', ' ').trim())
      .toList();
  final out = <String>[];
  for (final l in lines) {
    if (l.isEmpty) {
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
    } else {
      out.add(l);
    }
  }
  while (out.isNotEmpty && out.last.isEmpty) {
    out.removeLast();
  }
  return out.join('\n').trim();
}
