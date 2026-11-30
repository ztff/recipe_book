import '../platform/material_bridge.dart';

import '../core/constants.dart';
import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../data/image_store.dart';
import '../data/db.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';
import 'smooth.dart';

/// 首页的图文卡（1.9 P1 起是默认卡片）。
///
/// 1.8.7 及以前是「88px 缩略图 + 右侧三行」的紧凑行：一屏能看六道菜，
/// 但一张图都没有食欲——菜谱 App 的第一眼应该是"菜"，不是"条目"。
/// 现在改成 16:9 大图在上、文字在下的「一张纸上的照片」：
/// 图占满卡宽、圆角由卡片裁切，卡内只留三行（菜名 / 元信息 / 一个标签）。
///
/// 比例 1.9.1 从 4:3 收到 16:9（见 [kCoverAspect]）：4:3 时图高 264dp，
/// 比首页今日卡那张 198dp 的头牌还高，一屏只看得到 1.8 张卡。
///
/// 三行是硬上限（见 docs/ui-framework.md §6）：再多一行就要么挤、要么整屏
/// 变成文字墙。找不到菜的时候用搜索态，那里换回紧凑行。
class RecipeCard extends StatelessWidget {
  const RecipeCard({
    super.key,
    required this.recipe,
    required this.onTap,
    this.onLongPress,
  });

  final RecipeRow recipe;
  final VoidCallback onTap;

  /// 长按：把这道菜加进采购清单。
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = recipe.imagePath != null && recipe.imagePath!.isNotEmpty;
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        semanticLabel: recipe.name,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: kCoverAspect,
              child: hasImage
                  // 和详情页大封面共用 Hero tag：点进去时这张图自己长大。
                  ? Hero(
                      tag: AppMotion.coverTag(recipe.id),
                      child: Image.file(
                        imageFile(recipe.imagePath!),
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => _placeholder(scheme),
                      ),
                    )
                  : _placeholder(scheme),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.md,
                AppSpace.lg,
                AppSpace.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recipe.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.title,
                      height: 1.2,
                      fontWeight: AppType.titleWeight,
                      letterSpacing: -0.2,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs + 2),
                  Text(
                    _metaLine(recipe),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.3,
                      letterSpacing: 0.1,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (_chipOf(recipe) != null) ...[
                    const SizedBox(height: AppSpace.md - 2),
                    _MiniChip(
                      text: _chipOf(recipe)!,
                      highlight: recipe.cookCount > 0,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerLow,
    alignment: Alignment.center,
    child: Icon(
      Icons.ramen_dining_outlined,
      color: scheme.onSurfaceVariant,
      size: 32,
    ),
  );
}

/// 搜索态用的紧凑行（原 RecipeCard 的版式）。
///
/// 只有在「我知道要哪道菜」的时候才切过来：一屏八条，扫字比扫图快。
class RecipeCompactTile extends StatelessWidget {
  const RecipeCompactTile({
    super.key,
    required this.recipe,
    required this.onTap,
    this.onLongPress,
  });

  final RecipeRow recipe;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = recipe.imagePath != null && recipe.imagePath!.isNotEmpty;
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        semanticLabel: recipe.name,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SmoothClip(
                radius: AppRadius.control,
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: hasImage
                      ? Hero(
                          tag: AppMotion.coverTag(recipe.id),
                          child: Image.file(
                            imageFile(recipe.imagePath!),
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => _placeholder(scheme),
                          ),
                        )
                      : _placeholder(scheme),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.25,
                        fontWeight: AppType.titleWeight,
                        letterSpacing: -0.2,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      _metaLine(recipe),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        height: 1.3,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerLow,
    alignment: Alignment.center,
    child: Icon(
      Icons.ramen_dining_outlined,
      color: scheme.onSurfaceVariant,
      size: 24,
    ),
  );
}

/// 卡片唯一那行元信息：菜系 · 用时 · 难度（· 评分）。
///
/// 口味（家常味/酸甜味）不进卡片：一屏十张卡，四个字段一定截断，反而看不出
/// 重点。口味留给详情页。
String _metaLine(RecipeRow r) {
  final parts = <String>[
    r.cuisine,
    r.minutes.toString() + ' 分钟',
    difficultyLabel(r.difficulty),
  ];
  final rating = r.lastRating ?? 0;
  if (rating > 0) parts.add(rating.toString());
  return parts.join(' · ');
}

/// 每张卡最多一个标签：做过优先（墨底），否则第一个标签（描边）。
///
/// 1.9.41：做过的菜把「多久没做」也带出来——「做过 3 次」只说了次数，
/// 用户真正在比的是"这道菜是不是最近做的"。两件事挤在同一颗胶囊里，
/// 仍然只占一行，卡片的"三行硬上限"没破。
String? _chipOf(RecipeRow r) {
  if (r.cookCount > 0) {
    final last = r.lastCookedAt;
    final base = '做过 ' + r.cookCount.toString() + ' 次';
    return last == null ? base : base + ' · ' + agoLabel(last);
  }
  if (r.tags.isNotEmpty) return r.tags.first;
  return null;
}

/// 相对日期：今天 / 昨天 / N 天前 / N 个月前 / N 年前。
///
/// 不用"3 天前做过"这种整句：胶囊里已经在"做过 N 次"后面，再加"做过"会
/// 念两遍。按自然日算差值，不比小时——昨晚做的菜今天看应该是"昨天"。
String agoLabel(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final that = DateTime(t.year, t.month, t.day);
  final days = today.difference(that).inDays;
  if (days <= 0) return '今天';
  if (days == 1) return '昨天';
  if (days < 30) return days.toString() + ' 天前';
  if (days < 365) return (days ~/ 30).toString() + ' 个月前';
  return (days ~/ 365).toString() + ' 年前';
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.text, this.highlight = false});
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 普通标签：无底 + 发丝边；要突出的那个（做过几次）走墨色实底，
    // 一屏就它一个亮点。
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? scheme.secondaryContainer : null,
        border: highlight
            ? null
            : Border.all(color: scheme.outlineVariant, width: 1),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: highlight
              ? scheme.onSecondaryContainer
              : scheme.onSurfaceVariant,
          fontSize: AppType.label,
          height: 1.2,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
