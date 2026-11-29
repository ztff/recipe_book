import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../core/paths.dart';
import '../../core/servings_scale.dart';
import '../../data/db.dart';
import '../../main.dart';
import 'random_pick_sheet.dart';
import 'shopping_flow.dart';
import 'shopping_page.dart';
import 'shopping_plan.dart';

/// 「选菜」一级页：搜索 + 筛选 + 带图卡片，选完直接生成清单。
///
/// 清单本身搬到二级页（[ShoppingPage]）——一级页只做一件事：挑菜，
/// 挑完的菜名在顶部一条 chip 里常驻，点 × 就能撤掉。
class PickTabPage extends StatefulWidget {
  const PickTabPage({super.key});

  @override
  State<PickTabPage> createState() => _PickTabPageState();
}

class _PickTabPageState extends State<PickTabPage> {
  final _searchCtrl = TextEditingController();
  String _q = '';
  String? _cuisine;
  int? _maxMinutes;
  String? _tag;

  /// 选中的菜 → 这次按几人份做。不改菜谱本身。
  final Map<int, int> _servings = {};

  /// 已选框里要显示菜名，存一份，省得每次 build 都查库。
  final Map<int, String> _names = {};

  /// 流只建一次：写在 build 里每敲一个字都会重订阅、重跑查询。
  late final Stream<List<RecipeRow>> _stream = appDb.watchRecipes();

  /// 顶部「清单 x / y · 查看」那一条。库里的 watch 流是单订阅的，
  /// 所以这条和 [ _stream ] 分开建。
  late final Stream<List<ShoppingRow>> _shopBanner = appDb.watchShopping();

  /// 搜「生抽」也要能找出用到生抽的菜，索引跟着菜谱流刷一次就够。
  Map<int, String> _ingredientIndex = const {};
  List<RecipeRow>? _indexedFor;
  List<String> _allTags = const [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _refreshIndexIfStale(List<RecipeRow> rows) {
    if (identical(rows, _indexedFor)) return;
    _indexedFor = rows;
    try {
      _ingredientIndex = appDb.ingredientSearchIndex();
      _allTags = appDb.allTags();
    } catch (_) {
      _ingredientIndex = const {};
      _allTags = const [];
    }
  }

  List<RecipeRow> _filter(List<RecipeRow> rows) {
    final q = _q.trim().toLowerCase();
    return rows.where((r) {
      if (q.isNotEmpty) {
        final hit = r.name.toLowerCase().contains(q) ||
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
  }

  int _baseServings(RecipeRow r) => r.servings.clamp(kMinServings, kMaxServings);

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
        _servings[r.id] = _baseServings(r);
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
    // 生成完直接进清单页看一眼，顺手勾已买；追加就留在选菜页继续挑。
    if (!append) await _openList();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('选菜'),
        actions: [
          IconButton(
            tooltip: '今天吃什么',
            onPressed: _random,
            icon: const Icon(Icons.casino_outlined),
          ),
          if (_servings.isNotEmpty)
            TextButton(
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
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!;
          _refreshIndexIfStale(all);
          final rows = _filter(all);
          return Column(
            children: [
              _shoppingBanner(scheme),
              if (_servings.isNotEmpty) _selectedBar(scheme),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                    hintText: '搜菜名、拼音、标签或用料',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _q.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _q = '');
                            },
                          ),
                  ),
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  children: [
                    FilterChip(
                      label: const Text('全部'),
                      selected:
                          _cuisine == null && _maxMinutes == null && _tag == null,
                      onSelected: (_) => setState(() {
                        _cuisine = null;
                        _maxMinutes = null;
                        _tag = null;
                      }),
                    ),
                    const SizedBox(width: 6),
                    for (final c in kCuisines) ...[
                      FilterChip(
                        label: Text(c),
                        selected: _cuisine == c,
                        onSelected: (v) => setState(() => _cuisine = v ? c : null),
                      ),
                      const SizedBox(width: 6),
                    ],
                    for (final m in kDurations) ...[
                      FilterChip(
                        label: Text('≤' + m.toString() + '分'),
                        selected: _maxMinutes == m,
                        onSelected: (v) => setState(() => _maxMinutes = v ? m : null),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              if (_allTags.isNotEmpty)
                SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    children: [
                      for (final t in _allTags) ...[
                        FilterChip(
                          label: Text('#' + t),
                          selected: _tag == t,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setState(() => _tag = v ? t : null),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: rows.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.menu_book_outlined,
                                size: 44, color: scheme.outline),
                            const SizedBox(height: 10),
                            Text(all.isEmpty ? '还没有菜谱' : '没有匹配的菜',
                                style: TextStyle(color: scheme.outline)),
                          ],
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, c) {
                          final cols = c.maxWidth >= 900
                              ? 5
                              : (c.maxWidth >= 600 ? 3 : 2);
                          return GridView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 2, 12, 20),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 0.86,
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
      bottomNavigationBar: Material(
        color: scheme.surfaceContainerLow,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _servings.isEmpty
                        ? '还没选菜'
                        : '已选 ' +
                            _servings.length.toString() +
                            ' 道 · 共 ' +
                            _totalServings.toString() +
                            ' 人份',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: _servings.isEmpty ? null : () => _submit(append: true),
                  child: const Text('追加'),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: _servings.isEmpty ? null : () => _submit(append: false),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('生成清单'),
                ),
              ],
            ),
          ),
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
        return InkWell(
          onTap: _openList,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 12, 2),
            child: Row(
              children: [
                Icon(Icons.receipt_long_outlined, size: 16, color: scheme.primary),
                const SizedBox(width: 6),
                Text(
                  '清单 ' + done.toString() + ' / ' + shop.length.toString(),
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: scheme.primary),
                ),
                const Spacer(),
                Text('查看',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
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
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 4),
            child: Text(
              '已选',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: scheme.outline),
            ),
          ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text(
                  (_names[e.key] ?? '菜谱') + ' · ' + e.value.toString() + ' 人份',
                  style: const TextStyle(fontSize: 12),
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                deleteIcon: const Icon(Icons.close, size: 14),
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
    final hasImage = recipe.imagePath != null && recipe.imagePath!.isNotEmpty;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 11,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasImage)
                    Image.file(
                      File(imageFullPath(recipe.imagePath!)),
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => _placeholder(scheme),
                    )
                  else
                    _placeholder(scheme),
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
                        child: Icon(Icons.check, size: 14, color: scheme.onPrimary),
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
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          recipe.minutes.toString() +
                              ' 分钟 · ' +
                              recipe.cuisine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: 26,
                      child: selected
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _StepBtn(
                                  icon: Icons.remove,
                                  tooltip: '少一人份',
                                  onPressed: servings! > kMinServings ? onMinus : null,
                                ),
                                Text(
                                  servings.toString() + ' 人份',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                _StepBtn(
                                  icon: Icons.add,
                                  tooltip: '多一人份',
                                  onPressed: servings! < kMaxServings ? onPlus : null,
                                ),
                              ],
                            )
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                recipe.servings.toString() + ' 人份',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: scheme.outline),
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

  Widget _placeholder(ColorScheme scheme) => Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(Icons.ramen_dining_outlined,
            size: 26, color: scheme.onSurfaceVariant),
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
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onPressed,
        radius: 16,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(7),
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
