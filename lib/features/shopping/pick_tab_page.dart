import '../../platform/material_bridge.dart';

import '../../core/nav_intents.dart';
import '../../core/design_tokens.dart';
import '../../core/bottom_bar_extent.dart';
import '../../data/image_store.dart';
import '../../core/servings_scale.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import 'random_pick_sheet.dart';
import 'shopping_flow.dart';
import 'shopping_page.dart';
import 'shopping_plan.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/dish_glyph.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/empty_glow.dart';

/// 「选菜」一级页：帮你决定吃什么，选完直接生成清单。
///
/// 这里不再放搜索框和菜系/标签筛选——那些是「我已经知道要哪道菜」的场景，
/// 归「菜谱」页；本页只管「还不知道吃什么」：随机、按人数、按常做/高分挑。
/// 两边都摆一套筛选，只会让人分不清哪个才是找菜的地方。
class PickTabPage extends StatefulWidget {
  const PickTabPage({super.key});

  @override
  State<PickTabPage> createState() => _PickTabPageState();
}

class _PickTabPageState extends State<PickTabPage> {
  /// 新选中的菜按几人份。null 表示跟随每道菜自己写的份量。
  int? _people;

  /// 卡片排序：常做 / 高分 / 最近（默认最近，和菜谱页默认一致）。
  String _sort = 'recent';

  /// 选中的菜 → 这次按几人份做。不改菜谱本身。
  final Map<int, int> _servings = {};

  /// 已选框里要显示菜名，存一份，省得每次 build 都查库。
  final Map<int, String> _names = {};

  /// 流只建一次：写在 build 里每次 setState 都会重订阅、重跑查询。
  late final Stream<List<RecipeRow>> _stream = appDb.watchRecipes();

  /// 顶部「清单 x / y · 查看」那一条。库里的 watch 流是单订阅的，
  /// 所以这条和 [_stream] 分开建。
  late final Stream<List<ShoppingRow>> _shopBanner = appDb.watchShopping();

  List<RecipeRow> _sorted(List<RecipeRow> rows) {
    final out = [...rows];
    if (_sort == 'cook') {
      out.sort((a, b) => b.cookCount.compareTo(a.cookCount));
    } else if (_sort == 'rating') {
      out.sort((a, b) => (b.lastRating ?? 0).compareTo(a.lastRating ?? 0));
    } else {
      out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return out;
  }

  /// 选中时的份量：用户在上方定了人数就照那个来，否则用菜谱自己的。
  int _baseServings(RecipeRow r) =>
      (_people ?? r.servings).clamp(kMinServings, kMaxServings);

  void _toggle(RecipeRow r) {
    setState(() {
      if (_servings.containsKey(r.id)) {
        _servings.remove(r.id);
        _names.remove(r.id);
      } else {
        _servings[r.id] = _baseServings(r);
        _names[r.id] = r.name;
      }
    });
  }

  void _bump(RecipeRow r, int delta) {
    final next = (_servings[r.id] ?? _baseServings(r)) + delta;
    if (next < kMinServings || next > kMaxServings) return;
    setState(() => _servings[r.id] = next);
  }

  int get _totalServings => _servings.values.fold(0, (a, b) => a + b);

  Future<void> _random() async {
    final picked = await showRandomPickSheet(context);
    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() {
      _servings.clear();
      _names.clear();
      for (final r in picked) {
        // 随机结果按菜谱自己的份量，和清单页的骰子保持一致；
        // 上面那个「按 N 人份」只作用于手动点选的菜。
        _servings[r.id] = r.servings.clamp(kMinServings, kMaxServings);
        _names[r.id] = r.name;
      }
    });
  }

