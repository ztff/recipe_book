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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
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
        const SizedBox(height: 14),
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
        const SizedBox(height: 28),
        _sectionTitle(context, '最常做'),
        AppCard(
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
        const SizedBox(height: 24),
        _sectionTitle(context, '最近记录'),
        AppCard(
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

  /// 小节标题：比正文小一号、但拉开字距并转成次要色——像杂志的栏目标签，
  /// 而不是又来一个大标题跟卡片抢注意力。
  Widget _sectionTitle(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 13,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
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
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              AnimatedNumber(
                value: value,
                decimals: decimals,
                suffix: suffix,
                // 等宽数字：滚动的时候位数不会左右抖。
                style: appTypeEmphasized(M3ETypeRole.headlineSmall).copyWith(
                  color: scheme.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
