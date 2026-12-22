import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/bottom_bar_extent.dart';
import '../../core/nav_intents.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/animated_number.dart';
import '../../widgets/dashed_panel.dart';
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
      appBar: appTabBar(context, title: '统计'),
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
    // 1.9.4：零记录时不再铺一张全是 0 的矩阵卡 + 一句话就完事（一屏 900+px
    // 纸面，读起来像页面没加载完）。改成一块虚线引导卡：告诉用户这里将来会
    // 有什么，并给一个能立刻做的动作。
    //
    // 一道菜都没有的时候连矩阵也不留——六格全是 0 + "—" 是纯噪音，
    // 只留一块"记第一道菜"。
    if (s.totalCooks == 0) {
      return ListView(
        // 1.9.121：主壳 extendBody 之后，底部让位换成含手势条的
        // [AppSpace.listBottomFor]，否则最后一格会被胶囊压住。
        padding: EdgeInsets.fromLTRB(
          AppSpace.page,
          AppSpace.md,
          AppSpace.page,
          listBottomClearanceOf(context),
        ),
        children: [
          if (s.totalRecipes == 0)
            _emptyGuide(
              context,
              title: '还没有菜谱',
              body:
                  '记下第一道菜，做完一次就有数：\n'
                  '做过几次、平均几分、最常做的是哪道。',
              action: '记第一道菜',
              onPressed: requestRecipesTab,
            )
          else ...[
            _statsMatrix(context, s, top, last),
            // 1.9.127 A5 这里给了 `cardGap`(12)，理由是"卡与卡"。实拍一看是错的：
            // 矩阵卡是结果，虚线卡是"还没有结果，先去做一道"的引导——两张卡
            // 说的是两件事，不是同一段的并列卡。12 让虚线框贴着矩阵卡的下沿，
            // 135% 下看着像矩阵卡自己的一部分（1212-A6 实拍，缝隙 33px≈12.6dp）。
            // 改 24：介于并列卡 12 与段间 32 之间，因为这张卡没有外面的组标题
            // 做缓冲，给满 32 会空出一片纸。
            const SizedBox(height: AppSpace.xl),
            _emptyGuide(
              context,
              // 1.9.126：标题不再写「还没有做过菜」——上面矩阵第一行就摆着
              // 「0 次 · 做过」，同一屏里把同一句话说两遍。这里改成承诺句：
              // 矩阵给事实，卡给下一步。
              title: '做完第一道就有数了',
              // 1.9.80：两句各占一行。写成一句 30 字时，135% 下折在
              // 「平 / 均」中间，把"平均几分"劈成两行——中文没有词边界，
              // 靠运气断不可控，这里直接按句子给硬换行。
              body:
                  '挑一道做完，这里就会记下：\n'
                  '做过几次、平均几分、最常做的是哪道。',
              action: '去做第一道菜',
              onPressed: requestPickTab,
            ),
          ],
        ],
      );
    }
    return ListView(
      // 1.9.121：同上，底部让位含手势条。
      padding: EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.md,
        AppSpace.page,
        listBottomClearanceOf(context),
      ),
      children: [
        _statsMatrix(context, s, top, last),
        _cuisineBar(context, s),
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

  /// 零记录时的引导卡：虚线框 + 一句话 + 一个可点的动作。
  ///
  /// 图标用 outline 色的线性图标（不是彩色的）：空态不该比内容更亮，
  /// 它只是"占个位、指个方向"。
  Widget _emptyGuide(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
    required VoidCallback onPressed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return DashedPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.local_dining_outlined,
            size: 24,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            title,
            style: TextStyle(
              fontSize: AppType.title,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            body,
            style: TextStyle(
              fontSize: AppType.caption,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          AppFilledButton.icon(
            onPressed: onPressed,
            icon: const Icon(Icons.restaurant_menu, size: 20),
            label: Text(action),
          ),
        ],
      ),
    );
  }

  /// 2×3 的矩阵卡。
  Widget _statsMatrix(
    BuildContext context,
    StatsSummary s,
    ({int id, String name, int count})? top,
    ({int at, int? rating, String name})? last,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      color: scheme.surfaceContainerLow,
      child: Padding(
        // 1.9.127 A4：全站卡内边是 `AppSpace.card` 16，这一张故意用 xl。
        // 六格里每格是「9 道 / 菜谱」两行，135% 下 16 会让数字列贴在一起；
        // 多出的 8 也正好让这张卡和下面的空态卡在宽度上分出主次。
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.xl,
          vertical: AppSpace.xl,
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _num(context, '菜谱', s.totalRecipes.toDouble(), suffix: ' 道'),
                _num(context, '做过', s.totalCooks.toDouble(), suffix: ' 次'),
              ],
            ),
            const SizedBox(height: AppSpace.xl),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _num(context, '做过的天', s.cookedDays.toDouble(), suffix: ' 天'),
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
    );
  }

  /// 「菜谱构成」细横条（1.9.43）。
  ///
  /// 矩阵卡回答的是"我做了几次"，回答不了"我这一本里都是些什么菜"。
  /// 这是体检方案 §1.3 的可选加强项：按 `cuisine` 分档的 8dp 堆叠条 +
  /// 一行图例，只用现有字段，不建表、不加页面。
  ///
  /// 不套卡：`docs/ui-framework.md` §7.5 规定这页只允许一张卡（零记录时
  /// 第二块只能是虚线卡），所以条和图例直接贴在纸面上。
  ///
  /// 只有一种菜系时整块不画——一根满宽的实心条读不出"构成"，还容易被
  /// 当成一条分隔线。
  Widget _cuisineBar(BuildContext context, StatsSummary s) {
    final all = s.cuisineCounts;
    if (all.length < 2) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;

    // 最多画四档，剩下的并成「其他」：8dp 高的条到第五段已经分不清，
    // 图例也会换行。
    const maxBands = 4;
    final restCount = all.skip(maxBands).fold<int>(0, (a, b) => a + b.count);
    final bands = <({String cuisine, int count})>[
      ...all.take(maxBands),
      if (restCount > 0) (cuisine: '其他', count: restCount),
    ];
    // 一路淡下去的墨色：这页不该出现第二种色相（§3 的饱和色只留给主操作）。
    // 最深 0.85（不是 1.0，别和标题抢）、最浅 0.24——再浅这一段就快看不见了。
    const alphas = [0.85, 0.66, 0.48, 0.34, 0.24];

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _label(context, '菜谱构成')),
              Text(
                s.totalRecipes.toString() +
                    ' 道 · ' +
                    all.length.toString() +
                    ' 个菜系',
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              for (var i = 0; i < bands.length; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  flex: bands[i].count,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: alphas[i]),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.sm,
            children: [
              for (var i = 0; i < bands.length; i++)
                _bandLegend(context, bands[i], alphas[i]),
            ],
          ),
        ],
      ),
    );
  }

  /// 图例一格：色点 + 「家常 4」。色点必须和条上那一段同色同透明度，
  /// 否则用户要靠猜哪段是哪档。
  Widget _bandLegend(
    BuildContext context,
    ({String cuisine, int count}) band,
    double alpha,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.onSurface.withValues(alpha: alpha),
          ),
        ),
        const SizedBox(width: AppSpace.sm - 2),
        Text(
          band.cuisine + ' ' + band.count.toString(),
          style: TextStyle(
            fontSize: AppType.label,
            height: 1.25,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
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
          SizedBox(
            height: AppType.title * AppType.titleHeight,
            child: value == null
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _empty(context),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      AnimatedNumber(
                        value: value,
                        decimals: decimals,
                        // 等宽数字：滚动的时候位数不会左右抖。
                        style: appTypeEmphasized(M3ETypeRole.titleLarge)
                            .copyWith(
                              fontSize: AppType.title,
                              color: scheme.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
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
              child: value == null
                  ? _empty(context)
                  : Text(
                      value,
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

  /// 空值：不再拿 20 号的「—」占数字位（1.9.69）。
  ///
  /// 深色 135% 下，那一横在四个格里出现三次，读起来像分隔线，还和 20 号的
  /// 真数字同一个重量——一眼扫过去分不清"没有数据"和"数据是 0"。
  /// 现在空位只用 13 号的灰字「暂无」，重量落到和标签同一层：数字格只突出
  /// 真有数的那几格。
  Widget _empty(BuildContext context) {
    // 1.9.119：空位的行盒原来是 13 × 1.4 = 18.2，在 26 高的数字位里居中摆；
    // 而隔壁格的真数字是「Row + baseline」贴着上沿排的。135% 实测两者基线
    // 差 31px——「暂无」比「0 天」低整整一档，六格读起来不在一张表上。
    // 行盒撑到和数字位等高、字落在行盒底部，基线就回到同一条线上（还差约
    // 2dp，肉眼看不到）；字号和颜色一个字没动，重量仍在标签那一层。
    return Text(
      '暂无',
      style: TextStyle(
        fontSize: AppType.caption,
        height: (AppType.title * AppType.titleHeight) / AppType.caption,
        fontWeight: FontWeight.w500,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
