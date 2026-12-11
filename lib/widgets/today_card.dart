import 'dart:io';

import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../core/screenshot_guess.dart';
import '../data/db.dart';
import '../data/image_store.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';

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

/// 封面判定的记忆：同一张封面只解一次。
///
/// 今日卡在列表页每帧都会 build，而判定要读文件、解一张 64 宽的缩略图。
/// 不记住的话，滚动时同一个封面会被反复解码，首页会因此掉帧。
final Map<String, bool> _coverPlateMemo = <String, bool>{};

/// 测试钩子：替换「这张封面要不要上纸带」的判定。
///
/// 真判据要读一张真实图片，而 widget test 里没有可解的文件——
/// 存在性测试会走 errorBuilder，判定永远落空。留一个口子，
/// 测试里直接说"这张算浅底"，不靠造图。
@visibleForTesting
Future<bool> Function(File file)? debugCoverPlateJudge;

/// 清掉判定记忆。测试里同一张假封面会被判成不同结果，不清会串。
@visibleForTesting
void debugClearCoverPlateMemo() => _coverPlateMemo.clear();

/// 这张封面是不是「浅底平色」——是的话白字压不住，得给它一条纸带。
///
/// 判据来自 [guessCoverPatchOfFile]：存下来的封面已经裁成 16:9，比例线索
/// 没了，只能看内容——一整片近白中性色 + 大量横向平色。从菜谱正文截图
/// 裁出来的封面必然两条都中，真照片很难同时中（白盘子有反光，桌布有纹理）。
///
/// 判不出来（文件读不了、解不出、图太小）一律当"不是"，退回原来的渐变：
/// 宁可保持现状，也不给一张正常照片平白压上一条纸带。
Future<bool> coverNeedsPlate(String path) async {
  final key = _coverMemoKey(path);
  final hit = _coverPlateMemo[key];
  if (hit != null) return hit;
  var plate = false;
  try {
    final file = imageFile(path);
    final judge = debugCoverPlateJudge;
    if (judge != null) {
      plate = await judge(file);
    } else {
      final guess = await guessCoverPatchOfFile(file);
      plate = guess?.likely ?? false;
    }
  } catch (_) {
    plate = false;
  }
  _coverPlateMemo[key] = plate;
  return plate;
}

