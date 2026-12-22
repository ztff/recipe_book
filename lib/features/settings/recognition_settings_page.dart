import 'package:file_picker/file_picker.dart';

import '../../platform/material_bridge.dart';

import 'package:path/path.dart' as p;

import '../../data/ocr_raw_store.dart';
import '../../data/db_holder.dart';
import '../../core/design_tokens.dart';
import 'ingredient_rules_page.dart';
import 'settings_common.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';

/// 识别：识别规则、重新套用、导出识别记录、OCR 说明。
class RecognitionSettingsPage extends StatefulWidget {
  const RecognitionSettingsPage({super.key});

  @override
  State<RecognitionSettingsPage> createState() =>
      _RecognitionSettingsPageState();
}

class _RecognitionSettingsPageState extends State<RecognitionSettingsPage> {
  bool _busy = false;
  int _ocrRawCount = 0;

  @override
  void initState() {
    super.initState();
    _ocrRawCount = OcrRawStore.count;
  }

  Future<void> _reapplyRules() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('重新套用识别规则？'),
        content: const Text(
          '会按当前规则重排所有菜谱的用料分组和单位，步骤文本里的空白和标点也会归一化。'
          '你手改过的会被覆盖。',
        ),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            // 1.9.113：手改的会被覆盖，和「重置」同一档。
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('开始'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final ings = appDb.reapplyIngredientRules();
    final steps = appDb.normalizeStepText();
    if (!mounted) return;
    showSnack(
      context,
      '改了 ' + ings.toString() + ' 条用料、' + steps.toString() + ' 个步骤',
    );
  }

  Future<void> _exportOcrRaw() async {
    final latest = OcrRawStore.latest();
    if (latest == null) {
      showSnack(context, '还没有识别记录，先去导入一张截图');
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await latest.readAsBytes();
      final name = p.basename(latest.path);
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存识别记录',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted) return;
      setState(() => _ocrRawCount = OcrRawStore.count);
      showSnack(context, uri == null ? '已取消保存' : '识别记录已保存，发给开发者就能定位问题');
    } catch (e) {
      if (mounted) showSnack(context, '导出失败：' + e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '识别'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                AppListTile(
                  leading: const Icon(Icons.rule_outlined),
                  title: const Text('识别规则'),
                  // 1.9.79：原来「哪些算调料、没写单位时按什么勺算」17 个字，
                  // 135% 下折成两行，第二行只剩「勺算」——M3E 把 leading 垂直
                  // 居中，图标正好落在两行之间，像给第二行配的项目符号。
                  // 收到 12 个字，一行放得下（测试里守着 13 个字的上限）。
                  subtitle: const Text('哪些算调料、按什么勺算'),
                  // 1.9.115：整行给一句语义。不给的话 M3E 的 headline 和
                  // supportingText 各自上报一次，读屏把「识别规则、哪些算调料」
                  // 念两遍。
                  semanticLabel: '识别规则，哪些算调料、按什么勺算',
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const IngredientRulesPage(),
                    ),
                  ),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.sync_outlined),
                  title: const Text('重新套用规则'),
                  // 原来 18 个字，「…的分组和单 / 位」把「单位」拆到两行。
                  subtitle: const Text('按当前规则重排用料分组'),
                  semanticLabel: '重新套用规则，按当前规则重排用料分组',
                  onTap: _reapplyRules,
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('导出识别记录'),
                  subtitle: Text(
                    _ocrRawCount == 0
                        ? '识别后留档，可导出排查'
                        : '留档 ' + _ocrRawCount.toString() + ' 份，导出最近一份',
                  ),
                  semanticLabel: _ocrRawCount == 0
                      ? '导出识别记录，识别后留档，可导出排查'
                      : '导出识别记录，留档 ' + _ocrRawCount.toString() + ' 份，导出最近一份',
                  onTap: _busy ? null : _exportOcrRaw,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: const AppListTile(
              leading: Icon(Icons.auto_awesome_outlined),
              title: Text('本地 PaddleOCR'),
              // 1.9.65：整句说明挪到卡片下面（AppNote），副标题只留一句短的。
              // 原来那句三十多个字，135% 下被省略号切在"不联网。长…"。
              subtitle: Text('PP-OCRv4 随包，识别不联网'),
            ),
          ),
          const AppNote('模型随安装包一起放着，识别全在手机上跑。长图会先分片再逐片识别，约 10 秒。'),
          const SizedBox(height: AppSpace.lg),
          // 1.9.126 · U21a：这页到上面那句就完了，135% 下下半屏 55% 是空的
          // （取证 `07-识别.png`）。补的三句话不是凑数，全是代码里的事实：
          // `OcrRawStore.keep = 200`、单份约 10 KB、导出走 `OcrRawStore.latest()`
          // 只拿最新一份。
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.card),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '识别留档',
                    style: TextStyle(
                      fontSize: AppType.label,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    '每次识别后把原始行留一份，只留最近 200 份'
                    '（单份约 10 KB，加起来约 2 MB），更早的自动删掉。',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    '「导出识别记录」拿到的是最近一次那份 JSON，'
                    '用来排查问题，不当备份用。',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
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
