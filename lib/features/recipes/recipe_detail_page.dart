import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/dish_kind.dart';
import '../../core/motion.dart';
import '../../core/paths.dart';
import '../../widgets/photo_viewer.dart';
import '../../core/pick_image.dart';
import '../../core/servings_scale.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../data/image_store.dart';
import '../cook/cook_mode_page.dart';
import '../shopping/shopping_actions.dart';
import 'cover_pick.dart';
import 'recipe_edit_page.dart';
import 'lan_share_sheet.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import 'recipe_detail_sections.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_floating_action_bar.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/dish_glyph.dart';
import '../../widgets/glass.dart';
import '../../widgets/staggered_enter.dart';

class RecipeDetailPage extends StatefulWidget {
  const RecipeDetailPage({super.key, required this.recipeId});

  final int recipeId;

  @override
  State<RecipeDetailPage> createState() => _RecipeDetailPageState();
}

class _RecipeDetailPageState extends State<RecipeDetailPage> {
  RecipeDetail? _detail;

  /// 份量缩放。null 表示按菜谱原始份量显示；退出页面就丢，
  /// 数据库里的配方永远不动。
  int? _servingsOverride;

  int get _shownServings => _servingsOverride ?? _detail?.recipe.servings ?? 2;

  /// 有封面图、且封面还没收起来时，状态栏压在图上，要用白色图标；
  /// 收起后（或者根本没图）回到深色图标。不自己声明的话，页面没有
  /// AppBar 就没人管状态栏样式，会留成白色图标压在米色底上 ── 看不见。
  bool _lightStatusIcons = false;

  /// 滚动位置，只喂给顶栏标题用（1.9.60）。
  ///
  /// 没有封面的时候，顶栏展开态就是一条实底栏，紧贴着下面的大标题——
  /// 同一个菜名在一屏里写两遍。这里的做法是：没封面时顶栏标题先不出现，
  /// 等正文那个大标题滚出去了再淡进来；有封面时不动（白字压在图上，
  /// 那是这张页面的标识，不是重复）。
  final ValueNotifier<double> _scroll = ValueNotifier<double>(0);

  /// 页面滚动控制器。用 controller 而不是 NotificationListener：通知是在
  /// layout 阶段发的，在里面改 notifier 会在同一帧里反复标脏，release 下
  /// 实测能把整个页面拖死。listener 只在真正滚动时同步。
  final ScrollController _sc = ScrollController();

