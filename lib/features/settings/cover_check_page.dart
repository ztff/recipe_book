import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/screenshot_guess.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../data/image_store.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/recipe_card.dart';
import '../recipes/cover_pick.dart';
import '../recipes/recipe_detail_page.dart';

/// 一次体检的结果：看过几张、名单里几个。
class CoverScanResult {
  const CoverScanResult({required this.checked, required this.suspects});

  final int checked;
  final List<RecipeRow> suspects;
}

/// 逐张过一遍：读文件 → 缩到 64 宽 → 三条判据。串行做的，
/// 为的是每张之间能刷一次进度；8 道菜基本看不到进度条，200 道才用得上。
Future<CoverScanResult> scanScreenshotCovers({
  void Function(int done, int total)? onProgress,
}) async {
  List<RecipeRow> rows;
  try {
    rows = appDb
        .queryRecipes()
        .where((r) => hasCoverImage(r.imagePath))
        .toList();
  } catch (_) {
    // 导入备份会短暂关连接：拿不到就当没有，不在这里报错
    rows = const [];
  }
  onProgress?.call(0, rows.length);

  final suspects = <RecipeRow>[];
  for (var i = 0; i < rows.length; i++) {
    // 存下来的封面已经裁成 16:9，只能看内容：大片纸底 + 大片横向平色。
    // 1.9.53 那条"竖长比"判据在这里用不上——比例信息在裁剪时就丢掉了。
    final g = await guessCoverPatchOfFile(imageFile(rows[i].imagePath!));
    if (g != null && g.likely) suspects.add(rows[i]);
    onProgress?.call(i + 1, rows.length);
  }
  return CoverScanResult(checked: rows.length, suspects: suspects);
}

/// 封面体检：把"图在、但那张图是手机截图"的菜挑出来（1.9.54）。
///
/// 1.9.53 只拦住了新选的图——存量数据照样躺着。演示数据里那道菜就是活例：
/// 封面是一张 App 整屏截图，列表卡上能看见别的菜名压在汤面上，
/// 而且因为"文件读得出来"，1.9.47 的「封面缺失」页永远发现不了它。
///
/// 和「封面缺失」的分工：那个管**图没了**，这个管**图还在但选错了**。
/// 两个页面都不在首页拦人，都只在设置里，都要用户自己进来。
class CoverCheckPage extends StatefulWidget {
  const CoverCheckPage({super.key, this.scanner});

  /// 测试里换掉真扫描（widget test 的假时钟推不动文件 I/O）。
  ///
  /// 签名和 [scanScreenshotCovers] 一致：`onProgress` 是命名参数，
  /// 写成位置参数会在运行时炸成 "Closure call with mismatched arguments"。
  final Future<CoverScanResult> Function({
    void Function(int done, int total)? onProgress,
  })?
  scanner;

  @override
  State<CoverCheckPage> createState() => _CoverCheckPageState();
}

class _CoverCheckPageState extends State<CoverCheckPage> {
  bool _scanning = true;
  int _done = 0;
  int _total = 0;
  List<RecipeRow> _suspects = const [];

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() {
      _scanning = true;
      _done = 0;
      _total = 0;
      _suspects = const [];
    });

    final scan = widget.scanner ?? scanScreenshotCovers;
    final result = await scan(
      onProgress: (done, total) {
        if (!mounted) return;
        setState(() {
          _done = done;
          _total = total;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _suspects = result.suspects;
      _total = result.checked;
      _done = result.checked;
      _scanning = false;
    });
  }

  Future<void> _open(RecipeRow r) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => RecipeDetailPage(recipeId: r.id)));
    if (mounted) _scan();
  }

  /// 行尾「换一张」：走和编辑页同一条链（选图 → 判是不是截图 → 裁 16:9）。
  Future<void> _replace(RecipeRow r) async {
    final name = await pickAndCropCover(context, title: '换一张封面');
    if (!mounted || name == null) return;
    // 空串 = 在裁剪页点了「不要这张」：保持原样，别把封面清掉
    if (name.isEmpty) return;
    try {
      appDb.setRecipeCover(r.id, name);
    } catch (_) {
      if (mounted) appSnack('封面没存上，再试一次', context: context);
      return;
    }
    if (!mounted) return;
    appSnack('封面换好了', context: context);
    _scan();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '封面体检'),
      body: _scanning
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppProgress.circular(),
                  const SizedBox(height: AppSpace.lg),
                  Text(
                    '正在看 ' + _done.toString() + ' / ' + _total.toString(),
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          // 1.9.74：空态整块居中，不再塞在 ListView 顶上（原来 top: 48，
          // 一屏八成是空的，看着像页面没加载完）。两行字也不再是 11.5 + 0.7
          // 透明度——那档灰在 135% 下几乎读不出来（§7.16 的两种写法里没有这种）。
          //
          // 这里没用 EmptyGlow（选菜页那层暖光）：它的径向渐变收到 0.62 半径后，
          // alpha 从 1/255 掉到 0 的那一圈会在深色底上留下一条确有实据的细环
          // （实机 1.9.74 巡检放大可见）。空页要的只是"摆正"，不是底光。
          : _suspects.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 40,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: AppSpace.md),
                    Text(
                      '封面都挺像照片',
                      style: TextStyle(
                        fontSize: AppType.body,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      '看过的 ' + _total.toString() + ' 张里没有一张像截图',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '这几张封面看着是手机截图。',
                        style: TextStyle(
                          fontSize: AppType.caption,
                          height: 1.6,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        '封面是 16:9 的横条，整屏截图塞进来只剩中间一条，'
                        '状态栏和别的页面的字都会跟着裁进去。'
                        '点右边「换一张」，挑一张直接拍的照片就行。',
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _suspects.length; i++)
                          RecipeListRow(
                            recipe: _suspects[i],
                            onTap: () => _open(_suspects[i]),
                            showDivider: i != _suspects.length - 1,
                            showCookChip: false,
                            trailing: AppTextButton(
                              onPressed: () => _replace(_suspects[i]),
                              height: 32,
                              child: const Text('换一张'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// 给「数据与备份」页用的入口副标题：这里不预扫，所以不报数量。
const String kCoverCheckSubtitle = '查查有没有把截图当封面的';
