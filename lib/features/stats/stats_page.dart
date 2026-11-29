import 'package:material_3_expressive/material_3_expressive.dart';
import '../../platform/material_bridge.dart';

import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/animated_number.dart';

/// 做菜统计：数量、次数、平均分、最常做的菜、最近记录。
///
/// 订阅 [AppDb.watchStats] 而不是在 build 里直接查库：本页常驻在首页的
/// IndexedStack 里，build 只会跑一次，直接查库会一直停在启动那天的数字。
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late final Stream<StatsSummary> _stream = appDb.watchStats();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appTopBar(context, title: '统计', back: false),
      body: StreamBuilder<StatsSummary>(
        stream: _stream,
        builder: (context, snap) {
          final s = snap.data;
          if (s == null) {
            return const Center(child: AppProgress.circular());
          }
          return _body(context, s);
        },
      ),
    );
  }

  Widget _body(BuildContext context, StatsSummary s) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cell(context, '菜谱', s.totalRecipes.toDouble()),
              _cell(context, '做过', s.totalCooks.toDouble(), suffix: ' 次'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cell(context, '平均分', s.averageRating, decimals: 1),
              _cell(
                context,
                '近 30 天',
                s.cookedLast30Days.toDouble(),
                suffix: ' 次',
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('最常做', style: Theme.of(context).textTheme.titleMedium),
        AppCard(
          color: scheme.surfaceContainerLow,
          child: s.topRecipes.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('还没有做过的菜'),
                )
              : Column(
                  children: [
                    for (final t in s.topRecipes)
                      AppListTile(
                        dense: true,
                        title: Text(t.name),
                        trailing: Text(t.count.toString() + ' 次'),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 20),
        Text('最近记录', style: Theme.of(context).textTheme.titleMedium),
        AppCard(
          color: scheme.surfaceContainerLow,
          child: s.recentCooks.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('还没有记录'),
                )
              : Column(
                  children: [
                    for (final c in s.recentCooks)
                      AppListTile(
                        dense: true,
                        title: Text(c.name),
                        subtitle: Text(
                          DateTime.fromMillisecondsSinceEpoch(c.at)
                              .toLocal()
                              .toString()
                              .substring(0, 16),
                        ),
                        trailing: (c.rating ?? 0) > 0
                            ? Text('★' * c.rating!)
                            : null,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    String label,
    double? value, {
    int decimals = 0,
    String suffix = '',
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: AppCard(
        color: scheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              AnimatedNumber(
                value: value,
                decimals: decimals,
                suffix: suffix,
                style: appTypeEmphasized(
                  M3ETypeRole.headlineSmall,
                ).copyWith(color: scheme.primary),
              ),
              const SizedBox(height: 4),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