  void _onScroll() {
    final next = _sc.hasClients ? _sc.offset : 0.0;
    if (next != _scroll.value) _scroll.value = next;
  }

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _sc.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _syncStatusIcons(bool light) {
    if (_lightStatusIcons == light) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _lightStatusIcons == light) return;
      setState(() => _lightStatusIcons = light);
    });
  }

  void _reload() {
    setState(() {
      _detail = appDb.detail(widget.recipeId);
      _servingsOverride = null;
    });
  }

  void _bumpServings(int delta) {
    final base = _detail?.recipe.servings ?? 2;
    final next = (_shownServings + delta).clamp(kMinServings, kMaxServings);
    setState(() {
      // 转回原始份量就清掉覆盖值，避免显示「2 人份」却是被换算过的状态
      _servingsOverride = next == base ? null : next;
    });
  }

  Future<void> _edit() async {
    final savedId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => RecipeEditPage(recipeId: widget.recipeId),
      ),
    );
    if (savedId != null && mounted) _reload();
  }

  /// 没有头图时，标题旁边那枚「补一张封面」（1.9.49）。
  ///
  /// 以前补封面只有一条路：进编辑页 → 点封面。详情页本身是最容易发现
  /// "这道菜没图"的地方，却什么都不能做——1.9.48 在「封面缺失」页给到动作，
  /// 这一版把它补到用户真正停下来的这一页。有图时这枚按钮不出现。
  ///
  /// 1.9.88：链路收进 [addCoverInline]，这里只剩"补完刷新"。
  Future<void> _fixCover() async {
    final ok = await addCoverInline(context, widget.recipeId);
    if (ok && mounted) _reload();
  }

  Future<void> _delete() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('删除这道菜？'),
        content: const Text('食材、步骤和做菜记录会一起删掉，不能恢复。'),
        actions: [
          AppTextButton(
            // 1.9.113：确认框里的取消走中性灰，焦糖只留给要按的那一个。
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            // 1.9.113：删菜和「清空清单」「清空全部数据」一样不可逆，
            // 主按钮跟着走 error——1.9.112 只扫了带「清空/重置」字样的
            // 三个框，这一处的「删除」漏在焦糖里。
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final imgs = appDb.deleteRecipe(widget.recipeId);
      for (final n in imgs) {
        await deleteImageQuietly(n);
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    if (d == null) {
      return Scaffold(
        appBar: appTopBar(context, title: '菜谱'),
        body: const Center(child: Text('这道菜已被删除')),
      );
    }
    final r = d.recipe;
    final scheme = Theme.of(context).colorScheme;
    final hasImage = hasCoverImage(r.imagePath);
    // 底栏（加清单 / 开始烹饪）内容高 52 + 上下 8/12，提示条要让开这 72。
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _lightStatusIcons
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: AppBottomBarInset(
        // 提示条要让开底栏。1.9.126：不再写 88 / 72 两个字面量，
        // 直接问组件要（悬浮 88 / 贴底 72，都不含手势条）。
        height: AppFloatingActionBar.contentHeightOf(
          floating: floatingActionBarOf(context),
        ),
        child: Scaffold(
          // 1.9.125：底栏浮起来之后，列表要能从胶囊底下穿过去，否则最后一条
          // 步骤会在胶囊上沿被硬切一刀（1.8.7 首页吸顶栽的就是这一刀）。
          // 关掉悬浮时不开：那时底栏是一组裸按钮、没有底色，穿过去就是
          // 按钮直接压在正文上。
          extendBody: floatingActionBarOf(context),
          body: CustomScrollView(
            controller: _sc,
            slivers: [
              // 1.7.43 起不再用 Material 的 SliverAppBar。封面要的效果是
              // 「图铺在顶栏下面、上滑收成一条」，这里用一个自己写的
              // SliverPersistentHeader 实现：图在最底层，上面盖一层随滚动加深的
              // 面色 + 顶栏内容，收起后就是一条实底顶栏。
              SliverPersistentHeader(
                pinned: true,
                delegate: _CoverHeaderDelegate(
                  recipeId: r.id,
                  imagePath: hasImage ? imageFullPath(r.imagePath!) : null,
                  // 1.9.126：和首页列表卡、选菜网格、今日卡同一条判据——
                  // 判成"从正文裁出来的"那张不铺图，改画菜系色 + 首字。
                  coverIsShot: hasImage && r.coverIsShot,
                  title: r.name,
                  cuisine: r.cuisine,
                  topInset: MediaQuery.paddingOf(context).top,
                  surface: scheme.surface,
                  onSurface: scheme.onSurface,
                  onSurfaceVariant: scheme.onSurfaceVariant,
                  outlineVariant: scheme.outlineVariant,
                  placeholder: scheme.surfaceContainerHighest,
                  onBack: () => Navigator.of(context).maybePop(),
                  onShare: () => showLanShareSheet(
                    context,
                    recipeId: widget.recipeId,
                    recipeName: r.name,
                  ),
                  onEdit: _edit,
                  onDelete: _delete,
                  // 16:9 反推：392.7dp 宽 → 220.9dp（原来写死 200，比比例矮 9%）。
                  cover: (MediaQuery.sizeOf(context).width / kCoverAspect)
                      .clamp(0.0, 280.0),
                  // 色卡态没有图可看：那张原图正是"不该当封面"的东西。
                  onCoverTap: hasImage && !r.coverIsShot
                      ? () => showPhotoViewer(
                          context,
                          imageFullPath(r.imagePath!),
                          caption: r.name,
                        )
                      : null,
                  // 1.9.126：色卡态的「换一张封面」叠在头图左下角，贴着它
                  // 要换的那样东西；标题与正文之间不再夹一行按钮。
                  onFixCover: hasImage && r.coverIsShot ? _fixCover : null,
                  onLightBarChanged: _syncStatusIcons,
                  scroll: _scroll,
                ),
              ),
              SliverPadding(
                // 底部让位跟着底栏形态走：浮起来时给它一倍胶囊高，
                // 贴底时原来的 24 就够。
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  24 +
                      (floatingActionBarOf(context)
                          ? AppFloatingActionBar.clearanceOf(context)
                          : 0),
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // 1.8.3 进场：标题 → 说明 → 元信息 → 标签，40ms 一档，
                    // 整组 220ms 走完。只播一次，份量加减、编辑回来都不重播。
                    StaggeredEnter(
                      index: 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall,
                                ),
                              ),
                            ],
                          ),
                          // 没图的时候给一条能点的路，别让用户只能进编辑页
                          // （1.9.49）。有图就不出现，免得每次开菜谱都多一行。
                          // 1.9.80：颜色从焦糖改墨灰——底下「开始烹饪」才是这屏
                          // 唯一的焦糖，这里只是"顺手补一下"。
                          //
                          // 1.9.126：判成"截图裁的"这一类不再走这里。它有一张
                          // 头图（色卡），「换一张封面」叠在那块色卡上，贴着它
                          // 要换的东西；夹在大标题和正文之间会把这页开头读断。
                          if (!hasImage) ...[
                            const SizedBox(height: AppSpace.xs),
                            AppTextButton.icon(
                              onPressed: _fixCover,
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 18,
                              ),
                              label: const Text('补一张封面'),
                              height: 32,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (r.description != null && r.description!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      StaggeredEnter(
                        index: 1,
                        child: Text(
                          r.description!,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    // 1.9 P2：原来这里是七个带图标的胶囊（菜系、口味、用时、难度、
                    // 份量、类型、做过几次），135% 字号下要折三行，整块像工具栏。
                    // 现在把"分类信息"（菜系 · 口味 · 类型）压成一行灰字，
                    // 只给真正需要一眼看到的三个数（用时 / 难度 / 份量）留胶囊。
                    StaggeredEnter(
                      index: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _kindLine(r),
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              letterSpacing: 0.2,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _Meta(
                                icon: Icons.schedule,
                                text: r.minutes.toString() + ' 分钟',
                              ),
                              _Meta(
                                icon: Icons.trending_up,
                                text: difficultyLabel(r.difficulty),
                              ),
                              // 1.9.69：份量不在这里写了。食材标题行右侧已经
                              // 是同一个数字（还带 ± 能改），一屏两个「4 人份」
                              // 一起跳，看着像两个各自独立的设置。
                              // 同 1.9.60 的菜名：一屏只写一遍。
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (r.tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      StaggeredEnter(
                        index: 3,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final t in r.tags)
                              AppAssistChip(label: Text(t)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    detailSectionTitle(
                      context,
                      '食材',
                      // 「6 种」是个很有用的数字：备菜时一眼知道清单有多长。
                      hint: d.ingredients.length.toString() + ' 种',
                      trailing: servingsStepper(
                        context,
                        shownServings: _shownServings,
                        base: r.servings,
                        onMinus: () => _bumpServings(-1),
                        onPlus: () => _bumpServings(1),
                        onReset: () => setState(() => _servingsOverride = null),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...ingredientGroups(context, d, _shownServings),
                    // 1.8.90：模块之间统一 32（= 卡片间距 12 的近似两倍）。
                    // 之前各段都是 20，用料和步骤看起来像同一块内容。
                    const SizedBox(height: 32),
                    detailSectionTitle(context, '步骤'),
                    const SizedBox(height: 14),
                    ...stepTiles(context, d),
                    if (r.tips != null && r.tips!.trim().isNotEmpty) ...[
                      const SizedBox(height: 20),
                      detailSectionTitle(context, '小贴士'),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          // 贴士是一段"旁白"，用比纸再浅一档的底把它压成引文块，
                          // 不用描边——描边一多整页就像表单。
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          r.tips!.trim(),
                          style: TextStyle(
                            fontSize: AppType.body,
                            height: AppType.bodyHeight,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                    if (d.logs.isNotEmpty) ...[
                      const SizedBox(height: 32),
                      detailSectionTitle(context, '做过的记录'),
                      const SizedBox(height: 10),
                      for (final log in d.logs.take(5))
                        cookLogTile(context, log),
                    ],
                  ]),
                ),
              ),
            ],
          ),
          bottomNavigationBar: _actionBar(context, r, d),
        ),
      ),
    );
  }

  /// 底部两个按钮（加清单 / 开始烹饪）。
  ///
  /// 1.9.125：默认浮成一枚胶囊，`extendBody` 让列表从它底下穿过去；
  /// 关掉（`floatActionBar`）就退回原来那组贴着页尾的裸按钮。
  /// 两态用的是同一个 [Row]，只有外壳不同——按钮尺寸、间距一处都不改。
  Widget _actionBar(BuildContext context, RecipeRow r, RecipeDetail d) {
    final row = Row(
      children: [
        AppOutlinedButton.icon(
          onPressed: () => addRecipeToShopping(context, r),
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('加清单'),
          height: 52,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppFilledButton.icon(
            onPressed: d.steps.isEmpty
                ? null
                : () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CookModePage(detail: d),
                      ),
                    );
                    if (mounted) _reload();
                  },
            icon: const Icon(Icons.local_fire_department),
            label: Text(d.steps.isEmpty ? '还没有步骤，先编辑' : '开始烹饪'),
            height: 52,
          ),
        ),
      ],
    );
    if (!floatingActionBarOf(context)) {
      return SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: row,
      );
    }
    return AppFloatingActionBar(insetX: 16, child: row);
  }
}

/// 详情页顶部那一排小胶囊（菜系 / 口味 / 时长 / 难度 / 份量）。
///
/// 1.7.43：以前这个是手画的实心胶囊，跟下面「标签」用的 M3E assist 胶囊
/// 一个填充一个描边，两套样式摆在一起很乱。现在统一走同一个外壳。
class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppAssistChip(
      leading: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
      label: Text(text),
    );
  }
}

