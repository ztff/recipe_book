import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/paths.dart';
import '../../core/random_pick.dart';
import '../../data/db.dart';
import '../../main.dart';

/// 「今天吃什么」：按口味权重随机挑几道，挑完可以直接拿去生成清单。
///
/// 返回挑中的菜（点「就这些」），关掉则是 null。
Future<List<RecipeRow>?> showRandomPickSheet(BuildContext context) {
  return showModalBottomSheet<List<RecipeRow>>(
    context: context,
    isScrollControlled: true,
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
  List<RecipeRow> _result = const [];

  /// 上一批的结果，「换一批」时尽量避开。
  Set<int> _lastIds = const {};

  @override
  void initState() {
    super.initState();
    _roll();
  }

  void _roll({bool avoidLast = false}) {
    final pool = appDb
        .allRecipes()
        .where((r) => !_fastOnly || r.minutes <= 30)
        .toList();
    final picked = pickRandomDishes(
      pool,
      _count,
      exclude: avoidLast ? _lastIds : const {},
    );
    setState(() {
      _result = picked;
      _lastIds = picked.map((r) => r.id).toSet();
    });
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
                IconButton(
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
            // 用 Wrap 不用横滑列表：五个 chip 正好占两行，不会被右边切掉一个
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in const [2, 3, 4, 5])
                  FilterChip(
                    label: Text(n.toString() + ' 道'),
                    selected: _count == n,
                    onSelected: (_) {
                      _count = n;
                      _roll();
                    },
                  ),
                FilterChip(
                  label: const Text('只用 30 分钟内的'),
                  selected: _fastOnly,
                  onSelected: (v) {
                    _fastOnly = v;
                    _roll();
                  },
                ),
              ],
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
                TextButton.icon(
                  onPressed: empty ? null : () => _roll(avoidLast: true),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('换一批'),
                ),
                const Spacer(),
                FilledButton(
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
                Text(r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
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

  Widget _thumbPlaceholder(ColorScheme scheme) => Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(Icons.ramen_dining_outlined,
            size: 20, color: scheme.onSurfaceVariant),
      );
}
