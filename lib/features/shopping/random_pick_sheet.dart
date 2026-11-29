import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/dish_kind.dart';
import '../../core/paths.dart';
import '../../core/random_pick.dart';
import '../../data/db.dart';
import '../../main.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 「今天吃什么」：按口味权重随机挑几道，挑完可以直接拿去生成清单。
///
/// 返回挑中的菜（点「就这些」），关掉则是 null。
Future<List<RecipeRow>?> showRandomPickSheet(BuildContext context) {
  return M3EBottomSheet.show<List<RecipeRow>>(
    context,
    builder: (_) => const _RandomPickSheet(),
  );
}

class _RandomPickSheet extends StatefulWidget {
  const _RandomPickSheet();

  @override
  State<_RandomPickSheet> createState() => _RandomPickSheetState();
}

class _RandomPickSheetState extends State<_RandomPickSheet> {
  int _count = 3;
  bool _fastOnly = false;

  /// 荤素搭配：默认开。一桌菜至少一道肉、一道素，不然随机出来经常是三道肉。
  bool _balanced = true;
  List<RecipeRow> _result = const [];

  /// 荤素判定要读用料，判过的存着，别每次换一批都重新查库。
  final Map<int, DishKind> _kinds = {};

  /// 上一批的结果，「换一批」时尽量避开。
  Set<int> _lastIds = const {};

  @override
  void initState() {
    super.initState();
    _roll();
  }

  DishKind _kindOf(RecipeRow r) => _kinds.putIfAbsent(
        r.id,
        () => resolveDishKind(
          code: r.kind,
          name: r.name,
          ingredients: [for (final i in appDb.ingredientsOf(r.id)) i.name],
          tags: r.tags,
        ),
      );

  void _roll({bool avoidLast = false}) {
    final pool = appDb
        .allRecipes()
        .where((r) => !_fastOnly || r.minutes <= 30)
        .toList();
    final picked = pickRandomDishes(
      pool,
      _count,
      exclude: avoidLast ? _lastIds : const {},
      kindOf: _kindOf,
      balanced: _balanced,
    );
    setState(() {
      _result = picked;
      _lastIds = picked.map((r) => r.id).toSet();
    });
  }

  /// 池子里某类不够时说明一声，别让人以为「荤素搭配」失效了。
  String? _shortage() {
    if (!_balanced) return null;
    final slots = balancedSlots(_count);
    if (slots.isEmpty) return null;
    final needMeat = slots.where((s) => s == DishKind.meat).length;
    final needVeg = slots.where((s) => s == DishKind.veg).length;
    final pool = appDb
        .allRecipes()
        .where((r) => !_fastOnly || r.minutes <= 30)
        .toList();
    final meat = pool.where((r) => _kindOf(r) == DishKind.meat).length;
    final veg = pool.where((r) => _kindOf(r) == DishKind.veg).length;
    if (meat < needMeat) {
      return '荤菜只有 ' + meat.toString() + ' 道，凑不满 ' +
          needMeat.toString() + ' 道荤，先按现有的给。';
    }
    if (veg < needVeg) {
      return '素菜只有 ' + veg.toString() + ' 道，凑不满 ' +
          needVeg.toString() + ' 道素，先按现有的给。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = _result.isEmpty;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.casino_outlined, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Text('今天吃什么', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                AppIconButton(
                  tooltip: '关掉',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              '按你的口味随机挑，最近刚做过的不太会重复。',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            // 用 Wrap 不用横滑列表：几个 chip 正好占两行，不会被右边切掉一个
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in const [2, 3, 4, 5])
                  AppFilterChip(
                    label: Text(n.toString() + ' 道'),
                    selected: _count == n,
                    onSelected: (_) {
                      _count = n;
                      _roll();
                    },
                  ),
                AppFilterChip(
                  label: const Text('只用 30 分钟内的'),
                  selected: _fastOnly,
                  onSelected: (v) {
                    _fastOnly = v;
                    _roll();
                  },
                ),
                AppFilterChip(
                  label: const Text('荤素搭配'),
                  selected: _balanced,
                  onSelected: (v) {
                    _balanced = v;
                    _roll();
                  },
                ),
              ],
            ),
            if (_shortage() case final String note)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  note,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.tertiary),
                ),
              ),
            const SizedBox(height: 8),
            if (empty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    _fastOnly ? '没有 30 分钟内做完的菜' : '还没有菜谱，先去记一道',
                    style: TextStyle(color: scheme.outline),
                  ),
                ),
              )
            else
              for (final r in _result) _resultTile(context, r),
            const SizedBox(height: 10),
            Row(
              children: [
                AppTextButton.icon(
                  onPressed: empty ? null : () => _roll(avoidLast: true),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('换一批'),
                ),
                const Spacer(),
                AppFilledButton(
                  onPressed: empty ? null : () => Navigator.of(context).pop(_result),
                  child: const Text('就这些'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultTile(BuildContext context, RecipeRow r) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = r.imagePath != null && r.imagePath!.isNotEmpty;
    final done = r.cookCount > 0
        ? ' · 做过 ' + r.cookCount.toString() + ' 次'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 46,
              height: 46,
              child: hasImage
                  ? Image.file(
                      File(imageFullPath(r.imagePath!)),
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => _thumbPlaceholder(scheme),
                    )
                  : _thumbPlaceholder(scheme),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 6),
                    _kindTag(_kindOf(r), scheme),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  r.minutes.toString() +
                      ' 分钟 · ' +
                      r.servings.toString() +
                      ' 人份 · ' +
                      r.cuisine +
                      done,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 菜名后面挂个「荤 / 素 / 主食」，一眼看出这桌搭没搭对。
  Widget _kindTag(DishKind kind, ColorScheme scheme) {
    final (bg, fg) = switch (kind) {
      DishKind.meat => (scheme.primaryContainer, scheme.onPrimaryContainer),
      DishKind.veg => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      DishKind.staple => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
      DishKind.unknown => (scheme.surfaceContainerHighest, scheme.outline),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        dishKindLabel(kind),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }

  Widget _thumbPlaceholder(ColorScheme scheme) => Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(Icons.ramen_dining_outlined,
            size: 20, color: scheme.onSurfaceVariant),
      );
}