/// 详情页的顶栏 + 封面图（自己实现的一条 pinned sliver）。
///
/// Material 的 `SliverAppBar` 提供了 `flexibleSpace`，M3E 没有对应物；
/// 这里把两件事画在一起：底层是封面图，上面盖一层随滚动加深的面色，
/// 收起后只剩一条实底顶栏，图标和标题的颜色也跟着从白渐变到 onSurface。
class _CoverHeaderDelegate extends SliverPersistentHeaderDelegate {
  _CoverHeaderDelegate({
    required this.recipeId,
    required this.imagePath,
    required this.coverIsShot,
    required this.title,
    required this.cuisine,
    required this.topInset,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outlineVariant,
    required this.placeholder,
    required this.onBack,
    required this.onShare,
    required this.onEdit,
    required this.onDelete,
    required this.cover,
    required this.scroll,
    this.onCoverTap,
    this.onFixCover,
    this.onLightBarChanged,
  });

  final int recipeId;
  final String? imagePath;

  /// 1.9.126：这张封面是"从正文/整屏截图裁出来的"。true 时头图不铺图，
  /// 改画 `DishColorCover`（菜系色 + 首字），和列表卡、选菜网格、今日卡同一个样子。
  final bool coverIsShot;

  final String title;

  /// 色卡上那颗首字按菜系取色用。
  final String cuisine;
  final double topInset;
  final Color surface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outlineVariant;
  final Color placeholder;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// 1.9.4：封面高度按 `kCoverAspect`（16:9）从屏宽反推，不再写死 200。
  ///
  /// 200 是在 4:3 时代定的：那时 392.7dp 宽 ÷ 4:3 = 294.5，写 200 相当于
  /// 已经裁过一道（图只露出 68%）。1.9.1 全站改成 16:9 之后，同样的 200
  /// 变成"比比例更矮"，`BoxFit.cover` 又悄悄裁掉两侧 9.4%——同一张图在列表里
  /// 和详情页里取景不一样。按屏宽算就永远等于列表的比例：392.7 ÷ 16/9 = 220.9。
  ///
  /// 上限 280：平板（≥600dp 宽）上按比例算会是 337+，头图一屏就占完了，
  /// 详情页的第一屏应该给"名字 + 用时 + 份量"留位置。
  final double cover;

