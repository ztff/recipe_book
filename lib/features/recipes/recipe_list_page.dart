import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/nav_intents.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/recipe_card.dart';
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
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
          color: scheme.onSurface,
        ),
        // 30 号字塞进 64 的单行栏会顶到状态栏，直接换成 M3E 的双行大标题栏
        // （112dp，滚动时自己收回单行），大标题有它该占的高度。
        large: true,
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
      body: StreamBuilder<List<RecipeRow>>(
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
          return Column(
            children: [
              Padding(
                // 1.8.7：屏边距 12 → 20，和列表左右边界对齐，整页一条竖线。
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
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
              SizedBox(
                height: 48,
                child: AppEdgeFade(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    children: [
                      AppFilterChip(
                        label: const Text('全部'),
                        selected:
                            _cuisine == null &&
                            _maxMinutes == null &&
                            _tag == null,
                        onSelected: (_) => setState(() {
                          _cuisine = null;
                          _maxMinutes = null;
                          _tag = null;
                        }),
                      ),
                      const SizedBox(width: 6),
                      for (final c in kCuisines) ...[
                        AppFilterChip(
                          label: Text(c),
                          selected: _cuisine == c,
                          onSelected: (v) =>
                              setState(() => _cuisine = v ? c : null),
                        ),
                        const SizedBox(width: 6),
                      ],
                      for (final m in kDurations) ...[
                        AppFilterChip(
                          label: Text('≤' + m.toString() + '分'),
                          selected: _maxMinutes == m,
                          onSelected: (v) =>
                              setState(() => _maxMinutes = v ? m : null),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
              if (_allTags.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: AppEdgeFade(
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      children: [
                        for (final t in _allTags) ...[
                          AppFilterChip(
                            label: Text('#' + t),
                            selected: _tag == t,
                            onSelected: (v) =>
                                setState(() => _tag = v ? t : null),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: rows.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 48,
                              color: Theme.of(context).colorScheme.outline,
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
                      )
                    : ListView.separated(
                        // 卡片间距 8 → 12：拉开之后每张卡才独立成"一张纸"。
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 96),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final r = rows[i];
                          // 只给首屏前四项错峰：再往下滚，列表项本来就一项一项
                          // 进视野，再叠动画只会显得"加载卡顿"。
                          return StaggeredEnter(
                            index: i,
                            enabled: !_introDone && i < 4,
                            child: RecipeCard(
                              recipe: r,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      RecipeDetailPage(recipeId: r.id),
                                ),
                              ),
                              // 长按直接把这道菜的用料加进清单，不用先进详情页
                              onLongPress: () =>
                                  addRecipeToShopping(context, r),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
