import '../platform/material_bridge.dart';

import '../core/constants.dart';
import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../data/image_store.dart';
import '../data/db.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';
import 'cover_badge.dart';
import 'dish_glyph.dart';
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
    final hasImage = hasCoverImage(recipe.imagePath);
    final chip = _chipOf(recipe);
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        // 1.9.114：这里原来传 `semanticLabel: recipe.name`，而卡片里又渲染了
        // 一遍菜名 → 读屏念成「红烧排骨\n红烧排骨\n70 分钟 · 家常」。
        // AppTappable 内部是 Semantics(container: true)，不传 label 就会把
        // 子节点自然合成一句，名字只出现一次，后面的时间/菜系/人份也带上了。
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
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
                // 1.9.45：胶囊从"文字区第三行"挪到封面右上角当角标。
                // 原来有没有胶囊会让卡高差 20dp，两句话一样的卡片并排却参差；
                // 挪到图上之后卡高恒定，照片区也终于有了一点"信息"而不是纯背景。
                if (chip != null)
                  Positioned(
                    top: AppSpace.sm + 2,
                    right: AppSpace.sm + 2,
                    child: CoverBadge(
                      text: chip,
                      highlight: recipe.cookCount > 0,
                    ),
                  ),
              ],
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

/// 没有封面的菜，顶在列表最前面那一张「色卡」（1.9.84）。
///
/// 为什么只给一张：1.9.83 给无封面的行加了 40 的菜系色章，首页终于有了色彩节奏；
/// 但那还是"目录"。真正像图册的做法是让第一张没图的菜也占满 16:9 的版面——一整块
/// 菜系色 + 一个淡淡的首字水印，第二屏往下仍然是紧凑行。
///
/// **一屏只许一张**（`placeholderIndexFor` 只返回第一个）：全是色块就成了贴纸墙，
/// 而且一屏从 4 条降到 1.5 条，扫菜的速度会掉一半。给一张，是给"这一屏有个主角"，
/// 不是给每道菜都做主视觉。
///
/// 和信息卡一致的三件事：16:9、点击进详情、长按弹同一个菜单；文字区同样是菜名 + 一行
/// 元信息，所以和有图的卡并排时高度完全对齐。
class DishPlaceholderCard extends StatelessWidget {
  const DishPlaceholderCard({
    super.key,
    required this.recipe,
    required this.onTap,
    this.onLongPress,
    this.onAddPhoto,
  });

