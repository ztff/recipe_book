import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/animated_number.dart';
import '../../widgets/scroll_shade.dart';

/// 做菜统计：一张 2×3 的矩阵卡，卡下一句总结。1.8.92（P4）。
///
/// 原来是一屏四张小卡 + 「最常做」列表卡 + 「最近记录」列表卡——五个方块
/// 互相抢注意力，眼睛找不到先看哪个。框架里这块只留一张卡：六个数字排成
/// 2 列 × 3 行，下面一句白话把"最近怎么样"说完；记录明细本来就在详情页
/// 的「做过的记录」里，不必在统计页再铺一遍。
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
      body: ScrollShade(
        child: StreamBuilder<StatsSummary>(
          stream: _stream,
          builder: (context, snap) {
            final s = snap.data;
            if (s == null) {
              return const Center(child: AppProgress.circular());
            }
            return _body(context, s);
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, StatsSummary s) {
    final scheme = Theme.of(context).colorScheme;
    final top = s.topRecipes.isEmpty ? null : s.topRecipes.first;
    final last = s.recentCooks.isEmpty ? null : s.recentCooks.first;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.md,
        AppSpace.page,
        AppSpace.pageBottom,
      ),
      children: [
        AppCard(
          color: scheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.xl,
              vertical: AppSpace.xl,
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _num(
                      context,
                      '菜谱',
                      s.totalRecipes.toDouble(),
                      suffix: ' 道',
                    ),
                    _num(context, '做过', s.totalCooks.toDouble(), suffix: ' 次'),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _num(
                      context,
                      '做过的天',
                      s.cookedDays.toDouble(),
                      suffix: ' 天',
                    ),
                    _num(context, '平均分', s.averageRating, decimals: 1),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _text(
                      context,
                      '最常做',
                      top?.name,
                      tail: top == null ? null : top.count.toString() + ' 次',
                    ),
                    _text(
                      context,
                      '最近做',
                      last?.name,
                      tail: last == null
                          ? null
                          : DateTime.fromMillisecondsSinceEpoch(last.at)
                                .toLocal()
                                .toString()
                                .substring(5, 10),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpace.lg,
            left: AppSpace.xs,
            right: AppSpace.xs,
          ),
          child: Text(
            _summary(
              s,
              top?.name,
              last == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(last.at).toLocal(),
            ),
            style: TextStyle(
              fontSize: AppType.caption,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  /// 一句白话总结：只说"最近"，不重复上面的数字。
  String _summary(StatsSummary s, String? topName, DateTime? lastAt) {
    if (s.totalCooks == 0) {
      return '还没有做过菜。做完第一道菜，这里就开始有数了。';
    }
    final buf = StringBuffer();
    if (topName != null) buf.write('最常做的是' + topName + '。');
    if (lastAt != null) {
      buf.write(
        '上次做是 ' +
            lastAt.month.toString() +
            ' 月 ' +
            lastAt.day.toString() +
            ' 日。',
      );
    }
    buf.write('近 30 天做了 ' + s.cookedLast30Days.toString() + ' 次。');
    return buf.toString();
  }

  /// 数字格：数字 Title 20 加粗等宽，单位 Label；标签 Label 字距拉开。
  Widget _num(
    BuildContext context,
    String label,
    double? value, {
    int decimals = 0,
    String suffix = '',
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              AnimatedNumber(
                value: value,
                decimals: decimals,
                // 等宽数字：滚动的时候位数不会左右抖。
                style: appTypeEmphasized(M3ETypeRole.titleLarge).copyWith(
                  fontSize: AppType.title,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (suffix.isNotEmpty)
                Text(
                  suffix,
                  style: TextStyle(
                    fontSize: AppType.label,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          _label(context, label),
        ],
      ),
    );
  }

  /// 文字格：数值位换成菜名（Title 20），下面一行灰标签，次数/日期挂在标签后面。
  ///
  /// 1.8.92 第一版把「1 次」放在菜名右边，菜名一长就顶到隔壁那一列去——
  /// 数字可以并排，文字不行。改成挂在标签行后面，两列各自守住自己的宽度。
  Widget _text(
    BuildContext context,
    String label,
    String? value, {
    String? tail,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: AppType.title * AppType.titleHeight,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppType.title,
                  height: AppType.titleHeight,
                  fontWeight: AppType.titleWeight,
                  letterSpacing: -0.2,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              Flexible(child: _label(context, label)),
              if (tail != null)
                Flexible(
                  child: Text(
                    ' · ' + tail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.label,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: AppType.label,
        height: 1.25,
        fontWeight: FontWeight.w500,
        letterSpacing: 1.2,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
