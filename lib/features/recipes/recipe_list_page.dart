import '../../platform/material_bridge.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/bottom_bar_extent.dart';
import '../../core/nav_intents.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../core/pick_image.dart';
import '../../widgets/recipe_card.dart';
import '../../widgets/today_card.dart';
import '../cook/cook_mode_page.dart';
import '../shopping/shopping_actions.dart';
import 'card_actions.dart';
import 'cover_pick.dart';
import 'recipe_detail_page.dart';
import 'recipe_edit_page.dart';
import 'today_pick.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_sticky_header.dart';
import '../../widgets/app_selects.dart';
import '../../widgets/staggered_enter.dart';
import '../../widgets/empty_glow.dart';
import '../../widgets/scroll_shade.dart';

/// 「一个月没做」筛选的阈值（自然日，和卡片上的相对日期口径一致）。
const int kStaleDays = 30;

/// 这道菜是否算「一个月没做」（1.9.151）。
///
/// 从没做过的也算：没下过锅的菜等得只会更久，不该被筛掉；
/// 有记录时按自然日满 30 天，不按 24 小时算——昨晚做的，今天卡片写「昨天」。
bool isRecipeStale(RecipeRow r, {DateTime? now}) {
  final last = r.lastCookedAt;
  if (last == null) return true;
  final at = now ?? DateTime.now();
  final today = DateTime(at.year, at.month, at.day);
  final that = DateTime(last.year, last.month, last.day);
  return today.difference(that).inDays >= kStaleDays;
}