/// 缓存键带上文件修改时间：换了封面图就重新判，不会拿旧结论套新图。
String _coverMemoKey(String path) {
  try {
    final stamp = imageFile(path).lastModifiedSync().millisecondsSinceEpoch;
    return path + '|' + stamp.toString();
  } catch (_) {
    return path;
  }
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
/// 改法（B' 分档）：判据说是"浅底平色"的封面，底部垫一条纸带，字改成墨色；
/// 正常照片一点不动，还是白字压渐变。
///
/// 纸带高度**跟着文字量走**，不按卡片百分比：135% 字号下菜名两行 + 理由一行
/// 本身就要 128dp，而 411 宽的卡总高只有 231dp，按"底部 35%"算出来只有 81dp，
/// 装不下会被裁。这里用 min 高度的 Column 从底部往上长，上面那条 28dp 的
/// 渐隐层把纸带边缘化开，不至于出现一道直线。
class _TodayCover extends StatefulWidget {
  const _TodayCover({
    required this.recipe,
    required this.reason,
    required this.shuffleChip,
  });

  final RecipeRow recipe;
  final String reason;

  /// 「换一个」由外面造好传进来——它是 [TodayCard] 的私有方法，
  /// 纸面版和图上版共用同一枚，不在这里再抄一遍样式。
  final Widget? shuffleChip;

  @override
  State<_TodayCover> createState() => _TodayCoverState();
}

class _TodayCoverState extends State<_TodayCover> {
  /// 要不要纸带。null 表示还没判出来——先按原来的渐变画，判完再切。
  bool? _plate;

  @override
  void initState() {
    super.initState();
    _judge();
  }

  @override
  void didUpdateWidget(covariant _TodayCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了菜（"换一个"或日期翻篇）要重判，别把上一张的结论留在这张上。
    if (oldWidget.recipe.imagePath != widget.recipe.imagePath) {
      _plate = null;
      _judge();
    }
  }

  Future<void> _judge() async {
    final path = widget.recipe.imagePath;
    if (path == null) return;
    final plate = await coverNeedsPlate(path);
    if (!mounted || _plate == plate) return;
    setState(() => _plate = plate);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plate = _plate == true;
    // 纸带 0.97：0.94 实拍时底下 6% 的正文还透得出来（深色主题下不明显，
    // 浅色主题下是米白纸带压黑字，会更脏）。往上推到 0.97，仍留 3%。
    //
    // 1.9.124：底色从 `surfaceContainerLow` 抬到 `surfaceContainerHigh`。
    // 1.9.123 定的 Low 是 #FBF6F0（浅色），而"正文截图"类封面的底色实测
    // #F6F6F6——两者差 5/255，纸带边界肉眼看不出来，卡上看成"正文中间忽然
    // 换了一段标题"，纸带等于白垫。抬到 High（浅色 #F2EAE1、深色 #282119）
    // 之后纸带是一块明显的米褐色，和白色封面、深色封面都分得开。
    // 注意：深色下 High 比 Low 亮一档，纸带会比以前"浮"一点——这是要的，
    // 纸带本来就是"压在图上的一张纸"，不该和照片融成一片。
    // 1.9.125：alpha 0.97 → 1.0（不透明）。
    //
    // 0.97 是 1.9.123 定的，本意是"纸带像压在图上的一张纸，透一点点"。
    // 拍照类封面下这点透出看不出来，可"正文截图"类封面底下就是成段的黑字，
    // 3% 的透出在深色底下足够把「放入生油，料酒翻炒片刻」这种整行读出来——
    // 一层极淡的残字浮在米褐纸带上，就是"看着脏"。纸带既然是纸，就做实心。
    final plateColor = scheme.surfaceContainerHigh;
    final nameColor = plate ? scheme.onSurface : const Color(0xFFFFFFFF);
    final reasonColor = plate
        ? scheme.onSurfaceVariant
        : const Color(0xD9FFFFFF);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(
          imageFile(widget.recipe.imagePath!),
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) => _placeholder(scheme),
        ),
        // 1.9.125：纸色蒙版，只在有纸带时叠。
        //
        // 纸带解决了"标题没底"，但没解决"图还在跟标题抢"：一张从菜谱正文
        // 裁出来的封面，纸带只盖住底部 88dp，上方还露着三四行清清楚楚的
        // 步骤文字，和菜名同场竞争。用户的原话是"看的太脏"。
        //
        // 压一层纸色的目的不是遮，是**把这张图从内容降级成底纹**——
        // 还认得出是那页菜谱，但读不下去，视线自然落到纸带上的菜名。
        //
        // 为什么敢整张压：挂的是 `if (plate)`。`plate` 来自 coverNeedsPlate →
        // guessCoverPatchOfFile 的"近白中性底 + 大量横向平色"判定，真照片
        // 两条都中不了，永远走不到这里。所以照片封面一个像素没动。
        //
        // 为什么深浅两档：浅色 surface 是 #FFFCF8，压白底截图是"洗淡"；
        // 深色 surface 是 #14100C，同一个 alpha 压下去只是加一点灰，白底
        // 仍是一块发亮的板。深色要更重，白底才真的沉进卡片里。
        //
        // 叠在 Image 之上、纸带之下：纸带是不透明的，压不压都一样，
        // 于是只有"露出来的那部分图"被压——正好是要压的那部分。
        if (plate)
          DecoratedBox(
            key: const ValueKey('today-card-veil'),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(
                alpha: _kPlateVeilAlpha(scheme.brightness),
              ),
            ),
          ),
        // 三段式压暗：0.62 → 0.22 → 0。两段的时候中间会留一道硬边，
        // 白字的底就"断"了，看起来像贴上去的标签。
        // 有纸带时不需要它——纸带自己就是底。
        if (!plate)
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
        if (widget.shuffleChip != null)
          Positioned(
            top: AppSpace.sm + 2,
            right: AppSpace.sm + 2,
            child: widget.shuffleChip!,
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (plate)
                Container(
                  key: const ValueKey('today-card-plate-fade'),
                  height: _kPlateFadeHeight,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        scheme.surfaceContainerHigh.withValues(alpha: 0),
                        plateColor,
                      ],
                    ),
                  ),
                ),
              Container(
                key: plate ? const ValueKey('today-card-plate') : null,
                color: plate ? plateColor : null,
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
                        color: plate
                            ? scheme.onSurfaceVariant
                            : const Color(0xCCFFFFFF),
                      ),
                    ),
                    SizedBox(height: AppSpace.xs),
                    Text(
                      widget.recipe.name,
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
                      widget.reason,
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

/// 纸带上沿那条渐隐有多高。
///
/// 1.9.123 定的 28：再窄压不住照片的硬边，再宽纸带本身就被吃掉了。
///
/// 1.9.125 加到 48。纸带抬到 High 之后，封面最后一行正文不再"融进纸带"，
/// 而是清清楚楚地紧贴在"今天做"上面一行（135% 字号行高 40dp，28 的渐隐
/// 只吃掉 3/4 行，剩下半行残字和纸带第一行黏在一起，深色下尤其明显）。
/// 48 正好一整行：那行正文要么整行淡到读不出，要么整行落在渐隐上方。
const double _kPlateFadeHeight = 48;

/// 纸色蒙版压多重（只有"正文截图"类封面才走这条，照片不叠）。
///
/// 第一版是 0.45 / 0.55，实拍发现压过头：白底封面压到 #FAF9F7，而纸带是
/// #F2EAE1——纸带抬档好不容易挣来的"边界"，被蒙版推回到只差 8 级，
/// 整张卡又成了一块米色。蒙版的本职是"把正文压退"，不是"把图压成纸"，
/// 压到"读不出"就够了，再往下压是在跟纸带抢对比度。
///
/// 0.38 是浅色下的落点：白底 #F6F6F6 压上 #FFFCF8 的 38% ≈ #FAF8F4，
/// 正文黑字抬到 #8E8C87 左右——看得出有字，读不成句，而且和纸带
/// #F2EAE1 拉开到 14 级，"上白下米"的层次回来了。
///
/// 深色给 0.62，比浅色重得多，而且和浅色不是同一条曲线：
/// 浅色是把白底"洗淡"，越浅越像纸；深色是把白底"压暗"，越重才越像底纹。
/// 0.48 实拍是一块 #8A8A8A 的浅灰板贴在深色卡顶上，比不压还跳；
/// 0.62 落到 #6B6B6B，正文黑字抬到 #5A5A5A——对比剩不到 3:1，读不出来了。
double _kPlateVeilAlpha(Brightness brightness) =>
    brightness == Brightness.dark ? 0.62 : 0.38;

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
