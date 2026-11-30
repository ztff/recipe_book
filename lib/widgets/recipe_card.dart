
import '../platform/material_bridge.dart';

import '../core/constants.dart';
import '../core/motion.dart';
import '../data/image_store.dart';
import '../data/db.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';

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
    final text = Theme.of(context).textTheme;
    final hasImage = recipe.imagePath != null && recipe.imagePath!.isNotEmpty;
    // 1.8.7：卡片从「比纸面深一点的米块」改成「比纸面更白（深色下更亮）
    // 的一张纸 + 一根发丝线」。底色和描边都由 AppCard / 卡片主题兜底——
    // 底色比背景深的时候，一整屏看下来像几个脏印子，越看越廉价。
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        semanticLabel: recipe.name,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            // 内容比缩略图矮的时候（没有标签的那种）垂直居中，别让字全挤在
            // 上面、底下留一坨空白——那一眼就能看出"没排过版"。
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: hasImage
                      // 1.8.3：缩略图和详情页大封面用同一个 Hero tag，
                      // 点进去时这张图自己长大，不再整页硬切。
                      // 圆角由这里的 ClipRRect 负责，飞行途中沿用起点的圆角，
                      // 落到详情页后被通栏封面接管。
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
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            recipe.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // 菜名比元信息大整整一档、字重压到 w600、
                            // 字距收 -0.2：中文字号不拉开的时候，靠收紧字距
                            // 也能读出"标题感"。
                            style: text.titleMedium?.copyWith(
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if ((recipe.lastRating ?? 0) > 0)
                          Row(
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 15,
                                color: scheme.primary.withValues(alpha: 0.9),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                recipe.lastRating.toString(),
                                style: text.labelMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      recipe.cuisine +
                          ' · ' +
                          recipe.taste +
                          ' · ' +
                          recipe.minutes.toString() +
                          ' 分钟 · ' +
                          difficultyLabel(recipe.difficulty),
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                        letterSpacing: 0.1,
                      ),
                    ),
                    if (recipe.tags.isNotEmpty || recipe.cookCount > 0) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in recipe.tags.take(3))
                            _MiniChip(text: t),
                          if (recipe.cookCount > 0)
                            _MiniChip(
                              text:
                                  '做过 ' +
                                  recipe.cookCount.toString() +
                                  ' 次' +
                                  _lastText(recipe.lastCookedAt),
                              highlight: true,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _lastText(DateTime? d) {
    if (d == null) return '';
    final days = DateTime.now().difference(d).inDays;
    if (days <= 0) return '（今天）';
    if (days == 1) return '（昨天）';
    if (days < 30) return '（' + days.toString() + ' 天前）';
    return '（' + (days ~/ 30).toString() + ' 个月前）';
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerHighest,
    alignment: Alignment.center,
    child: Icon(
      Icons.ramen_dining_outlined,
      color: scheme.onSurfaceVariant,
      size: 28,
    ),
  );
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.text, this.highlight = false});
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 1.8.7：普通标签从「实心米块」退成「无底 + 发丝边」，只在卡片里留一层
    // 极淡的轮廓；真正要突出的那个（做过几次）走墨色实底，一屏就它一个亮点。
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? scheme.secondaryContainer : null,
        border: highlight
            ? null
            : Border.all(color: scheme.outlineVariant, width: 1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: highlight
              ? scheme.onSecondaryContainer
              : scheme.onSurfaceVariant,
          fontSize: 11.5,
          height: 1.2,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
