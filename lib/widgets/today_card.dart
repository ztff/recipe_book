import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../data/db.dart';
import '../data/image_store.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';
import 'dish_glyph.dart';

/// 今日卡的高度上限。
///
/// 手机照旧按 16:9 走：一张图铺满屏宽，是 1.9.1 定的调子，不改。
/// 但桌面/平板宽屏下 16:9 会把这张卡算到 700 多（1440 的窗口 ≈ 790），
/// 整张卡比一屏还高，首屏连一道菜都露不出来——「今天做」是引子，不该占满门面。
///
/// 640 宽以内 16:9 算出来都不到 320（手机上 430 宽 ≈ 242），所以这条上限
/// 只对宽屏生效，手机观感一点没动。
const double kTodayCardMaxHeight = 320;

/// 今日卡占多高：16:9 与封顶取小。
double todayCardHeight(double width) {
  if (!width.isFinite || width <= 0) return kTodayCardMaxHeight;
  final byRatio = width / kCoverAspect;
  return byRatio < kTodayCardMaxHeight ? byRatio : kTodayCardMaxHeight;
}

/// 纸面版（没有封面）的基准高度。
///
/// 1.9.57 给"有图"那张卡加了 320 的上限，纸面版只是跟着一起被截住——
/// 但它本来就不该按图片比例算：卡上只有左上「今天做」、底部菜名 + 一句理由，
/// 320 里空着两百多（1440 桌面实测就是这样一块留白）。
///
/// 1.9.58 让纸面版按文字走，不再借 16:9：100% 字号 176，135% → 238，
/// 150% → 264，再大就压在 320 上。手机从 220 收到 176，桌面从 320 收到 176。
const double kTodayCardPaperHeight = 176;

/// 纸面版占多高：基准 × 字号缩放，下限保底、上限仍是 [kTodayCardMaxHeight]。
///
/// [textScale] 传 1.0 表示 100% 字号。拿不到（0 / 负数 / NaN）按 1.0 处理，
/// 不给 0 高度的空卡，也不给无穷高。
double todayCardPaperHeight(double textScale) {
  final s = (!textScale.isFinite || textScale <= 0) ? 1.0 : textScale;
  final scaled = kTodayCardPaperHeight * s;
  if (scaled < kTodayCardPaperHeight) return kTodayCardPaperHeight;
  if (scaled > kTodayCardMaxHeight) return kTodayCardMaxHeight;
  return scaled;
}

/// 首页顶部的「今天」卡（1.9 P1）。
///
/// 为什么需要它：一本离线菜谱最容易变成"存了两百道、每天还是不知道吃啥"。
/// 这张卡把「今天做什么」变成一个可执行的东西——一张大图、一句理由、
/// 一个开始按钮，不用先去筛、再去搜。
///
/// 版式照 Crouton / NYT 的做法：**图上叠字**。白字必须配底部渐变压暗，
/// 否则遇到浅色菜（白灼虾、蒸蛋）字会直接消失。
///
/// 1.9.2：撤掉图上那颗「开始做」实底按钮。它把「今天做什么」做成了
/// 一份日程表——只能照着执行；而这张卡真正该干的是"看一眼就点进去"，
/// 想开火在详情页那颗主按钮上做。撤掉后卡面只剩菜名 + 一句理由，
/// 也不再是整屏唯一一个饱和色块。
///
/// 1.9.45：这张卡其实有**两种版式**，取决于有没有封面。有图 → 图上叠字；
/// 没图 → 纸面版（纸底墨字 + 左上「今天做」 + 右下淡相机）。理由见 build() 里
/// 那段注释：白色写死在一个浅底上，只会得到一块"灰蒙蒙的坏图"。
///
/// 1.9.55：右上角多一枚「换一个」。1.9.1 起的规矩是卡上只给一个答案，
/// 刷到今天不想吃的就没有退路——这枚按钮把队列往下推一步。它刻意做得轻：
/// 小字、无边框、不抢角标的位置。只有一道菜时
/// 传 `onShuffle: null`，按钮不出现——给一个点了没反应的按钮比不给更糟。
///
/// 1.9.123：有图版左上角原来有一枚墨底「今天做」徽章，压在封面左上角——
/// 而封面是用户自己拍/裁的，左上角常常正是那张图的标题，徽章一盖就吃掉头一个字。
/// 现在徽章撤掉，「今天做」挪到底部文字区第一行，和无图版那行小字同一处同一个词。
class TodayCard extends StatelessWidget {
  const TodayCard({
    super.key,
    required this.recipe,
    required this.reason,
    required this.onOpen,
    this.onLongPress,
    this.onShuffle,
  });