  final RecipeRow recipe;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// 就地补图（1.9.88）。传 null 时色卡退回 1.9.84 的纯标签形态。
  final VoidCallback? onAddPhoto;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chip = _chipOf(recipe);
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        // 1.9.114：同 RecipeCard——不传 label，让子节点自己合成一句。
        // 卡里那个「拍一张照片」是独立可点的，留着它自己的语义即可。
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 手机宽度下就是标准 16:9（390 宽 → 219）；但桌面 / 平板铺满
            // 1440 会算出 810 高，一张纯色卡把首屏吃干净、列表一条都露不出来
            // （ui_1957 / ui_1958 实测就是这么红的）。所以高度封顶 220：
            // 一整块色没有"裁切"问题，宽了就成一条色带，版面照样稳。
            //
            // 角标和「还没拍照片」必须**长在色块里**：外面再套一层 Stack 时，
            // 两个 Positioned 会把 Stack 撑得比色块高一截，字就掉到卡片底面上去了
            // （1.9.84 首拍就是"标签浮在色块下方一条浅色带上"）。StackFit.expand
            // 让它们永远贴着实色边缘。
            LayoutBuilder(
              builder: (context, box) {
                final h = (box.maxWidth * 9 / 16).clamp(0.0, 220.0);
                return SizedBox(
                  key: const ValueKey<String>('placeholder-cover'),
                  width: box.maxWidth,
                  height: h,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: DishGlyph.fillOf(scheme, recipe.cuisine),
                        alignment: Alignment.center,
                        // 水印不是信息：首字在行首那枚章里已经有了，这里只当纹理。
                        // 所以对它 EXCLUDE，读屏不会把菜名读两遍。
                        child: ExcludeSemantics(
                          child: Text(
                            _initial(recipe.name),
                            maxLines: 1,
                            style: TextStyle(
                              // 首字水印不属字阶：它是一片纹理，尺寸跟着卡片
                              // 高度走（96 号在这里大约填满封面），不随字号档位变。
                              fontSize: AppCoverMark.card,
                              height: 1,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface.withValues(
                                alpha: AppCoverMark.alphaOf(scheme),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (chip != null)
                        Positioned(
                          top: AppSpace.sm + 2,
                          right: AppSpace.sm + 2,
                          child: CoverBadge(
                            text: chip,
                            highlight: recipe.cookCount > 0,
                          ),
                        ),
                      // 1.9.84 这里只有一行「还没拍照片」：它说清了缺什么，但那四个
                      // 字是死的——想补图得点开菜谱，再点标题下面那行「补一张封面」，
                      // 从首页走到快门要四次点击。这张色卡本身就是"这道菜还没照片"
                      // 的那块空位（A4 的意义），空位上就该有快门（1.9.88）。
                      //
                      // 不做实心按钮：这一屏"要你按的那一个"是今日卡上的动作，
                      // 这里只给一圈极淡的描边，按下去才有状态层。也不用焦糖。
                      if (onAddPhoto != null)
                        Positioned(
                          left: AppSpace.md,
                          bottom: AppSpace.sm + 2,
                          child: _PhotoInvite(
                            onTap: onAddPhoto!,
                            scheme: scheme,
                          ),
                        )
                      else
                        Positioned(
                          left: AppSpace.md,
                          bottom: AppSpace.sm + 2,
                          child: Text(
                            '还没拍照片',
                            style: TextStyle(
                              fontSize: AppType.label,
                              height: 1.2,
                              letterSpacing: 0.2,
                              color: scheme.onSurface.withValues(alpha: 0.62),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 菜名首字，和 [DishGlyph] 取法一致（按 runes，不切半个字）。
  static String _initial(String name) {
    final t = name.trim();
    if (t.isEmpty) return '·';
    return String.fromCharCode(t.runes.first);
  }
}

/// 色卡左下角那枚「拍一张」（1.9.88）。
///
/// 为什么是描边胶囊而不是文字：1.9.84 那行「还没拍照片」是陈述句，用户读完
/// 只会去找"哪里能补"。给它一圈 1px 描边，它就从"说明"变成"这儿能按"，
/// 而不用占掉焦糖——这一屏的主动作还在今日卡上。
///
/// 为什么不用 [AppPill]：那个是"选中/未选中"的切换语言（无底、选中才实心），
/// 这里是一次性的动作，描边更接近 M3E 的 assist 形态，也不会被读成"已经选过了"。
///
/// 高度不写死：135% 字号下 13 会变成 17.55，写死 32 就压字；靠上下 6 的
/// 内距自己长到 33 左右，字再大一档也不会切。
class _PhotoInvite extends StatelessWidget {
  const _PhotoInvite({required this.onTap, required this.scheme});

  final VoidCallback onTap;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return AppTappable(
      key: const ValueKey<String>('placeholder-photo-invite'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      // 读屏听到的是动作，不是那句"还没拍照片"
      semanticLabel: '拍一张照片',
      semanticButton: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: scheme.onSurface.withValues(alpha: 0.22),
            width: 1,
          ),
        ),
        child: Text(
          '拍一张',
          maxLines: 1,
          style: TextStyle(
            fontSize: AppType.caption,
            height: 1.2,
            letterSpacing: 0.2,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface.withValues(alpha: 0.82),
          ),
        ),
      ),
    );
  }
}

/// 无封面菜谱：纸面上的清单行（1.9.44）。
///
/// 以前没封面的菜跟有图的一起走 [RecipeCompactTile]：96dp 白卡 + 72dp 米色占位块
/// + 一个碗。它和 300dp 的大图卡排在同一条列表里，一屏要在大图与细条之间来回切，
/// 体量差 3 倍而卡片间距只有 12dp，节奏压不住（docs/ui-list-rhythm-1.9.md）。
///
/// 现在不套卡、不画占位块：菜名 + 元信息 + 行尾一枚淡相机，组内用发丝线分隔。
/// 有图的菜是"图册"，没图的是"目录"——把轻重分开，而不是让两种卡片互相打架。
///
/// 有三件事特意跟大图卡保持一致：点击进详情、长按弹同一个菜单、做过几次的胶囊
/// 照样显示（以前细行把「做过 1 次 · 今天」丢了，同一道菜换个版式就少一条信息）。
class RecipeListRow extends StatelessWidget {
  const RecipeListRow({
    super.key,
    required this.recipe,
    required this.onTap,
    this.onLongPress,
    this.showDivider = true,
    this.trailing,
    this.showCookChip = true,
  });

  final RecipeRow recipe;
  final VoidCallback onTap;

  /// 长按：和大图卡一样，弹「开始做 / 加到采购清单」。
  final VoidCallback? onLongPress;

  /// 组内最后一行不画分隔线，否则线会孤零零浮在组尾。
  final bool showDivider;

  /// 行尾换成别的东西（1.9.48）。
  ///
  /// 默认那枚淡相机只说"这道菜还差一张照片"，没有热区——补图在详情页做，
  /// 列表里多一个热区只会让长按更难命中。但在「封面缺失」那一页，
  /// 缺的是**已知读不出来的图**，那里就该直接给一个能点的动作。
  final Widget? trailing;

  /// 行尾那枚「做过 N 次」胶囊显不显示。
  ///
  /// 「封面缺失」页关掉它：那一页要的是"补一张"，历史次数是噪音，
  /// 留着还会把元信息挤成「江浙 · 20 分…」。
  final bool showCookChip;

  /// 行首那枚菜系色章显不显示：只在**没有可读封面**的行上显示。
  ///
  /// 搜索态也走这个行，那时菜可能有封面；有封面就不该再有一枚色章。
  bool get _showGlyph => !hasCoverImage(recipe.imagePath);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chip = showCookChip ? _chipOf(recipe) : null;
    return Column(
      children: [
        AppTappable(
          onTap: onTap,
          onLongPress: onLongPress,
          // 1.9.114：不传 label，子节点合成「红烧排骨 70 分钟 · 家常」；
          // 行首那枚菜系章的单个首字已由 DishGlyph 自己排掉。
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.md - 2),
            child: Row(
              children: [
                // 1.9.83：没封面的行在行首放一枚菜系色章。有封面的行不放
                // ——那张照片本身就是它的色点，再来一枚是两块颜色打架。
                if (_showGlyph) ...[
                  DishGlyph(name: recipe.name, cuisine: recipe.cuisine),
                  const SizedBox(width: AppSpace.md),
                ],
                Expanded(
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
                      const SizedBox(height: AppSpace.xs),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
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
                          ),
                          if (chip != null) ...[
                            const SizedBox(width: AppSpace.sm),
                            _MiniChip(
                              text: chip,
                              highlight: recipe.cookCount > 0,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                // 行尾这枚相机只说一件事：这道菜还差一张照片。别给它单独的点击区
                // ——补图在详情页里做，列表里多一个热区只会让长按更难命中。
                trailing ??
                    Icon(
                      Icons.photo_camera_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Container(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
      ],
    );
  }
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
    final hasImage = hasCoverImage(recipe.imagePath);
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onTap,
        onLongPress: onLongPress,
        // 1.9.114：不传 label，靠子节点合成一句（同 RecipeCard）。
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
                        fontSize: AppType.cardTitle,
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