  Future<void> _openList() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ShoppingPage()));
  }

  Future<void> _submit({required bool append}) async {
    if (_servings.isEmpty) return;
    final dishes = <PickedDish>[];
    for (final e in _servings.entries) {
      final r = appDb.recipeById(e.key);
      if (r == null) continue;
      dishes.add(PickedDish(recipeId: r.id, name: r.name, servings: e.value));
    }
    final msg = applyPickedDishes(dishes, append: append);
    if (!mounted) return;
    if (msg == null) {
      _snack('这几道菜都还没写用料');
      return;
    }
    _snack(msg);
    // 提交过就把已选清掉：留着的话再点一次「追加」会把同一批菜
    // 再加一遍，清单里的量直接翻倍。
    setState(() {
      _servings.clear();
      _names.clear();
    });
    // 生成完直接进清单页看一眼，顺手勾已买；追加就留在选菜页继续挑。
    if (!append) await _openList();
  }

  void _snack(String text) {
    if (!mounted) return;
    appSnack(text, context: context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 底栏内容高约 68，提示条要让开它。
    return AppBottomBarInset(
      height: 68,
      // 1.9.121：主壳开了 extendBody（磨砂背后要有内容），body 变全屏高，
      // 这一页自己的 68 高操作条会落到底栏胶囊底下。把它整页抬到胶囊上方：
      // 抬的高度 = 胶囊本身 + 底栏自己吃掉的系统手势条。
      //
      // 1.9.122：另外补一个 `AppSpace.sm` 的呼吸。胶囊从 110 压到 70 之后，
      // 这个 clearance 的数值变得**精确等于胶囊顶边**——以前它比实际多含一圈
      // border，那点误差正好被当成呼吸，实测有 8.8dp 缝；现在误差没了，
      // 操作条直接贴上胶囊（实测 3.4dp）。呼吸必须显式给，不能靠误差。
      //
      // 同时把 MediaQuery 底部的 padding 清掉——手势条已经由上面那截让位
      // 负责，操作条内部的 SafeArea 再吃一次就会多出一条空白。
      child: Padding(
        padding: EdgeInsets.only(
          bottom: bottomBarClearanceOf(context) + AppSpace.sm,
        ),
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: Scaffold(
            appBar: appTabBar(
              context,
              title: '选菜',
              actions: [
                if (_servings.isNotEmpty)
                  AppTextButton(
                    onPressed: () => setState(() {
                      _servings.clear();
                      _names.clear();
                    }),
                    child: const Text('清空'),
                  ),
                const SizedBox(width: 4),
              ],
            ),
            body: StreamBuilder<List<RecipeRow>>(
              stream: _stream,
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: AppProgress.circular());
                }
                final rows = _sorted(snap.data!);
                return Column(
                  children: [
                    _shoppingBanner(scheme),
                    if (_servings.isNotEmpty) _selectedBar(scheme),
                    _decideBar(scheme),
                    _peopleBar(scheme),
                    _sortBar(scheme),
                    Expanded(
                      child: rows.isEmpty
                          ? _empty(scheme)
                          : LayoutBuilder(
                              builder: (context, c) {
                                final cols = c.maxWidth >= 900
                                    ? 5
                                    : (c.maxWidth >= 600 ? 3 : 2);
                                // 卡片高度不能靠固定宽高比：名字和「时长 · 菜系」
                                // 会随系统字号放大，字号一大文字区就顶出去
                                // （360dp / 135% 实测溢 13px）。这里按「封面 + 文字区」
                                // 估一个绝对高度，文字区随字号增量长。
                                // 1.9.127 A3：页边距 12 → AppSpace.page，这里必须跟着改，
                                // 否则算出来的卡片宽度比实际宽 16/cols，高度就偏矮。
                                // 中间那个 10 是既有值——真实 crossAxisSpacing 是
                                // AppSpace.md(12)，差 2 是 1.7 就留下的，这次不动它，
                                // 免得一次改两件事说不清是谁造成的。
                                final tileW =
                                    (c.maxWidth -
                                        AppSpace.page * 2 -
                                        (cols - 1) * 10) /
                                    cols;
                                final scale = MediaQuery.textScalerOf(context)
                                    .scale(1);
                                // 83 是 1.0 字号下文字区实测要的高度（含内边距），
                                // 每放大 1 倍字号再多给 43，实测 135% 要 98 左右。
                                // 1.9.73：卡片上「时长 · 菜系」和「N 人份」从 12 收到
                                // 13，文字区多出约 1dp（1.0）到 3dp（135%），这里跟着抬；
                                // 不抬就是 0.875px 的 RenderFlex overflow。
                                final textRoom =
                                    83 +
                                    (43 * (scale - 1)).clamp(0, 90).toDouble();
                                return GridView.builder(
                                  // 1.9.127 A3 批一：这一页原来是 12，是三个主 tab 里
                                  // 唯一不跟首页/统计对齐的。`AppSpace.page` 的注释
                                  // 1.8.7 就写了「页面左右留白统一用它」，选菜没回填。
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpace.page,
                                    2,
                                    AppSpace.page,
                                    20,
                                  ),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        crossAxisSpacing: AppSpace.md,
                                        mainAxisSpacing: AppSpace.md,
                                        mainAxisExtent:
                                            tileW / kCoverAspect + textRoom,
                                      ),
                                  itemCount: rows.length,
                                  itemBuilder: (context, i) => _PickCard(
                                    recipe: rows[i],
                                    servings: _servings[rows[i].id],
                                    onTap: () => _toggle(rows[i]),
                                    onMinus: () => _bump(rows[i], -1),
                                    onPlus: () => _bump(rows[i], 1),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  // 1.9.127 A3 批二补漏：底栏是通栏纸条，纸条里的字要和上面的
                  // 大标题、网格卡、胶囊同一条左缘（20），原来这里是 16。
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.page,
                    8,
                    AppSpace.page,
                    8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          // 1.9.91：这里原来写「还没选菜 / 已选 N 道」，而顶部胶囊
                          // 写的是「清单 2/16」——两个数一个叫清单一个叫已选，
                          // 读起来像同一件事的两个答案。现在底栏一律说「本单」
                          // （这一单要加的菜），「清单」只留给顶部那条料单进度；
                          // 清单页的卡头用的也是「本单 N 道 · 共 M 人份」，
                          // 选完提交过去，同一个说法接着用。
                          // 1.9.124（批二 U12）：空态原来左边「本单还没挑」、
                          // 右边再补一句「点一道菜，加进本单」——同色同档并排，
                          // 而带方向的那句在最不显眼的位置。现在空态只说一句，
                          // 有菜时照旧报数。
                          _servings.isEmpty
                              ? '点一道菜，加进本单'
                              : '本单 ' +
                                    _servings.length.toString() +
                                    ' 道 · 共 ' +
                                    _totalServings.toString() +
                                    ' 人份',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      // 1.9.119：本单空着时这两颗按钮下线；1.9.124 连右边那句方向
                      // 也并进左边了，空态底栏只剩一句话。
                      if (_servings.isNotEmpty) ...[
                        AppTextButton(
                          onPressed: () => _submit(append: true),
                          child: const Text('追加'),
                        ),
                        const SizedBox(width: 4),
                        AppFilledButton.icon(
                          onPressed: () => _submit(append: false),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('生成清单'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 「今天吃什么」+「搜菜谱」：前一个是不知道吃什么的出口，
  /// 后一个把「我知道要哪道菜」交回菜谱页，本页不重复造一个搜索框。
  Widget _decideBar(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 2),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 46,
              child: AppFilledButton.icon(
                tonal: true,
                onPressed: _random,
                icon: const Icon(Icons.casino_outlined, size: 18),
                label: const Text('今天吃什么'),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 46,
            child: AppOutlinedButton.icon(
              onPressed: requestRecipeSearch,
              icon: const Icon(Icons.search, size: 18),
              label: const Text('搜菜谱'),
            ),
          ),
        ],
      ),
    );
  }

  /// 点选新菜按几人份。点已选中的那个就是取消，回到「按菜谱原份量」。
  /// 只影响手动点选；「今天吃什么」的结果按每道菜自己的份量。
  ///
  /// 1.9.51：原来这一块是「一行说明 + 一行胶囊」两层，说明那句
  /// 「点选的菜按原份量 / 按 4 人份」其实是在复述胶囊的选中状态，
  /// 却占掉整整一层高度，顶部就堆成三层（清单条 / 说明 / 胶囊）。
  /// 现在把说明压成这一排的**行首标签**，把「原份量」也做成一个能点的胶囊：
  /// 当前是什么状态看得见，想回到原份量也不用先点掉再猜。
  ///
  /// 行首标签整个去掉（1.9.114）。1.9.51 留了一个「按」字给四枚胶囊省宽度，
  /// 实机上孤零零挂在最左，每轮看界面都要重新确认一次"这不是被截断"；
  /// 补成「份量」两个字，实测在 392dp 上把「6 人份」顶出屏外（右缘被裁）。
  ///
  /// 这一排不需要标签：四枚胶囊里的「原份量 / 2 人份 / 4 人份 / 6 人份」
  /// 自带单位，本来就是一句话；下面「排序」那排则留着标签——「最近 / 常做 /
  /// 高分」离开「排序」两个字就看不出是一组什么。省下的宽度正好让
  /// 四枚胶囊整整齐齐留在首屏。
  ///
  /// 早先全塞在一个 Wrap 里：135% 字号下「6 人份」会被挤到第二行、
  /// 孤零零挂在左边（1.7.44 实拍）；改成定宽 Row 又在 320dp 窄屏下溢出
  /// （有测试盯着），所以跟上面的排序条一样用横向列表，最窄也不破版。
  Widget _peopleBar(ColorScheme scheme) {
    const opts = [2, 4, 6];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 0),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AppChoiceChip(
              label: const Text('原份量'),
              selected: _people == null,
              onSelected: (_) => setState(() => _people = null),
            ),
          ),
          for (final n in opts)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: AppChoiceChip(
                label: Text(n.toString() + ' 人份'),
                selected: _people == n,
                onSelected: (v) => setState(() => _people = v ? n : null),
              ),
            ),
        ],
      ),
    );
  }

  /// 一排胶囊的行首标签：跟胶囊同一条基线，颜色压到 outline，
  /// 只当"这一排是什么"的注脚，不参与点选。
  Widget _barLabel(String text, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 9),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }

  Widget _sortBar(ColorScheme scheme) {
    const opts = [('recent', '最近'), ('cook', '常做'), ('rating', '高分')];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 0),
        children: [
          // 1.9.51：跟上面的份量条一样，左边先给一排的标签。
          // 两排胶囊挨着，靠"每排都有行首标签"分开，而不是靠灰字说明。
          _barLabel('排序', scheme),
          for (final e in opts) ...[
            AppFilterChip(
              label: Text(e.$2),
              selected: _sort == e.$1,
              onSelected: (_) => setState(() => _sort = e.$1),
            ),
            const SizedBox(width: AppSpace.pair),
          ],
        ],
      ),
    );
  }

  Widget _empty(ColorScheme scheme) {
    // 1.8.93：空页铺一层极淡的暖色底光，别让"什么都没有"变成一块死白。
    return EmptyGlow(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_outlined, size: 44, color: scheme.outline),
            const SizedBox(height: AppSpace.md),
            Text('还没有菜谱', style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: AppSpace.md),
            AppTextButton(
              onPressed: requestRecipeSearch,
              child: const Text('去记一道菜'),
            ),
          ],
        ),
      ),
    );
  }

  /// 已有清单时，一级页顶部一条入口：生成完不用自己找，一进来也能看见进度。
  Widget _shoppingBanner(ColorScheme scheme) {
    return StreamBuilder<List<ShoppingRow>>(
      stream: _shopBanner,
      builder: (context, snap) {
        final shop = snap.data ?? const <ShoppingRow>[];
        if (shop.isEmpty) return const SizedBox.shrink();
        final done = shop.where((s) => s.checked).length;
        return AppTappable(
          onTap: _openList,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              6,
              AppSpace.page,
              2,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 16,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpace.pair),
                Text(
                  // 1.9.82：进度一律写成「2/16」，不带空格——同一份数在
                  // 清单卡片、常驻底栏、这枚胶囊上都长同一个样子。
                  '清单 ' + done.toString() + '/' + shop.length.toString(),
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: scheme.primary),
                ),
                const Spacer(),
                Text(
                  '查看',
                  // 1.9.73：全 App 小字地板是 13（11.5 只留给标签级），
                  // 这里原来跟 bodySmall（12）走，比左边的「清单 2 / 16」小两档。
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: scheme.outline),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 已选的菜名条：菜名 + 份量 + ×，横着滑。
  Widget _selectedBar(ColorScheme scheme) {
    final entries = _servings.entries.toList();
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 0),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 4),
            child: Text(
              // 1.9.91：和底栏、清单页卡头同一个名字。原来这里写「已选」，
              // 底栏写「已选 N 道」，顶部胶囊写「清单 x/y」——同一批菜有三个
              // 叫法，读者得自己对。
              '本单',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: AppInputChip(
                label: Text(
                  (_names[e.key] ?? '菜谱') + ' · ' + e.value.toString() + ' 人份',
                ),
                onDeleted: () => setState(() {
                  _servings.remove(e.key);
                  _names.remove(e.key);
                }),
              ),
            ),
        ],
      ),
    );
  }
}