  final RecipeRow recipe;

  /// 一句话理由：「12 天没做了」/「还没做过」/「今天做过」。
  final String reason;
  final VoidCallback onOpen;

  /// 长按：弹「开始做 / 加到采购清单」的菜单。
  ///
  /// 撤掉图上那颗按钮之后，这张卡是首页最大的一块"今天该做这道"的暗示，
  /// 开火入口就该还挂在这儿——只是从常驻按钮挪进长按。
  final VoidCallback? onLongPress;

  /// 换一道：把队列往下走一步。为空表示没有"下一道"可换。
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = hasCoverImage(recipe.imagePath);
    // 1.9.45：没封面的时候不再"灰底 + 白字"。
    //
    // 原来无图走 _placeholder（浅底 + 一个碗），字却仍然写死白色、压在 62% 的
    // 黑色渐变上——浅色主题下整块灰蒙蒙，字也发灰，读起来像一张坏图。
    // 图上叠字这套版式的前提是"有一张图"，没图就该换纸面：纸底、墨字、
    // 左上角一个小标签说明它是"今天做"，右下角一枚淡相机说明"这道菜还差张照片"。
    if (!hasImage) {
      return AppCard(
        clipBehavior: Clip.antiAlias,
        child: AppTappable(
          onTap: onOpen,
          onLongPress: onLongPress,
          // 1.9.114：原来传 `semanticLabel: '今天做 ' + recipe.name`，卡里又各
          // 排了一遍「今天做」和菜名 → 读屏念「今天做 葱油拌面 / 今天做 /
          // 葱油拌面 / 今天做过 · 用了 20 分钟」。不传 label，子节点合成一句。
          child: _PaperBox(
            child: Container(
              color: scheme.surfaceContainerLow,
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '今天做',
                        style: TextStyle(
                          fontSize: AppType.label,
                          height: 1.2,
                          letterSpacing: 1.2,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      if (onShuffle != null)
                        _shuffleChip(scheme: scheme, dark: false),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              recipe.name,
                              maxLines: 2,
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
                            Text(
                              reason,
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
                      const SizedBox(width: AppSpace.md),
                      // 和列表里的清单行同一个记号：这道菜还没拍照片。
                      Icon(
                        Icons.photo_camera_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    // 1.9.126：判成"截图裁的"封面不铺图，改画菜系色 + 首字——和首页列表卡、
    // 选菜网格用的是同一个 `DishColorCover`。
    //
    // 这一条原来走的是 `_TodayCover` 的"纸色蒙版 + 纸带"：那是给"图还行、
    // 只是白字压不住"准备的降级。可一张从正文截出来、裁成 16:9 的封面，
    // 压得再淡也还是几行糊字，它缺的不是对比度，是信息。整块换成色更干净，
    // 也让同一道菜在首页和选菜页长得一样。
    if (recipe.coverIsShot) {
      return AppCard(
        clipBehavior: Clip.antiAlias,
        child: AppTappable(
          onTap: onOpen,
          onLongPress: onLongPress,
          child: _SizeClamp(
            child: _TodayGlyph(
              recipe: recipe,
              reason: reason,
              // 淡色卡上用"无底"那套：白字带 62% 黑底是给压暗的照片准备的，
              // 摆在一块浅色上就是一块脏灰。
              shuffleChip: onShuffle == null
                  ? null
                  : _shuffleChip(scheme: scheme, dark: false),
            ),
          ),
        ),
      );
    }
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onOpen,
        onLongPress: onLongPress,
        // 1.9.114：同上，不传 label，靠子节点合成一句。
        child: _SizeClamp(
          child: _TodayCover(
            recipe: recipe,
            reason: reason,
            shuffleChip: onShuffle == null
                ? null
                : _shuffleChip(scheme: scheme, dark: true),
          ),
        ),
      ),
    );
  }

  /// 「换一个」：一枚小字按钮。
  ///
  /// 两套皮肤同一句话、同一个角，只是底色不同——
  /// 图上必须有自己的一块底（压在浅色菜上时白字会消失），纸面上就不加底，
  /// 免得纸面版凭空多出一块"按钮"的重量。点击区域靠外边距撑到 44dp 以上。
  ///
  /// 1.9.55 实机改过一版：最初左边还配了一枚 `shuffle` 图标（13px），
  /// 135% 字号下那两条交叉的箭头读起来就是一个「×」——第一眼像"关掉这张卡"。
  /// 三个字已经说清了，加图标只是多一个会被误解的记号，去掉。
  ///
  /// 1.9.123：底色从 30% 黑（0x4D000000）提到 62%（0x9E000000）。30% 压纯白
  /// 只能到 #B3B3B3，白字其实一直很勉强——深色主题下封面多半深调，看不出来；
  /// 浅色主题一换，胶囊成了浅灰块，白字浮在上面。62% 压纯白落到 #666，
  /// 白字对比约 5.7:1，什么底都保得住；深色下封面本身暗，这层几乎融进背景，
  /// 只在浅封面上显形，正好是"需要一块底的时候它才在"。
  Widget _shuffleChip({required ColorScheme scheme, required bool dark}) =>
      AppTappable(
        onTap: onShuffle,
        semanticLabel: '换一个',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Container(
            key: const ValueKey('today-card-shuffle'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: dark ? const Color(0x9E000000) : null,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              '换一个',
              style: TextStyle(
                fontSize: AppType.caption,
                height: 1.2,
                color: dark ? const Color(0xE6FFFFFF) : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
}

/// 有封面的今日卡：一张铺满的照片 + 底部菜名。
///
/// 批一 U01：原来这里是一张照片 + 三段式压暗 + 写死白字。压暗方案的前提
/// 是"封面是张照片"，可用户从菜谱正文截图里裁出来的封面是**浅灰底 + 黑字**，
/// 压暗层只是把灰压得更暗，黑字还在，白字压上去逐字重叠，整行读不出来。
///
/// 批一给这类封面垫过纸带、压过纸色蒙版；1.9.126 把"这张封面是不是截图裁的"
/// 判出来入库（`recipes.cover_kind`），那类封面改走 [_TodayGlyph] 画色卡，
/// 所以这里只剩"真照片"一条路，纸带、蒙版、渐隐整段删掉。
class _TodayCover extends StatelessWidget {
  const _TodayCover({
    required this.recipe,
    required this.reason,
    required this.shuffleChip,
  });

  final RecipeRow recipe;
  final String reason;

  /// 「换一个」由外面造好传进来——它是 [TodayCard] 的私有方法，
  /// 纸面版、色卡版、图上版共用同一枚，不在这里再抄一遍样式。
  final Widget? shuffleChip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 1.9.126：这里只剩"真照片"一种情况——判成"截图裁的"封面在 [TodayCard]
    // 就被 `_TodayGlyph` 接走了，所以原来那套"纸色蒙版 + 纸带"整段退场：
    // 一张只剩中间一条的整屏截图，压淡了还是几行糊字，它缺的不是对比度。
    const nameColor = Color(0xFFFFFFFF);
    const reasonColor = Color(0xD9FFFFFF);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(
          imageFile(recipe.imagePath!),
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) => _placeholder(scheme),
        ),
        // 三段式压暗：0.62 → 0.22 → 0。两段的时候中间会留一道硬边，
        // 白字的底就"断"了，看起来像贴上去的标签。
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                Color(0x9E000000),
                Color(0x38000000),
                Color(0x00000000),
              ],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
        ),
        if (shuffleChip != null)
          Positioned(
            top: AppSpace.sm + 2,
            right: AppSpace.sm + 2,
            child: shuffleChip!,
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1.9.123：这行「今天做」原来是一枚墨底徽章，压在封面左上角。
                    // 封面是用户自己拍/裁的，左上角往往正是那张图的标题，
                    // 徽章一盖就把标题的头一个字吃掉。挪到文字区第一行，
                    // 封面一个像素不遮，和纸面版那行小字也就成了同一处、同一个词。
                    Text(
                      '今天做',
                      style: TextStyle(
                        fontSize: AppType.label,
                        height: 1.2,
                        letterSpacing: 1.2,
                        color: const Color(0xCCFFFFFF),
                      ),
                    ),
                    SizedBox(height: AppSpace.xs),
                    Text(
                      recipe.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppType.title,
                        height: 1.2,
                        fontWeight: AppType.titleWeight,
                        letterSpacing: -0.2,
                        color: nameColor,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        height: 1.3,
                        color: reasonColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerLow,
    alignment: Alignment.center,
    child: Icon(
      Icons.ramen_dining_outlined,
      color: scheme.onSurfaceVariant,
      size: 40,
    ),
  );
}

/// 判成"截图裁的"封面：整块菜系色 + 首字水印 + 墨字（1.9.126）。
///
/// 底色和那颗首字直接复用 `DishColorCover`——首页列表卡、选菜网格用的就是它，
/// 同一道菜在哪一页都是同一个色、同一个字。这里只负责在它上面铺三行字。
///
/// 文字用 `onSurface`，不分亮暗两套：`fillOf` 在浅色下给的是 .87 的淡底
/// （墨字压得住），深色下是 .20 的深底（onSurface 本来就是浅色），
/// 同一个写法两边都成立。
class _TodayGlyph extends StatelessWidget {
  const _TodayGlyph({
    required this.recipe,
    required this.reason,
    required this.shuffleChip,
  });

  final RecipeRow recipe;
  final String reason;
  final Widget? shuffleChip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      key: const ValueKey('today-card-glyph'),
      fit: StackFit.expand,
      children: [
        DishColorCover(
          name: recipe.name,
          cuisine: recipe.cuisine,
          // 菜名和理由压在左下角，水印往右让开——居中会和菜名叠成一团。
          alignment: const Alignment(0.55, 0),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '今天做',
                    style: TextStyle(
                      fontSize: AppType.label,
                      height: 1.2,
                      letterSpacing: 1.2,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  ?shuffleChip,
                ],
              ),
              const Spacer(),
              Text(
                recipe.name,
                maxLines: 2,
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
              Text(
                reason,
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
    );
  }
}

/// 按 [todayCardHeight] 给卡定高。
///
/// 原来是 `AspectRatio(kCoverAspect)`：宽度有多大，高度就跟着 16:9 有多大。
/// 手机上没问题，桌面上就一路算到 790 高（1.9.57 实测：1440 的窗口里
/// 这张卡把列表整个顶出首屏）。换成"宽 → 高"的函数，只改高度，
/// 两套皮肤（有图 / 纸面）的横向结构一行没动。
class _SizeClamp extends StatelessWidget {
  const _SizeClamp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      // 给测试留个抓手：以前量的是内部 AspectRatio，现在高度是算出来的，
      // 得有个固定 key 才量得到"卡面"本身（纸面版没有 Image 可量）。
      key: const ValueKey('today-card-box'),
      width: double.infinity,
      height: todayCardHeight(constraints.maxWidth),
      child: child,
    ),
  );
}

/// 纸面版定高：不跟着宽度走，跟着字号走。
///
/// 1.9.58 之前纸面版也用 [_SizeClamp]，也就是"宽度 / 16:9，再封 320"——
/// 桌面上 320 高里只放了两行字，中间一大片空；手机上 220 也偏松。
/// 纸面版没有照片，没有理由占一个照片的位置，高度就按文字量给。
class _PaperBox extends StatelessWidget {
  const _PaperBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 字号缩放取 14px 正文的倍率：135% 字号 → 1.35 → 卡高 238。
    final scaled = MediaQuery.textScalerOf(context).scale(14);
    final scale = scaled <= 0 ? 1.0 : scaled / 14;
    return SizedBox(
      key: const ValueKey('today-card-paper-box'),
      width: double.infinity,
      height: todayCardPaperHeight(scale),
      child: child,
    );
  }
}