  final VoidCallback? onCoverTap;

  /// 色卡态头图左下角那枚「换一张封面」（1.9.126）。只有色卡态给，
  /// 没图的那类仍在标题下面用「补一张封面」，照片态不给。
  final VoidCallback? onFixCover;

  /// 1.9.60：页面滚动位置。没有封面时用它决定顶栏标题什么时候淡进来。
  final ValueListenable<double> scroll;

  /// 顶栏底色在「图」和「实底」之间切换时通知外层换状态栏图标色。
  final ValueChanged<bool>? onLightBarChanged;

  static const double _toolbar = 56;

  /// 顶栏四个图标背后那层圆底。直径按 M3EIconButton 的 sm 尺寸取 40——
  /// 体检方案写的是 24dp，那是图标的尺寸，照 24 画出来比图标还小，压不住。
  static const double _scrimSize = 40;

  /// 1.9.42：白图标直接压在封面上，遇到白瓷盘、蒸蛋这种浅色菜会糊成一团。
  /// 给每个图标垫一层半透明墨底，随收起进度 t 淡出——收起后底下已经是
  /// 实底面色，圆底再留着就是四个灰饼。
  ///
  /// 只在按钮外面垫，不加进 AppIconButton：这个圆底只属于"压在图上"这一种
  /// 场景，列表卡、顶栏那些地方不需要。
  Widget _scrimmed(Widget child, double t) {
    // 色卡态不垫：淡色卡上压一圈 34% 墨只会得到四个灰饼，图标换成墨色就够了。
    if (coverIsShot || t >= 0.99) return child;
    return Stack(
      alignment: Alignment.center,
      children: [
        IgnorePointer(
          child: Container(
            width: _scrimSize,
            height: _scrimSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1A1208).withValues(alpha: 0.34 * (1 - t)),
            ),
          ),
        ),
        child,
      ],
    );
  }

  @override
  double get minExtent => topInset + _toolbar;

  @override
  double get maxExtent => minExtent + (imagePath == null ? 0 : cover);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final double range = maxExtent - minExtent;
    final double t = range <= 0 ? 1.0 : (shrinkOffset / range).clamp(0.0, 1.0);
    // 1.9.126：「换一张封面」比整块头图先走。它只是贴在色块上的一个动作，
    // 跟着蒙版一路淡到 t=1 才没，回滚到顶时像被人突然按亮——一个开关。
    // 给它自己一条更早的曲线：t 过 0.12 开始退，0.62 之前退干净，剩下的行程里
    // 只有色块和蒙版在动。反向滚回时是慢慢浮出来，不是弹出来。
    final double fixFade = ((t - 0.12) / 0.5).clamp(0.0, 1.0);
    // 半收起是个分界：之前白字压在图上（状态栏也用白图标），之后实底。
    // 1.9.126：色卡态底下是菜系淡色，白图标会化掉，从一开始就该用墨色。
    // 1.9.126 实测：这个分界原来取 0.5，是个"几何中点"，不是对比度安全点——
    // t=0.5 时玻璃只压了 36% 的面色（`0.72 * t`），底下还是深色照片，
    // 墨色图标压上去几乎看不见（形成 `1.9.126-statustint\p50.png` 那张）。
    // 推到 0.78：那时玻璃已过 0.56，照片只剩一条残影，墨色才立得住；
    // 0.5–0.78 这段继续用白图标，它底下有顶部压暗（0.58→0.26）托着，比裸墨稳。
    onLightBarChanged?.call(imagePath != null && !coverIsShot && t < 0.78);
    // 展开时（t=0）压在图上，用白字；收起后回到正常的前景色。
    // 色卡态压的是淡色，起点直接就是墨色，不跟着 t 走。
    final Color baseTitle = coverIsShot ? onSurface : const Color(0xFFFFFFFF);
    final Color baseIcon = coverIsShot
        ? onSurfaceVariant
        : const Color(0xFFFFFFFF);
    final Color titleColor = Color.lerp(baseTitle, onSurface, t)!;
    final Color iconColor = Color.lerp(baseIcon, onSurfaceVariant, t)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (imagePath != null)
          // 判成截图的那张不给铺：铺开是一整屏糊字，比列表里的小卡更难看。
          if (coverIsShot)
            DishColorCover(
              key: const ValueKey('detail-cover-glyph'),
              name: title,
              cuisine: cuisine,
            )
          else
            GestureDetector(
              onTap: onCoverTap,
              // 1.8.3：和列表卡缩略图同一个 tag，点进来时这张图从 84×84 长成
              // 通栏封面。tag 里带菜谱 id，同名菜不会抢同一个 Hero。
              // 色卡态不包 Hero：列表那边色卡也没有 tag，两头对不上会直接抛。
              child: Hero(
                tag: AppMotion.coverTag(recipeId),
                child: Image.file(
                  File(imagePath!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(color: placeholder),
                ),
              ),
            )
        else
          ColoredBox(color: surface),
        // 1.8.95：封面上的两处光。都不新增元素，只改这张图的"材质"——
        // 1) 进光：左上到右下的暖白，照片不再像贴在图框里，像有窗光斜进来；
        // 2) 暗角：四角压暗，视线收回菜上。
        // 收起进度 t 越高，封面正滑到玻璃底下，两处光跟着淡出，不给玻璃添脏。
        // 色卡不参与：它是一块平色，加光只会变成"这里有一片没铺匀"。
        if (imagePath != null && !coverIsShot && t < 1)
          Positioned.fill(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0, 0.55, 1],
                        colors: [
                          const Color(0xFFFFF1DC)
                              .withValues(alpha: 0.08 * (1 - t)),
                          const Color(0xFFFFF1DC)
                              .withValues(alpha: 0.03 * (1 - t)),
                          const Color(0xFFFFF1DC).withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        // radius 是相对"短边"的比例：0.9 让四角到 7% 左右，
                        // 1.15 时角上只有 1%，等于没压（实测）。
                        radius: 0.9,
                        stops: const [0.45, 1],
                        colors: [
                          const Color(0xFF1A1208).withValues(alpha: 0),
                          const Color(0xFF1A1208)
                              .withValues(alpha: 0.12 * (1 - t)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        // 1.9.83：封面下沿原来是硬边——一张 16:9 的图，底边直接切到正文纸面，
        // 像把照片压在纸上用刀裁过。往下 24dp 用页面底色把它接住，图"落进"正文。
        // 只补这一条冷色过渡，不加光晕：进光/暗角已经在管图的材质，这里只管收边。
        if (imagePath != null && t < 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      surface.withValues(alpha: 0),
                      surface.withValues(alpha: (1 - t).clamp(0.0, 1.0)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 收起进度越高，这条越接近实底面色。
        // 1.8.2：收到只剩顶栏时改成毛玻璃——此时封面图正从这条下面滑过去，
        // 模糊能看见；展开状态下（t≈0）不加，否则等于把封面自己糊掉。
        // 1.9.125：强度不再写死 20，跟着外观页那根滑块走（同一个 sigma，
        // 顶栏只是按收起进度 t 线性淡入，免得收起途中整条栏突然"啪"地糊住）。
        if (t > 0.01)
          IgnorePointer(
            child: AppGlass(
              sigma: appSettings.value.glassSigma * t,
              opacity: 0.72 * t,
              color: surface,
              child: const SizedBox.expand(),
            ),
          ),
        // 图上的压暗渐变，只为保证白字看得清。
        // 1.8.4：从两段改成三段——顶栏正下方那段不再立刻淡到 0，
        // 浅色封面（比如白瓷盘）上白标题的对比度才稳。
        // 色卡态不叠：底下是菜系淡色，压一层黑只会把它压成脏灰。
        if (imagePath != null && !coverIsShot && t < 1)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: minExtent + 20,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.55, 1],
                    colors: [
                      const Color(0xFF000000).withValues(alpha: 0.58 * (1 - t)),
                      const Color(0xFF000000).withValues(alpha: 0.26 * (1 - t)),
                      const Color(0xFF000000).withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 1.8.4：玻璃顶栏和下面内容之间补一条细线。深色模式下封面本来
        // 就暗，玻璃几乎是同色块，没有这条分界，标题区和正文会糊成一片。
        if (t > 0.4)
          Positioned(
            top: minExtent - 1,
            left: 0,
            right: 0,
            height: 1,
            child: IgnorePointer(
              child: ColoredBox(
                color: outlineVariant.withValues(
                  alpha: 0.9 * ((t - 0.4) / 0.6).clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
        // 1.9.126：色卡态唯一能对它做的事——换一张。贴着色块左下角，
        // 不占"标题与正文之间"那一行（那一行会把"名字 → 这道菜是什么"读断）。
        // 它退场比蒙版早（fixFade）：淡出时顺带上让 6dp，跟着头图一起"收走"，
        // 而不是在 t=0.99 那一下凭空消失。
        if (coverIsShot && onFixCover != null && fixFade < 1)
          Positioned(
            left: AppSpace.lg,
            bottom: AppSpace.lg + 6 * fixFade,
            child: IgnorePointer(
              ignoring: fixFade > 0.01,
              child: Opacity(
                opacity: 1 - fixFade,
                child: AppTappable(
                  onTap: onFixCover,
                  // 不传 semanticLabel：M3ETappable 的 label 是合并而不是替换，
                  // 传了会把「换一张封面」读成两遍（U21b 踩过）。
                  child: Container(
                    key: const ValueKey('detail-cover-fix'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                      vertical: AppSpace.sm + 2,
                    ),
                    decoration: BoxDecoration(
                      color: surface.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 16,
                          color: onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '换一张封面',
                          style: TextStyle(
                            fontSize: AppType.caption,
                            height: 1.2,
                            color: onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: minExtent,
          child: Padding(
            padding: EdgeInsets.only(top: topInset),
            child: Row(
              children: [
                const SizedBox(width: 4),
                _scrimmed(
                  AppIconButton(
                    icon: Icon(Icons.arrow_back, color: iconColor),
                    tooltip: '返回',
                    onPressed: onBack,
                  ),
                  t,
                ),
                const SizedBox(width: 4),
                Expanded(
                  // 1.9.126：色卡态也走"滚出去再补名字"，和无图那套同一处。
                  // 只有照片态才常显——那时候顶栏标题是压在图上的一部分版式；
                  // 色卡是一块平色，首屏正下方就是同一句话的大标题，两行隔着
                  // 8dp 各写一遍名字，读起来像页面在自我介绍两次。
                  child: imagePath == null || coverIsShot
                      ? ValueListenableBuilder<double>(
                          valueListenable: scroll,
                          builder: (_, offset, _) {
                            // 正文大标题从 minExtent + 8 开始，一屏字号下大约
                            // 47dp 高：滚到 96 左右它已经出去，这时顶栏补上名字。
                            final a = ((offset - 96) / 24).clamp(0.0, 1.0);
                            if (a <= 0) return const SizedBox.shrink();
                            return Opacity(
                              opacity: a,
                              child: Text(
                                title,
                                key: const ValueKey('detail-bar-title'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: appTypeEmphasized(M3ETypeRole.titleLarge)
                                    .copyWith(color: onSurface),
                              ),
                            );
                          },
                        )
                      : Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: appTypeEmphasized(M3ETypeRole.titleLarge)
                              .copyWith(color: titleColor),
                        ),
                ),
                _scrimmed(
                  AppIconButton(
                    icon: Icon(Icons.share_outlined, color: iconColor),
                    tooltip: '发给附近设备',
                    onPressed: onShare,
                  ),
                  t,
                ),
                _scrimmed(
                  AppIconButton(
                    icon: Icon(Icons.edit_outlined, color: iconColor),
                    tooltip: '编辑',
                    onPressed: onEdit,
                  ),
                  t,
                ),
                _scrimmed(
                  AppIconButton(
                    icon: Icon(Icons.delete_outline, color: iconColor),
                    tooltip: '删除',
                    onPressed: onDelete,
                  ),
                  t,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant _CoverHeaderDelegate old) =>
      old.recipeId != recipeId ||
      old.imagePath != imagePath ||
      old.coverIsShot != coverIsShot ||
      old.title != title ||
      old.cuisine != cuisine ||
      old.onFixCover != onFixCover ||
      old.topInset != topInset ||
      old.surface != surface ||
      old.onSurface != onSurface ||
      old.onSurfaceVariant != onSurfaceVariant ||
      old.outlineVariant != outlineVariant ||
      old.cover != cover ||
      old.scroll != scroll ||
      old.placeholder != placeholder;
}

/// 详情页标题下面那行分类灰字：「江浙 · 咸鲜 · 主食」。
///
/// 这三样是"分类"，不是"数据"，做成灰字一行读完最省地方；用胶囊会把
/// 它们和"20 分钟 / 简单 / 2 人份"这种要一眼看到的数字混成一片。
String _kindLine(RecipeRow r) {
  final parts = <String>[
    if (r.cuisine.isNotEmpty) r.cuisine,
    if (r.taste.isNotEmpty) r.taste,
    if (r.kind.isNotEmpty)
      dishKindLabel(dishKindFromCode(r.kind) ?? DishKind.unknown),
    // 「做过几次」是状态不是数据，跟分类放一行，省掉一个胶囊。
    if (r.cookCount > 0) '做过 ' + r.cookCount.toString() + ' 次',
  ];
  return parts.join(' · ');
}
