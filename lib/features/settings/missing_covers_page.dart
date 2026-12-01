import 'dart:io';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/cover_actions.dart';
import '../../widgets/recipe_card.dart';
import '../recipes/cover_pick.dart';
import '../recipes/recipe_detail_page.dart';

/// 封面缺失：哪几道菜的图读不出来了（1.9.47）。
///
/// 1.9.46 让"文件名还在、图没了"优雅降级——列表退成清单行、今日卡走纸面版。
/// 代价是它从此**看不见**了：用户只会觉得"这道菜怎么没图"，不知道是图丢了，
/// 更不知道能修。这个页面把那份名单摆出来，点进去在详情页重拍一张就行。
///
/// 入口只在设置页、且只在名单非空时出现——首页不弹任何东西。这是有意的：
/// 一条需要用户动手的状态，不该在"今天吃什么"的地方拦人。
class MissingCoversPage extends StatefulWidget {
  const MissingCoversPage({super.key});

  @override
  State<MissingCoversPage> createState() => _MissingCoversPageState();
}

class _MissingCoversPageState extends State<MissingCoversPage> {
  List<RecipeRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    List<RecipeRow> rows;
    try {
      rows = appDb.queryMissingCoverRecipes();
    } catch (_) {
      // 导入备份会短暂关连接：拿不到就先空着，返回设置页时会重新算
      rows = const [];
    }
    if (mounted) setState(() => _rows = rows);
  }

  Future<void> _open(RecipeRow r) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeDetailPage(recipeId: r.id)),
    );
    // 回来可能刚补了图（或被删了），名单要重算
    _reload();
  }

  /// 行尾「补一张」：直接选图 → 裁成 16:9 → 写回封面（1.9.48）。
  ///
  /// 1.9.47 只把名单摆出来，"修"仍要走「点开这道菜 → 铅笔 → 点封面」三步。
  /// 那一页存在的意义就是"顺手修掉"，多两步就不顺手了。
  Future<void> _fixCover(RecipeRow r) async {
    final action = await showCoverActions(
      context,
      allowCamera: Platform.isAndroid || Platform.isIOS,
      // 这里本来就没有封面（或读不出来），不给「移除图片」
      hasImage: false,
    );
    if (action == null || !mounted) return;
    if (action == CoverAction.remove) return;

    final name = await pickAndCropCover(
      context,
      camera: action == CoverAction.camera,
    );
    if (!mounted || name == null) return;
    // 空串 = 用户在裁剪页点了「不要这张」：本来就没图，当作取消
    if (name.isEmpty) return;

    try {
      appDb.setRecipeCover(r.id, name);
    } catch (_) {
      // 写库失败就别假装补上了：提示一句，让用户还能去详情页再试
      if (mounted) appSnack('封面没存上，再试一次', context: context);
      return;
    }
    _reload();
    if (mounted) appSnack('封面补上了', context: context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '封面缺失'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 28,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: AppSpace.md),
                    Text(
                      '封面都在，不用管它',
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '这些菜的记录、用料和步骤都还在，只是封面文件读不出来了。',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.6,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    '恢复备份时图没跟上、清缓存、换机只搬了库，都会这样。'
                    '点右边「补一张」就能重拍或换一张，不用进去编辑整道菜。',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.6,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            AppCard(
              color: scheme.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              // 清单行本身不带左右内边距（首页里就是贴着页面 20 走的），
              // 塞进卡片后要补一档 16，否则菜名会贴着卡片圆角。
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: Column(
                  children: [
                    for (var i = 0; i < _rows.length; i++)
                      RecipeListRow(
                        recipe: _rows[i],
                        onTap: () => _open(_rows[i]),
                        showDivider: i != _rows.length - 1,
                        showCookChip: false,
                        trailing: AppTextButton(
                          onPressed: () => _fixCover(_rows[i]),
                          height: 32,
                          child: const Text('补一张'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
