import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/pick_image.dart';
import '../../core/screenshot_guess.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../data/image_store.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_dialogs.dart';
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
    // 1.9.126：体检顺手把结论写进库（`recipes.cover_kind`），首页和选菜网格
    // 就不用各自去解图判一遍了。只写命中的那些——没命中的保持原值，
    // 它们要么已经是 photo、要么还是 null 等后台扫，写回来会把旧结论
    // 抹成"照片"，万一以后判据收紧就等于悄悄改了口径。
    var wrote = false;
    for (final r in result.suspects) {
      try {
        appDb.setCoverKind(r.id, true, ping: false);
        wrote = true;
      } catch (_) {}
    }
    if (wrote) appDb.ping();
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
    // 新封面当场判一次（解一张 64 宽缩略图，几十毫秒）。不判也行——后台扫
    // 下次启动会补——但用户正在这一页上盯着这张卡，不该等到下次启动才知道
    // 它是不是还是截图。
    try {
      final g = await guessCoverPatchOfFile(imageFile(name));
      appDb.setCoverKind(r.id, g?.likely ?? false);
    } catch (_) {}
    if (!mounted) return;
    appSnack('封面换好了', context: context);
    _scan();
  }

  /// 1.9.126：一步下台的出口。
  ///
  /// 「换一张」对着一张整屏截图其实很难选对：手机相册里随手一张就是截图。
  /// 而"只裁上半"这条路走不通——封面在裁剪时就存成了 16:9，原始整屏
  /// `image_store` 里没有留，裁掉的那部分已经没了。
  /// 所以给的是另一条路：这些封面全清掉，页面上自然回落到菜系色 + 首字的
  /// 色卡（首页、选菜网格、今日吃什么同一套 `DishGlyph.fillOf`）。
  /// 色卡不比一张糊字差，而且一眼认得出是哪道菜。
  Future<void> _dropAll() async {
    final n = _suspects.length;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: Text('这 ' + n.toString() + ' 张都不用图？'),
        content: const Text('封面会清掉，换成菜名首字的色卡。原来那张图一起删掉，不能恢复。'),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('都不用图'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    for (final r in _suspects) {
      final old = r.imagePath;
      appDb.setRecipeCover(r.id, null);
      if (old != null) await deleteImageQuietly(old);
    }
    if (!mounted) return;
    appSnack('换了 ' + n.toString() + ' 张色卡', context: context);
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
                    '正在看 ' + _done.toString() + '/' + _total.toString(),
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
          //
          // 1.9.127（B6）：这条"全通过"的路径原来是一个死页——一个勾环两行字，
          // 全屏再没有能点的东西，也没有任何话解释"凭什么说它没问题"。
          // 现在把判据卡一并放出来（和挑出问题时看到的是同一张卡），
          // 底下补一个「重新检查一遍」——用户在这个 App 里换封面的路径有好几条
          // （详情页、编辑页、选图裁剪），换完回来这一页不会自己知道。
          : _suspects.isEmpty
          ? ListView(
              // 1.9.127 A3 批二：两态都跟 AppSpace.page 走。
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                40,
                AppSpace.page,
                32,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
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
                const SizedBox(height: AppSpace.xl),
                _RulesCard(scheme: scheme),
                const SizedBox(height: AppSpace.sm),
                Center(
                  child: AppTextButton(
                    key: const ValueKey('cover-check-again'),
                    onPressed: _scan,
                    child: const Text('重新检查一遍'),
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                8,
                AppSpace.page,
                32,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1.9.124（批二 U11）：原来是两段四行约 110 字——第一段说
                      // "看着是手机截图"，第二段讲 16:9 裁切、状态栏、为什么，
                      // 三行在解释成因，只有最后半句讲怎么做。现在合成一句两行：
                      // "是几张 + 为什么不好 + 该点哪里"，成因细节不再占屏。
                      // 顺带去掉了 0.8 透明度那档灰（§7.16 里没有这种写法，
                      // 135% 下也几乎读不出来）。
                      Text(
                        '这 ' +
                            _suspects.length.toString() +
                            ' 张封面是整屏截图，裁进 16:9 只剩中间一条。'
                                '点右边「换一张」，换成直接拍的照片就行。',
                        style: TextStyle(
                          fontSize: AppType.caption,
                          height: 1.6,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      // 1.9.126（U21b）：「都不用图，换成色卡」原来是挂在这段说明
                      // 底下的一行橙色裸字，现在挪到页面最底那张卡里——原因写在
                      // 下面 Append 处的注释里。
                    ],
                  ),
                ),
                AppCard(
                  color: scheme.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.card,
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
                // 1.9.126（U20r）：结果通常只有 1–3 条，下面大半屏是空纸，
                // 看着像"还没扫完"。补一张"凭什么挑出它"的卡——三条判据
                // 全部来自 `screenshot_guess.dart` 的实际逻辑，不是文案凑数，
                // 用户看完能自己判断"这张要不要换"。
                const SizedBox(height: AppSpace.md),
                _RulesCard(scheme: scheme),
                // 1.9.126 · U21b：这条批量出口原来挂在说明底下，是一行橙色裸字——
                // 没有下划线、没有箭头，`AppTextButton` 自带的行内内距还让它比正文
                // 右移一截（关于页那次踩的是同一个坑，§87.3）；位置又夹在
                // "凭什么挑出来"和名单之间，把那一句读断了。
                // 现在挪到最底，做成一行整块可点的卡片：箭头说明能点，副标题把后果
                // 写上（不可恢复），离名单也够远，不容易误触。
                const SizedBox(height: AppSpace.md),
                AppCard(
                  color: scheme.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  child: AppTappable(
                    key: const ValueKey('drop-all-covers'),
                    semanticButton: true,
                    // 不给 semanticLabel：`M3ETappable` 是把 label 和子节点的文字
                    // 合并成一条的，再传一遍会读成「…换掉这 1 张…都不用图，换成
                    // 色卡…清掉这 1 张…」，同一句报两遍。让两行文本自己合。
                    onTap: _dropAll,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.card,
                        AppSpace.cardY,
                        AppSpace.card,
                        AppSpace.cardY,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '都不用图，换成色卡',
                                  style: TextStyle(
                                    fontSize: AppType.body,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: AppSpace.titleGap),
                                Text(
                                  '清掉这 ' +
                                      _suspects.length.toString() +
                                      ' 张，回落到菜名首字的色卡',
                                  style: TextStyle(
                                    fontSize: AppType.caption,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// 三条判据（`guessCoverPatchOfFile` 的实际规则）。
class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.scheme});

  final ColorScheme scheme;

  static const _rules = <(String, String)>[
    ('整屏截图', '一行行字铺满画面，缩成封面后全是糊字'),
    ('大片纸底', '白底或浅底占了大半张图，没有菜'),
    ('横向平色条', '裁进 16:9 只剩中间一条，上下都被切掉'),
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.card,
          AppSpace.cardY,
          AppSpace.card,
          AppSpace.cardY,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '什么样的封面会被挑出来',
              style: TextStyle(
                fontSize: AppType.label,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            for (var i = 0; i < _rules.length; i++) ...[
              if (i != 0) const SizedBox(height: AppSpace.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: _rules[i].$1 + '：',
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.5,
                              color: scheme.onSurface,
                            ),
                          ),
                          TextSpan(
                            text: _rules[i].$2,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 给「数据与备份」页用的入口副标题：这里不预扫，所以不报数量。
const String kCoverCheckSubtitle = '查查有没有把截图当封面的';