/// 一道菜的卡片：封面 + 名字 + 时长，选中后原地改份量。
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.recipe,
    required this.servings,
    required this.onTap,
    required this.onMinus,
    required this.onPlus,
  });

  final RecipeRow recipe;

  /// null 表示没选，非 null 是这次按几人份做。
  final int? servings;
  final VoidCallback onTap;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = servings != null;
    final hasImage = hasCoverImage(recipe.imagePath);
    return AppCard(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      // 1.9.127：原来写死 14，是 AppRadius 五档之外的第六个值。
      // 网格卡也是"卡片"，回到 [AppRadius.card]，与首页大卡同一档。
      borderRadius: AppRadius.card,
      border: BorderSide(
        color: selected ? scheme.primary : scheme.outlineVariant,
        width: selected ? 2 : 1,
      ),
      child: AppTappable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        // 1.9.114：原来传 `semanticLabel: recipe.name`，卡片里又有一遍菜名，
        // 读屏念「葱油拌面\n葱油拌面\n20 分钟 · 江浙\n2 人份」。
        // 不传 label，子节点会合成一句；份量行的两个加减按钮是独立节点，
        // 不传 label 也不影响它们各自可点。
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1.9.4：封面比例跟列表卡、今日卡统一到 kCoverAspect（16:9）。
            // 原来这里是 16:11，同一张照片在选菜网格里比在列表里高一截，
            // 而且 `docs/ui-framework.md` §5 只允许 16:9 和 1:1 两种。
            AspectRatio(
              aspectRatio: kCoverAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 1.9.126：判成"截图裁的"封面不铺图，改画菜系色 + 首字。
                  // 网格格子只有半屏宽，那条糊字缩进来几乎是噪点，色卡反而
                  // 一眼认得出是哪道菜（和首页、今日吃什么同一套色）。
                  if (hasImage && recipe.coverIsShot)
                    DishColorCover(name: recipe.name, cuisine: recipe.cuisine)
                  else if (hasImage)
                    Image.file(
                      imageFile(recipe.imagePath!),
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => _placeholder(scheme, recipe),
                    )
                  else
                    _placeholder(scheme, recipe),
                  if (selected)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check,
                          size: 14,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recipe.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: appTypeEmphasized(M3ETypeRole.titleSmall),
                        ),
                        const SizedBox(height: AppSpace.titleGap),
                        Text(
                          recipe.minutes.toString() + ' 分钟 · ' + recipe.cuisine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          // 1.9.73：卡片上这行"多久、什么菜系"是挑菜时要读的，
                          // 原来跟 bodySmall（12）走；这一页的小字现在统一 13。
                          style: TextStyle(
                            fontSize: AppType.caption,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    // 份量行不要写死 26：字号放大到 135% 时这一行文字比 26 高，
                    // 会被压扁/切成两行（1.7.42 实测）。给个最小高度让它自己长。
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 26),
                      child: selected
                          // 1.9.127 A3：原来 `spaceBetween` 三个都是定宽，格子一窄
                          // 就只能溢出（320 宽 / 135% 实测 5.2px）。现在中间那段
                          // 用 Expanded 吃掉剩下的宽度、内容按需缩放，两端按钮位置不变。
                          ? Row(
                              children: [
                                _StepBtn(
                                  icon: Icons.remove,
                                  tooltip: '少一人份',
                                  onPressed: servings! > kMinServings
                                      ? onMinus
                                      : null,
                                ),
                                Expanded(
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        servings.toString() + ' 人份',
                                        // 1.9.73：人份是这张卡上和菜名一起要看的数，
                                        // 原来 12（labelMedium），比旁边的时间小一档。
                                        style: TextStyle(
                                          fontSize: AppType.caption,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                _StepBtn(
                                  icon: Icons.add,
                                  tooltip: '多一人份',
                                  onPressed: servings! < kMaxServings
                                      ? onPlus
                                      : null,
                                ),
                              ],
                            )
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                recipe.servings.toString() + ' 人份',
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 1.9.126：无图格从「白底虚线框 + 相机 + 还没拍照片」换成首页那套首字色卡。
  //
  // 为什么要换：一屏四格里三格长得一模一样（1.9.125 实拍），扫过去分不出是哪
  // 道菜，空位又比内容更响。色卡按菜系取色、按菜名取首字，用的是首页
  // `DishPlaceholderCard` 同一个 `DishGlyph.fillOf`——同一道菜在首页和选菜页
  // 是同一个颜色、同一个字。
  //
  // 为什么不写「还没拍照片」：这一格点下去是**选中这道菜**，不是拍照。写成
  // 祈使或陈述句都会让人以为这儿能补图（1.9.45 已经踩过一次"点下去变成选中"）。
  // 缺图只留一枚极淡的相机角标：是个记号，不是按钮。
  Widget _placeholder(ColorScheme scheme, RecipeRow recipe) => Stack(
    fit: StackFit.expand,
    children: [
      // 1.9.126：和无图大卡、截图色卡共用同一个组件，首字按格子高度反算
      // （101 高的格子 → 42 号）。原来这里写死 64，同一个首字在首页是 96、
      // 在这里占掉六成格高，点进选菜页像换了一个字号。
      DishColorCover(name: recipe.name, cuisine: recipe.cuisine),
      Positioned(
        right: 8,
        bottom: 8,
        child: Icon(
          Icons.photo_camera_outlined,
          size: 15,
          color: scheme.onSurface.withValues(alpha: 0.30),
        ),
      ),
    ],
  );
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ETooltip(
      message: tooltip,
      child: AppTappable(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.small),
        semanticLabel: tooltip,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Icon(
            icon,
            size: 15,
            color: onPressed == null ? scheme.outlineVariant : scheme.primary,
          ),
        ),
      ),
    );
  }
}
