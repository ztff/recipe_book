
import '../../platform/material_bridge.dart';

import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_controls.dart';

/// 「这次做得怎么样？」评分框（1.9.42 做菜页，1.9.134 起详情页结算也复用）。
///
/// 返回值：
/// - `null`：关掉弹窗没确认（不记账）；
/// - `(rating: null, note: null)`：点了「跳过」——记一次「做过」，但不写分数；
/// - `(rating: n, note: ...)`：打分后点「记录」。
Future<({int? rating, String? note})?> showCookRateDialog(
  BuildContext context,
) {
  return showAppDialog<({int? rating, String? note})>(
    context: context,
    builder: (c) => const CookRateDialog(),
  );
}

class CookRateDialog extends StatefulWidget {
  const CookRateDialog({super.key});

  @override
  State<CookRateDialog> createState() => _CookRateDialogState();
}

class _CookRateDialogState extends State<CookRateDialog> {
  int _rating = 0;
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: const Text('这次做得怎么样？'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                // 1.9.112：五颗星原来完全没有语义——AppIconButton 不传
                // tooltip 就不出节点，读屏只能听到「这次做得怎么样？」+
                // 「跳过」「记录」，中间那排星是点不出来的空白。
                // 这里补「N 分」+ 按钮 + 选中态；excludeSemantics 会把
                // 图标自己的空节点吃掉，动作改由本节点提供。
                Semantics(
                  label: i.toString() + ' 分',
                  button: true,
                  selected: i == _rating,
                  onTap: () => setState(() => _rating = i),
                  excludeSemantics: true,
                  child: AppIconButton(
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(
                      i <= _rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 30,
                    ),
                  ),
                ),
            ],
          ),
          AppTextField(
            controller: _noteCtrl,
            maxLines: 2,
            hint: '下次改进一句话（可不填）',
          ),
        ],
      ),
      actions: [
        AppTextButton(
          // 跳过 = 这次不评价：记一次「做过」，但不写分数，
          // 否则 0 分会被当成有效评分算进平均分。
          onPressed: () => Navigator.pop<({int? rating, String? note})>(
            context,
            (rating: null, note: null),
          ),
          child: const Text('跳过'),
        ),
        AppFilledButton(
          onPressed: () =>
              Navigator.pop<({int? rating, String? note})>(context, (
                rating: _rating == 0 ? null : _rating,
                note: _noteCtrl.text.trim().isEmpty
                    ? null
                    : _noteCtrl.text.trim(),
              )),
          child: const Text('记录'),
        ),
      ],
    );
  }
}