/// 「最久没做」排序（1.9.151）：从没做过的排最前（等待最久），其余按上次
/// 做的时间从旧到新；并列按 id 兜底，和列表其他排序一样不抖。
int compareOldestCooked(RecipeRow a, RecipeRow b) {
  final la = a.lastCookedAt;
  final lb = b.lastCookedAt;
  if (la == null && lb == null) return a.id.compareTo(b.id);
  if (la == null) return -1;
  if (lb == null) return 1;
  final byTime = la.compareTo(lb);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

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

  /// 收藏 / 想做筛选（1.9.151）：'fav' = 只看收藏，'want' = 只看想做，null = 不限。
  /// 两个书架互斥，和菜系/用时/标签是「且」关系。
  String? _shelf;

  /// 「一个月没做」筛选（1.9.151）：从没做过的也算，和其余筛选是「且」关系。
  bool _stale = false;
  String _sort = appSettings.value.defaultSort;

  /// 「换一个」跳过的菜（1.9.55）。
  ///
  /// 只活在本页 State 里：不落库、不跨会话。用户刷到今天不想吃的，按一下
  /// 就往队列下面走一道；走到底了（全被跳过）就清空重来——这里没有"无解"
  /// 这种状态，一本菜谱总能再轮一遍。
  final Set<int> _skippedToday = <int>{};

  /// 首屏进场动画的闸门。  ///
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

  /// 标签筛选弹层（1.9.41）。
  ///
  /// 标签从「第二排胶囊」搬进来：一屏首屏本来就被两排胶囊吃掉 88dp，而
  /// 「家常」既是菜系又是标签，两排并排反而像两组不同的条件。
  ///
  /// 弹层里点一下就生效、不关闭：标签是"多看一眼再决定"的条件，
  /// 每点一次都关掉会逼人反复打开。父级 setState 让下面列表立刻跟着变，
  /// 弹层自己的选中态由 StatefulBuilder 重画。
  Future<void> _openTagSheet() async {
    final tags = _allTags;
    if (tags.isEmpty) return;
    await M3EBottomSheet.show<void>(
      context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          final scheme = Theme.of(sheetCtx).colorScheme;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '按标签筛选',
                        style: TextStyle(
                          fontSize: AppType.title,
                          height: 1.2,
                          fontWeight: AppType.titleWeight,
                          color: scheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      if (_tag != null)
                        AppTextButton(
                          onPressed: () {
                            setState(() => _tag = null);
                            setSheet(() {});
                          },
                          child: const Text('清除'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  // AppPill 内部是带 alignment 的 Container：在横向 ListView 里
                  // 宽度无界所以按内容收缩，放进 Wrap（宽度有界）就会撑满整行。
                  // 外面套 IntrinsicWidth 把它拉回"按文字收"，标签才排得成一团。
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.45,
                    ),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in tags)
                            IntrinsicWidth(
                              child: AppPill(
                                label: '#' + t,
                                selected: _tag == t,
                                onTap: () {
                                  setState(() => _tag = _tag == t ? null : t);
                                  setSheet(() {});
                                },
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
        },
      ),
    );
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
      _shelf = null;
      _stale = false;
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

  /// 在列表页手选排序（1.9.115）。
  ///
  /// 以前只 `setState`，于是选完「按名称」只是这一次生效：重启回到「最近更新」，
  /// 设置页里那行也永远写「默认排序 最近更新」——用户看到的是"我明明改过"。
  /// 现在写回默认排序，两处一致，下次打开还是这个顺序。
  void _pickSort(String v) {
    setState(() => _sort = v);
    if (appSettings.value.defaultSort == v) return;
    // 先记成"已知的默认值"，否则上面的监听会把它当成设置页改的默认排序，
    // 再 setState 一遍。
    _lastDefaultSort = v;
    updateSettings(appSettings.value.copyWith(defaultSort: v));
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
      if (_shelf == 'fav' && !r.isFavorite) return false;
      if (_shelf == 'want' && !r.wantToCook) return false;
      if (_stale && !isRecipeStale(r)) return false;
      return true;
    }).toList();
    // 1.9.99：每个比较器末尾都补 id 兜底。`List.sort` 不保证稳定，并列时
    // （多道菜都是 30 分钟、都是 4 分、批量导入的 updatedAt 相同）每次刷新
    // 次序都可能变，用户看到的是列表自己在那儿抖。
    int byId(RecipeRow a, RecipeRow b) => a.id.compareTo(b.id);
    int tie(int c, RecipeRow a, RecipeRow b) => c != 0 ? c : byId(a, b);
    if (_sort == 'cook') {
      out.sort((a, b) => tie(b.cookCount.compareTo(a.cookCount), a, b));
    } else if (_sort == 'fast') {
      out.sort((a, b) => tie(a.minutes.compareTo(b.minutes), a, b));
    } else if (_sort == 'rating') {
      out.sort(
        (a, b) => tie((b.lastRating ?? 0).compareTo(a.lastRating ?? 0), a, b),
      );
    } else if (_sort == 'name') {
      out.sort((a, b) => tie(a.name.compareTo(b.name), a, b));
    } else if (_sort == 'stale') {
      out.sort(compareOldestCooked);
    } else {
      out.sort((a, b) => tie(b.updatedAt.compareTo(a.updatedAt), a, b));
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
  /// 1.9.55 起不再是"一道菜"，而是队列的队首：排序规则原样搬进
  /// `todayQueue()`（今天做过的 → 最久没做过的 → 评分最高的），这里只负责
  /// 取第一道**没被「换一个」跳过**的。规则没变，所以老用户的预期不会被打破。
  ({RecipeRow recipe, String reason})? _pickToday(List<RecipeRow> all) {
    if (all.isEmpty) return null;
    final queue = todayQueue(all);
    final r = nextInQueue(queue, _skippedToday) ?? queue.first;
    return (recipe: r, reason: todayReason(r));
  }

  /// 换一个：把当前这道记进跳过表，下次构建就会推队里的下一道。
  ///
  /// 全跳过一遍之后清空跳过表——与其说"没有别的了"，不如让它从头再转一圈；
  /// 只有一道菜时卡片上根本不给这枚按钮。
  void _shuffleToday(List<RecipeRow> all) {
    final current = _pickToday(all);
    if (current == null) return;
    setState(() {
      _skippedToday.add(current.recipe.id);
      if (_skippedToday.length >= all.length) _skippedToday.clear();
    });
  }

  /// 进详情页。
  void _openDetail(RecipeRow r) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => RecipeDetailPage(recipeId: r.id)));
  }

  /// 直接从卡片进烹饪模式（长按菜单里的「开始做」）。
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

  /// 长按卡片：选「开始做 / 加到采购清单 / 删除这道菜」，再各自往下走。
  Future<void> _openCardActions(RecipeRow r) async {
    final action = await showCardActions(context, recipe: r);
    if (!mounted || action == null) return;
    switch (action) {
      case CardAction.cook:
        _openCook(r);
      case CardAction.shopping:
        await addRecipeToShopping(context, r);
      case CardAction.delete:
        await _deleteFromMenu(r);
    }
  }

  /// 1.9.132：长按菜单里的「删除这道菜」。确认框和详情页那枚删除用同一句文案；
  /// 确认后删库、清掉它的图片文件（流式列表会自己刷新，不用手动 setState）。
  Future<void> _deleteFromMenu(RecipeRow r) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('删除这道菜？'),
        content: const Text('食材、步骤和做菜记录会一起删掉，不能恢复。'),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final imgs = appDb.deleteRecipe(r.id);
    for (final n in imgs) {
      await deleteImageQuietly(n);
    }
    if (!mounted) return;
    appSnack('已删除「' + r.name + '」', context: context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTabBar(
        context,
        title: '我的食谱',
        actions: [
          // 1.9.4：记一道菜从扩展 FAB 挪到顶栏。那颗 FAB 实测 396×147px，
          // 常驻右下角、压住最后一张卡的元信息（右半截读不到）；而扩展 FAB
          // 是最宽的形态，比圆形多挡一倍的字。列表是这本菜谱的主界面，
          // 让内容被永久遮一块是净亏——记菜本来就是低频动作，顶栏够用。
          AppIconButton(
            icon: const Icon(Icons.add),
            tooltip: '记一道菜',
            onPressed: () => _openEditor(),
          ),
          AppMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: '排序',
            selectedValue: _sort,
            items: const [
              ('recent', '最近更新'),
              ('stale', '最久没做'),
              ('cook', '做得多'),
              ('fast', '用时短'),
              ('rating', '评分高'),
              ('name', '按名称'),
            ],
            onSelected: (v) => _pickSort(v),
          ),
        ],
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
                _cuisine != null ||
                _maxMinutes != null ||
                _tag != null ||
                _shelf != null ||
                _stale;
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
            // 1.9.84：没有封面的菜里，只让**第一张**顶成 16:9 色卡，其余仍走
            // 紧凑行。搜索态不掺和——那一屏的任务是"快速找到并点开"。
            final phIdx = placeholderIndexFor(listRows, searching: searching);
            // 整页放在一条滚动视图里：1.8.7 的时候搜索栏和两行胶囊是钉住的，
            // 往下滚卡片会直接从胶囊底下被切掉，切口的边缘很脏。现在标题、搜索、
            // 筛选一起滚走，最后只剩大标题栏收成单行——视野干净，也更省地方。
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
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
                ),
                // 1.9.125：搜索 + 筛选默认钉在顶栏下面（`stickyHeaders`）。
                // 1.8.7 撤过一次，那时这一层没有底色，卡片从胶囊底下露半截、
                // 切口很脏。现在实底 + 底部 8dp 渐隐：滚过来的是被化开的，
                // 不是被切断的。关掉开关就退回 pinned:false，跟着一起滚走。
                SliverPersistentHeader(
                  pinned: appSettings.value.stickyHeaders,
                  delegate: AppStickyHeaderDelegate(
                    // 搜索块的总高 = 12 上白 + 输入框 + 46 胶囊行 + 20 渐隐。
                    //
                    // 输入框那一段不能只写 `appFieldHeight`：M3E 自己算的是
                    // `heightFor = containerHeight + densityOffset*2`，regular 档
                    // 还要再加 10。少这 10 就会在窄屏大字号下 bottom overflow
                    // 10px（压力测试当场抓到）。
                    //
                    // 渐隐给 20 不是 8：这一层下面压的是**带文字的紧凑行**，
                    // 8dp 时第一行标题像被刀切（实拍），20dp 才读成淡出。
                    // 末尾 +1 是发丝线自己占的那一行（1.9.126）：
                    // delegate 会从给定高度里扣掉 fade 和线，内容区才和
                    // 1.9.125 一样高；不补这 1 会在窄屏大字号下把搜索块
                    // 顶出 1px（`ui_stress_test` 当场抓到）。
                    minExtent: 12 + appFieldHeight(context) + 10 + 46 + 20 + 1,
                    maxExtent: 12 + appFieldHeight(context) + 10 + 46 + 20 + 1,
                    fadeHeight: 20,
                    // 1.9.126：内容不够长时滚到底，第一行仍卡在这层下面，
                    // 渐隐压不住（没有滚动量），补一条发丝线把"切字"读成"边界"。
                    hairline: true,
                    hairlineColor: scheme.outlineVariant.withValues(alpha: 0.4),
                    surface: scheme.surface,
                    child: _searchBlock(context),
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
                        onLongPress: () => _openCardActions(pick.recipe),
                        // 只有一道菜时不给「换一个」：点了还是它，等于骗人。
                        onShuffle: all.length > 1
                            ? () => _shuffleToday(all)
                            : null,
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
                              Text(
                                all.isEmpty
                                    ? '还没有菜谱'
                                    : _shelf == 'fav'
                                    ? '还没有收藏的菜'
                                    : _shelf == 'want'
                                    ? '还没有想做的菜'
                                    : '没有匹配的菜',
                              ),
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
                    // 卡片间距 12；底部留 [AppSpace.listBottomFor] 给浮起的胶囊让位。
                    // 1.9.121：主壳开了 extendBody，内容会真的滑到胶囊底下，
                    // 这档必须把手势条也含进去（用手势导航的机器上会短一截）。
                    padding: EdgeInsets.fromLTRB(
                      20,
                      // 1.9.126：没有今日卡时列表直接顶在搜索条下沿，135% 字号下
                      // 第一行标题贴着渐隐的尾巴，缺一口气。补 8dp；有今日卡时
                      // 卡片自带 8 + 32，不用再叠。
                      pick == null ? AppSpace.sm : 0,
                      20,
                      listBottomClearanceOf(context),
                    ),
                    sliver: SliverList.builder(
                      itemCount: listRows.length,
                      itemBuilder: (context, idx) {
                        final r = listRows[idx];
                        void onTap() => _openDetail(r);
                        // 1.9.3：长按不再是"直接加清单"，而是先弹一个小菜单
                        // （开始做 / 加到采购清单）——首页撤掉按钮之后，
                        // 这里是唯一不用进详情就能开火的路。
                        void onLong() => _openCardActions(r);
                        // 1.9.46：分流判的是「有没有一张读得出来的封面」，不是
                        // 「imagePath 这个字符串空不空」。文件丢了的菜如果还按
                        // 大图卡画，图区就是一块灰底 + 碗——那正是最难看的形态。
                        //
                        // 1.9.99：改问 `RecipeRow.hasCover`（按实例缓存），不再每帧
                        // 每次 build 都对同一个文件跑 existsSync。
                        bool usesRow(int i) {
                          if (i < 0 || i >= listRows.length) return false;
                          if (i == phIdx) return false;
                          if (searching) return true;
                          return !listRows[i].hasCover;
                        }

                        final isPlaceholder = idx == phIdx;
                        final isRow = usesRow(idx);
                        final card = isPlaceholder
                            ? DishPlaceholderCard(
                                recipe: r,
                                onTap: onTap,
                                onLongPress: onLong,
                                // 1.9.88：色卡上就地补图。补完 setState 一次，
                                // `placeholderIndexFor` 会把这屏的主角让给下一道
                                // 没图的菜，这张卡自己长成真封面（Hero 也会跟着换）。
                                onAddPhoto: () async {
                                  final ok = await addCoverInline(
                                    context,
                                    r.id,
                                  );
                                  if (ok && mounted) {
                                    // 1.9.99：这条路径不重查数据源，同一个
                                    // RecipeRow 实例还在，得把 hasCover 缓存清掉，
                                    // 否则色卡不会长成真封面。
                                    r.forgetCover();
                                    setState(() {});
                                  }
                                },
                              )
                            : isRow
                            ? RecipeListRow(
                                recipe: r,
                                onTap: onTap,
                                onLongPress: onLong,
                                // 组内最后一行不画发丝线
                                showDivider: usesRow(idx + 1),
                              )
                            : RecipeCard(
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
                            // 细行组内部不留空（靠发丝线分成"一组"），
                            // 组首/组尾照旧 12~16dp；大图卡之间仍是 12dp。
                            padding: EdgeInsets.only(
                              top: isRow && !usesRow(idx - 1) && idx > 0
                                  ? AppSpace.lg
                                  : 0,
                              bottom: isRow && usesRow(idx + 1)
                                  ? 0
                                  : AppSpace.cardGap,
                            ),
                            // 1.9.2：撤掉 1.8.94 加的「左滑开始做」。卡片上已经没有
                            // 任何值得藏进手势的动作——开始做挪回详情页，加购在长按，
                            // 删除必须走详情页那道确认（本地库没有云端副本，误删
                            // 只剩一条撤销提示条，手势太容易被滚动手势带出来）。
                            // 手势位空着比塞一个半重要的动作好：现在整块卡面就是
                            // 一个"点开"目标，命中区域也更大。
                            child: card,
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

  /// 搜索框 + 筛选胶囊。
  ///
  /// 1.9.125：这一块默认钉在顶栏下面（[stickyHeadersOf]），关掉就跟着
  /// 副标题一起滚走。内容一个字没改——只是从 Column 的第二个孩子
  /// 提升成了一整条 sliver，搜索框和胶囊之间的 12dp 也还在自己的 padding 里。
  Widget _searchBlock(BuildContext context) {
    return Column(
      children: [
        Padding(
          // 1.8.7：屏边距 12 → 20，和列表左右边界对齐，整页一条竖线。
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: AppTextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            onChanged: (v) => setState(() => _q = v),
            hint: '搜菜名、拼音、标签、用料',
            leading: const Icon(Icons.search),
            // 1.9.41：标签从第二排胶囊收进这个漏斗。
            // trailing 只有 48dp 一个槽位（实测放两个按钮会溢出 48px），
            // 所以和「清空」互斥：正在打字时给清空，没在打字时给漏斗。
            // 标签选中后会在下面那排补一颗胶囊，缩进漏斗里也看得到。
            trailing: _q.isNotEmpty
                ? AppIconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: '清空搜索',
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _q = '');
                    },
                  )
                : (_allTags.isEmpty
                      ? null
                      : AppIconButton(
                          icon: const Icon(Icons.filter_list),
                          tooltip: '按标签筛选',
                          variant: _tag == null
                              ? AppIconButtonVariant.standard
                              : AppIconButtonVariant.tonal,
                          onPressed: _openTagSheet,
                        )),
          ),
        ),
        // 1.9：筛选从 M3E chip 换成「实底选中 / 纯文字未选中」的胶囊。
        // 一排十个带底胶囊看起来像十个按钮，换掉之后一行只留一个焦点。
        //
        // 1.9.41：原来标签单独占第二排（高 42dp），一屏首屏就被
        // 两排胶囊吃掉 88dp，而且「家常」在菜系和标签里各出现一次，
        // 读起来像两个不同的东西。现在标签收进搜索框右侧的漏斗，
        // 这一排只留菜系 + 用时；标签被选中时补一颗胶囊在「全部」
        // 旁边，等于"当前条件"的回执，点一下就撤。
        SizedBox(
          height: 46,
          child: AppEdgeFade(
            child: ListView(
              scrollDirection: Axis.horizontal,
              // 1.9.127（B1）：右边 48 而不是 20。外层那条渐隐带宽 40，
              // 尾 padding 比它小的时候，滚到最右最后一项还有 20dp 泡在
              // 渐隐带里——135% 下「江浙」永远是半透明的半个字，
              // 看起来像被裁坏而不是"还能往右滑"。48 = 40 + 8 的呼吸。
              padding: EdgeInsets.fromLTRB(
                20,
                6,
                AppEdgeFade.defaultWidth + 8,
                6,
              ),
              children: [
                AppPill(
                  label: '全部',
                  selected:
                      _cuisine == null &&
                      _maxMinutes == null &&
                      _tag == null &&
                      _shelf == null &&
                      !_stale,
                  onTap: () => setState(() {
                    _cuisine = null;
                    _maxMinutes = null;
                    _tag = null;
                    _shelf = null;
                    _stale = false;
                  }),
                ),
                const SizedBox(width: 4),
                AppPill(
                  label: '收藏',
                  selected: _shelf == 'fav',
                  onTap: () =>
                      setState(() => _shelf = _shelf == 'fav' ? null : 'fav'),
                ),
                const SizedBox(width: 4),
                AppPill(
                  label: '想做',
                  selected: _shelf == 'want',
                  onTap: () =>
                      setState(() => _shelf = _shelf == 'want' ? null : 'want'),
                ),
                const SizedBox(width: 4),
                AppPill(
                  label: '一个月没做',
                  selected: _stale,
                  onTap: () => setState(() => _stale = !_stale),
                ),
                const SizedBox(width: 4),
                if (_tag != null) ...[
                  AppPill(
                    label: '#' + _tag!,
                    selected: true,
                    onTap: () => setState(() => _tag = null),
                  ),
                  const SizedBox(width: 4),
                ],
                for (final c in kCuisines) ...[
                  AppPill(
                    label: c,
                    selected: _cuisine == c,
                    onTap: () =>
                        setState(() => _cuisine = _cuisine == c ? null : c),
                  ),
                  const SizedBox(width: 4),
                ],
                for (final m in kDurations) ...[
                  AppPill(
                    label: '≤' + m.toString() + '分',
                    selected: _maxMinutes == m,
                    onTap: () => setState(
                      () => _maxMinutes = _maxMinutes == m ? null : m,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 首页那一张 16:9 色卡落给谁：列表里**第一个**没有可读封面的菜。
///
/// 返回 null = 这一屏不放色卡（每道菜都有图，或者正在搜索——搜索态的任务是
/// 快速找到并点开，不该被一整块色块顶开一屏）。
///
/// 规则单独摘出来是因为这是 1.9.84 的护栏，得能被测试直接钉住，不用起整页：
/// 一屏只许一张，多出来的没图菜继续走紧凑行。
int? placeholderIndexFor(List<RecipeRow> rows, {required bool searching}) {
  if (searching) return null;
  for (var i = 0; i < rows.length; i++) {
    // 1.9.99：走 RecipeRow.hasCover，按实例缓存（原来这里每次 build 都对
    // 前 n 道菜各 stat 一次文件）。
    if (!rows[i].hasCover) return i;
  }
  return null;
}
