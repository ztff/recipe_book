import '../data/db.dart';
import 'constants.dart';
import 'servings_scale.dart';

/// 把一道菜排成可复制 / 可系统分享的纯文本（1.9.151）。
///
/// 只带文字：菜名、分类与用时份量、简介、按组排列的用料、编号步骤、小贴士。
/// 不带图片路径、内部 id、收藏/想做/做菜记录这类只属于本机的状态——收的人
/// 拿到的是能直接照着做的一份菜谱。
///
/// [servings] 给了就按详情页当前显示的份量换算用料；没给按菜谱原始份量。
String formatRecipeShareText(RecipeDetail detail, {int? servings}) {
  final r = detail.recipe;
  final base = r.servings;
  final target = (servings != null && servings > 0) ? servings : base;
  final out = StringBuffer();
  final name = r.name.trim().isEmpty ? '未命名菜谱' : r.name.trim();
  out.writeln('【' + name + '】');

  final meta = <String>[];
  final cuisine = r.cuisine.trim();
  final taste = r.taste.trim();
  if (cuisine.isNotEmpty) meta.add(cuisine);
  if (taste.isNotEmpty) meta.add(taste);
  if (r.minutes > 0) meta.add(r.minutes.toString() + ' 分钟');
  meta.add(target.toString() + ' 人份');
  meta.add(difficultyLabel(r.difficulty));
  out.writeln(meta.join(' · '));

  final desc = r.description?.trim() ?? '';
  if (desc.isNotEmpty) {
    out.writeln();
    out.writeln(desc);
  }

  // 用料按组归拢，主料 → 辅料 → 调料优先，其他自定义组按首次出现的顺序接在后面。
  final grouped = <String, List<IngredientRow>>{};
  for (final i in detail.ingredients) {
    final name = i.name.trim();
    if (name.isEmpty) continue;
    final grp = i.grp.trim().isEmpty ? '主料' : i.grp.trim();
    grouped.putIfAbsent(grp, () => []).add(i);
  }
  if (grouped.isNotEmpty) {
    final order = <String>[];
    for (final g in kIngredientGroups) {
      if (grouped.containsKey(g)) order.add(g);
    }
    for (final g in grouped.keys) {
      if (!order.contains(g)) order.add(g);
    }
    out.writeln();
    out.writeln('用料');
    for (final g in order) {
      out.writeln(g + '：');
      for (final i in grouped[g]!) {
        final qty = scaledQtyText(i.qty, i.unit, base, target).trim();
        final line = i.name.trim();
        out.writeln(qty.isEmpty ? '- ' + line : '- ' + line + ' ' + qty);
      }
    }
  }

  final steps = <String>[];
  for (final s in detail.steps) {
    final text = s.text.trim();
    if (text.isNotEmpty) steps.add(text);
  }
  if (steps.isNotEmpty) {
    out.writeln();
    out.writeln('做法');
    for (var i = 0; i < steps.length; i++) {
      final lines = steps[i].split('\n');
      out.writeln((i + 1).toString() + '. ' + lines.first.trimRight());
      for (final line in lines.skip(1)) {
        out.writeln('   ' + line.trimRight());
      }
    }
  }

  final tips = r.tips?.trim() ?? '';
  if (tips.isNotEmpty) {
    out.writeln();
    out.writeln('小贴士');
    out.writeln(tips);
  }

  return out.toString().trimRight();
}