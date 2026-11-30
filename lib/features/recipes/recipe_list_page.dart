import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/nav_intents.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/recipe_card.dart';
import '../../widgets/today_card.dart';
import '../cook/cook_mode_page.dart';
import '../shopping/shopping_actions.dart';
import 'recipe_detail_page.dart';
import 'recipe_edit_page.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_selects.dart';
import '../../widgets/staggered_enter.dart';
import '../../widgets/empty_glow.dart';
import '../../widgets/swipe_actions.dart';
import '../../widgets/scroll_shade.dart';

class RecipeListPage extends StatefulWidget {
  const RecipeListPage({super.key});

  @override
  State<RecipeListPage> createState() => _RecipeListPageState();
}

class _RecipeListPageState extends State<RecipeListPage> {
  final _searchCtrl = TextEditingController();
  String _q = '';
  String? _cuisine;
  int? _maxMinutes;
  String? _tag;
  String _sort = appSettings.value.defaultSort;

  /// 首屏进场动画的闸门。
  ///
  /// 只让"第一次真的拿到数据的那一帧"播一次，然后永久关掉——搜索、切筛选、
  /// 从编辑页回来都会重建列表，谁也不想每敲一个字整屏再动一遍。
  /// 不用 setState 翻这个值：它只影响下一次构建的入参，不需要自己触发重画。
  bool _introDone = false;
  bool _introScheduled = false;

  /// 搜「生抽」要能找出用到生抽的菜，所以除了菜名还要比用料。
  /// 这个索引跟着菜谱流一起刷新（保存菜谱会 ping，流会重发），
  /// 不在每次输入时查库。
  Map<int, String> _ingredientIndex = const {};
  List<RecipeRow>? _indexedFor;
  List<String> _allTags = const [];

  void _refreshIndexIfStale(List<RecipeRow> rows) {
    if (identical(rows, _indexedFor)) return;
    _indexedFor = rows;
    try {
      _ingredientIndex = appDb.ingredientSearchIndex();
      _allTags = appDb.allTags();
    } catch (_) {
      // 库正在关闭重开（导入备份的空窗）：这轮先按没有索引处理
      _ingredientIndex = const {};
      _allTags = const [];
    }
  }

  /// 上一次看到的「默认排序」。用户改了设置里的默认排序时，本页要跟着换——
  /// 本页常驻在 IndexedStack 里不会重建，只在 initState 读一次会一直用旧值。
  /// 注意别写成 late：late 是惰性求值，第一次读它发生在回调里，那时设置已经
  /// 是新值了，比较永远相等，监听就白加了。
  String _lastDefaultSort = appSettings.value.defaultSort;

  /// stream 存字段里，不要写在 build 里：写在 build 里每次输入一个字都会
  /// 新建一条流、重新订阅并重跑一次全表查询。
  late final Stream<List<RecipeRow>> _stream = appDb.watchRecipes();

  /// 选菜页的「搜菜谱」把焦点送到这里：本页是「我知道要哪道菜」的检索页。
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    appSettings.addListener(_onSettingsChanged);
    recipeSearchRequests.addListener(_onSearchRequested);
  }

  @override
  void dispose() {
    appSettings.removeListener(_onSettingsChanged);
    recipeSearchRequests.removeListener(_onSearchRequested);
    _searchFocus.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 切 tab 和聚焦在同一帧做，键盘会因为页面还没显示出来而抢不到焦点，
  /// 所以等这一帧画完再请求焦点。
  ///
  /// 跳过来之前先把搜索词和筛选清掉：本页常驻在 IndexedStack 里，上次搜的
  /// 「kele」、上次选的「川菜」都还留着，不清的话跳过来看到的是空列表，
  /// 很像「菜没了」。
  void _onSearchRequested() {
    _searchCtrl.clear();
    setState(() {
      _q = '';
      _cuisine = null;
      _maxMinutes = null;
      _tag = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchFocus.requestFocus();
    });
  }

  /// 只有「默认排序」真的变了才覆盖当前排序，免得用户手动选过的排序
  /// 因为改了个字号就被重置。
  void _onSettingsChanged() {
    final next = appSettings.value.defaultSort;
    if (next == _lastDefaultSort) return;
    _lastDefaultSort = next;
    if (!mounted) return;
    setState(() => _sort = next);
  }

  List<RecipeRow> _filter(List<RecipeRow> rows) {
    final q = _q.trim().toLowerCase();
    final out = rows.where((r) {
      if (q.isNotEmpty) {
        final hit =
            r.name.toLowerCase().contains(q) ||
            r.searchKey.contains(q) ||
            r.tagsText.toLowerCase().contains(q) ||
            (_ingredientIndex[r.id] ?? '').contains(q);
        if (!hit) return false;
      }
      if (_cuisine != null && r.cuisine != _cuisine) return false;
      if (_maxMinutes != null && r.minutes > _maxMinutes!) return false;
      if (_tag != null && !r.tags.contains(_tag)) return false;
      return true;
    }).toList();
    if (_sort == 'cook') {
      out.sort((a, b) => b.cookCount.compareTo(a.cookCount));
    } else if (_sort == 'fast') {
      out.sort((a, b) => a.minutes.compareTo(b.minutes));
    } else if (_sort == 'rating') {
      out.sort((a, b) => (b.lastRating ?? 0).compareTo(a.lastRating ?? 0));
    } else if (_sort == 'name') {
      out.sort((a, b) => a.name.compareTo(b.name));
    } else {
      out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return out;
  }

  Future<void> _openEditor({RecipeRow? existing}) async {
    final savedId = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => RecipeEditPage(recipeId: existing?.id)),
    );
    if (!mounted) return;
    setState(() {});
    // 存完直接看成品，不用再点一次。
    if (savedId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeDetailPage(recipeId: savedId)),
    );
    if (mounted) setState(() {});
  }

  /// 大标题下面那行小字：一句话说清"这本菜谱现在是什么状态"。
  ///
  /// 数字本身就是内容——「9 道菜 · 上次做 葱油拌面」比一句空泛的欢迎语有用，
  /// 也给这一屏添了点"人味"（调研里中文 App 的共同点）。
  String _subtitle(List<RecipeRow> all) {
    if (all.isEmpty) return '离线菜谱本 · 数据只在这台设备';
    final cooked = all.where((r) => r.lastCookedAt != null).toList()
      ..sort((a, b) => b.lastCookedAt!.compareTo(a.lastCookedAt!));
    final base = all.length.toString() + ' 道菜';
    if (cooked.isEmpty) return base + ' · 都还没做过';
    return base + ' · 上次做 ' + cooked.first.name;
  }

  /// 今天推哪道。
  ///
  /// 顺序：今天做过的 → 最久没做过的（这本菜谱最容易"存了就忘"，把快被忘掉
  /// 的那道翻出来最有用）→ 评分最高的 → 最新的。
  ({RecipeRow recipe, String reason})? _pickToday(List<RecipeRow> all) {
    if (all.isEmpty) return null;
    final now = DateTime.now();
    for (final r in all) {
      final d = r.lastCookedAt;
      if (d == null) continue;
      if (d.year == now.year && d.month == now.month && d.day == now.day) {
        return (recipe: r, reason: '今天做过 · 用了 ' + r.minutes.toString() + ' 分钟');
      }
    }
    final cooked = all.where((r) => r.lastCookedAt != null).toList()
      ..sort((a, b) => a.lastCookedAt!.compareTo(b.lastCookedAt!));
    if (cooked.isNotEmpty) {
      final r = cooked.first;
      final days = now.difference(r.lastCookedAt!).inDays;
      // 0 天不能写「0 天没做了」——那是句病句。刚做过就说"最近"。
      final when = days <= 0
          ? '最近做过'
          : (days == 1 ? '昨天做过' : days.toString() + ' 天没做了');
      return (recipe: r, reason: when + ' · ' + r.minutes.toString() + ' 分钟');
    }
    final rest = [...all]
      ..sort((a, b) => (b.lastRating ?? 0).compareTo(a.lastRating ?? 0));
    final r = rest.first;
    return (recipe: r, reason: '还没做过 · ' + r.minutes.toString() + ' 分钟');
  }

  /// 进详情页。
  void _openDetail(RecipeRow r) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => RecipeDetailPage(recipeId: r.id)));
  }

  /// 直接从「今天」卡进烹饪模式，不用先进详情再点一次。
  void _openCook(RecipeRow r) {
    final d = appDb.detail(r.id);
    if (d == null) {
      // 读不出来（刚删、库正在重开）就退回详情页，别把用户卡在原地
      _openDetail(r);
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => CookModePage(detail: d)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(
        context,
        title: '我的食谱',
        // 1.8.7：首页标题从 22 提到 30、字距收到 -0.8。这一屏的"大标题"是
        // 整页唯一的视觉落点，之前它和卡片标题只差 5 号，整页平得像表格。
        titleStyle: TextStyle(
          fontSize: 30,
          height: 1.1,
          // 1.8.92：全站唯一一处宋体，只给这个应用名。中文黑体的大标题再粗
          // 也像系统默认，把这一行换成宋体之后，开局第一眼才有"纸上的书名"。
          // 'serif' 走系统字体族，Android 上落到 Noto Serif CJK，不额外打包字库。
          fontFamily: 'serif',
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
          color: scheme.onSurface,
        ),
        // 30 号字塞进 64 的单行栏会顶到状态栏，直接换成 M3E 的双行大标题栏
        // （112dp，滚动时自己收回单行），大标题有它该占的高度。
        large: true,
        // 整页滚动（标题、搜索、筛选一起滚），顶栏必须是实色，否则卡片会
        // 从「我的食谱」四个字底下穿过去。
        backgroundColor: scheme.surface,
        // tab 根页永远没有上一层可退，别按 canPop 判断（1.7.42 实测出现过
        // 首页顶栏冒出返回键、点了没反应）。
        back: false,
        actions: [
          AppMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: '排序',
            selectedValue: _sort,
            items: const [
              ('recent', '最近更新'),
              ('cook', '做得多'),
              ('fast', '用时短'),
              ('rating', '评分高'),
              ('name', '按名称'),
            ],
            onSelected: (v) => setState(() => _sort = v),
          ),
        ],
      ),
      floatingActionButton: AppExtendedFab(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: '记一道菜',
      ),
      body: ScrollShade(
        child: StreamBuilder<List<RecipeRow>>(
          stream: _stream,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: AppProgress.circular());
            }
            final all = snap.data!;
            // 用料索引和标签列表跟着这一批菜谱刷新一次，供下面的搜索/筛选用
            _refreshIndexIfStale(all);
            final rows = _filter(all);
            // 闸门在"第一次拿到数据"这一帧之后合上（流是异步的，不能放在
            // initState 里等——那时列表还没建，动画会一次都不播）。
            if (!_introScheduled && rows.isNotEmpty) {
              _introScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _introDone = true;
              });
            }
            // 搜索态是"找已知的那道菜"：列表换成紧凑行，一屏多看几条，扫字比扫图快。
            final searching = _q.trim().isNotEmpty;
            // 「今天」卡只在这本菜谱"什么都没筛"的时候出现：一旦设了筛选条件，
            // 卡片里推的菜可能根本不在结果里，就成了干扰。
            final filtering =
                _cuisine != null || _maxMinutes != null || _tag != null;
            var today = (searching || filtering) ? null : _pickToday(all);
            // 同一道菜不能在一屏出现两次（上面一张大卡、下面又一张一样的卡，
            // 看着像重复渲染的 bug）。今日卡把那道菜从列表里拿走；库里只有
            // 这一道菜的时候干脆不出今日卡，直接当普通列表项。
            var listRows = rows;
            if (today != null) {
              final others = rows
                  .where((r) => r.id != today!.recipe.id)
                  .toList();
              if (others.isEmpty) {
                today = null;
              } else {
                listRows = others;
              }
            }
            final pick = today;
            // 整页放在一条滚动视图里：1.8.7 的时候搜索栏和两行胶囊是钉住的，
            // 往下滚卡片会直接从胶囊底下被切掉，切口的边缘很脏。现在标题、搜索、
            // 筛选一起滚走，最后只剩大标题栏收成单行——视野干净，也更省地方。
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      // 副标题：这本菜谱现在有多少道、上次做的是哪道。
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _subtitle(all),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        // 1.8.7：屏边距 12 → 20，和列表左右边界对齐，整页一条竖线。
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: AppTextField(
                          controller: _searchCtrl,
                          focusNode: _searchFocus,
                          onChanged: (v) => setState(() => _q = v),
                          hint: '搜菜名、拼音、标签、用料',
                          leading: const Icon(Icons.search),
                          trailing: _q.isEmpty
                              ? null
                              : AppIconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _q = '');
                                  },
                                ),
                        ),
                      ),
                      // 1.9：筛选从 M3E chip 换成「实底选中 / 纯文字未选中」的胶囊。
                      // 一排十个带底胶囊看起来像十个按钮，换掉之后一行只留一个焦点。
                      SizedBox(
                        height: 46,
                        child: AppEdgeFade(
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                            children: [
                              AppPill(
                                label: '全部',
                                selected:
                                    _cuisine == null &&
                                    _maxMinutes == null &&
                                    _tag == null,
                                onTap: () => setState(() {
                                  _cuisine = null;
                                  _maxMinutes = null;
                                  _tag = null;
                                }),
                              ),
                              const SizedBox(width: 4),
                              for (final c in kCuisines) ...[
                                AppPill(
                                  label: c,
                                  selected: _cuisine == c,
                                  onTap: () => setState(
                                    () => _cuisine = _cuisine == c ? null : c,
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              for (final m in kDurations) ...[
                                AppPill(
                                  label: '≤' + m.toString() + '分',
                                  selected: _maxMinutes == m,
                                  onTap: () => setState(
                                    () => _maxMinutes = _maxMinutes == m
                                        ? null
                                        : m,
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (_allTags.isNotEmpty)
                        SizedBox(
                          height: 42,
                          child: AppEdgeFade(
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                              children: [
                                for (final t in _allTags) ...[
                                  AppPill(
                                    label: '#' + t,
                                    selected: _tag == t,
                                    onTap: () => setState(
                                      () => _tag = _tag == t ? null : t,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (pick != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      // 今日卡和下面的列表之间是"模块间距 32"，也就是卡片间距的
                      // 2 倍——这一条是整页呼吸感的来源。
                      padding: const EdgeInsets.fromLTRB(
                        20,
                        8,
                        20,
                        AppSpace.section,
                      ),
                      child: TodayCard(
                        recipe: pick.recipe,
                        reason: pick.reason,
                        onOpen: () => _openDetail(pick.recipe),
                        onCook: () => _openCook(pick.recipe),
                      ),
                    ),
                  ),
                if (rows.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 64),
                      // 1.8.93：空页一层极淡暖色底光，卡片没铺满时也不至于死白。
                      child: EmptyGlow(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                size: 48,
                                color: scheme.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(all.isEmpty ? '还没有菜谱' : '没有匹配的菜'),
                              const SizedBox(height: 12),
                              if (all.isEmpty)
                                AppFilledButton.icon(
                                  onPressed: () => _openEditor(),
                                  icon: const Icon(Icons.add),
                                  label: const Text('记第一道菜'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    // 卡片间距 12；底部留 96 给 FAB 让位。
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      0,
                      20,
                      AppSpace.listBottom,
                    ),
                    sliver: SliverList.builder(
                      itemCount: listRows.length,
                      itemBuilder: (context, idx) {
                        final r = listRows[idx];
                        final hasImage =
                            r.imagePath != null && r.imagePath!.isNotEmpty;
                        void onTap() => _openDetail(r);
                        void onLong() => addRecipeToShopping(context, r);
                        // 没拍过照的菜不硬撑一张 4:3 大图：那种"空图 + 中间一个
                        // 小图标"的卡最像半成品。有图才给大图卡，没图用紧凑行
                        // ——顺便也提醒"这道菜还差一张照片"。
                        final card = (!searching && hasImage)
                            ? RecipeCard(
                                recipe: r,
                                onTap: onTap,
                                onLongPress: onLong,
                              )
                            : RecipeCompactTile(
                                recipe: r,
                                onTap: onTap,
                                onLongPress: onLong,
                              );
                        // 只给首屏前四项错峰：再往下滚，列表项本来就一项一项
                        // 进视野，再叠动画只会显得"加载卡顿"。
                        return StaggeredEnter(
                          index: idx,
                          enabled: !_introDone && idx < 4,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpace.cardGap,
                            ),
                            // 1.8.94：左滑露出「开始做」，不用先进详情再点一次。
                            // 手势只在水平方向生效，竖直滚动仍归列表。
                            child: SwipeActions(
                              actionWidth: 96,
                              action: const SwipeActionButton(
                                icon: Icons.local_fire_department_outlined,
                                label: '开始做',
                              ),
                              semanticLabel: '开始做 ' + r.name,
                              onAction: () => _openCook(r),
                              child: card,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
