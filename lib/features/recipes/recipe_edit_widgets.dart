import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../data/image_store.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_surfaces.dart';

/// 编辑页的「用料行」与「步骤卡」。
///
/// 1.7.52 从 `recipe_edit_page.dart`（1608 行）拆出来：这个文件只放
/// 「给定一份数据，画成什么样」，页面那边只管状态和业务流程。
/// 拆的时候刻意把三个对话回调做成参数（选分组 / 选单位 / 选计时），
/// 页面里剩下的那层薄包装负责弹窗、setState、改列表——
/// 这样这里完全不认识 `_ings` / `_steps`，改版式不会牵动保存逻辑。

/// 一行用料：分组签 + 名称 + 数量 + 单位 + 删除。
class IngEdit {
  IngEdit({
    String name = '',
    String qty = '',
    this.grp = '主料',
    this.unit = '克',
    this.low = false,
  }) : nameCtrl = TextEditingController(text: name),
       qtyCtrl = TextEditingController(text: qty);

  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String grp;
  String unit;

  /// 识别置信度偏低，卡片上会标出来提醒核对。
  bool low;

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
  }
}

/// 一步做法：文字 + 计时 + 配图。
class StepEdit {
  StepEdit({
    String text = '',
    this.timerSeconds,
    this.imagePath,
    this.low = false,
  }) : textCtrl = TextEditingController(text: text);

  final TextEditingController textCtrl;
  int? timerSeconds;
  String? imagePath;
  bool low;

  void dispose() => textCtrl.dispose();
}

/// 计时预设。null = 不用计时。
const List<int?> timerPresets = [null, 60, 180, 300, 600, 1800];

bool isCustomTimer(int? sec) => sec != null && !timerPresets.contains(sec);

String timerLabel(int sec) {
  if (sec % 60 != 0) return sec.toString() + ' 秒';
  final m = sec ~/ 60;
  if (m < 60) return m.toString() + ' 分钟';
  final h = sec ~/ 3600;
  final rest = (sec % 3600) ~/ 60;
  return rest == 0
      ? h.toString() + ' 小时'
      : h.toString() + ' 小时 ' + rest.toString() + ' 分';
}

/// 识别置信度偏低时的小标，点一下收掉。
Widget lowConfidenceMark(VoidCallback onDismiss) => M3ETooltip(
  message: '这行的字识别得没把握，核对一下',
  child: AppTappable(
    onTap: onDismiss,
    borderRadius: BorderRadius.circular(10),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Icon(Icons.error_outline, size: 16, color: Color(0xFFE69138)),
    ),
  ),
);

class IngredientEditRow extends StatelessWidget {
  const IngredientEditRow({
    super.key,
    required this.value,
    required this.onPickGroup,
    required this.onPickUnit,
    required this.onRemove,
    required this.onClearLow,
  });

  final IngEdit value;
  final VoidCallback onPickGroup;
  final VoidCallback onPickUnit;
  final VoidCallback onRemove;
  final VoidCallback onClearLow;

  @override
  Widget build(BuildContext context) {
    final e = value;
    final scheme = Theme.of(context).colorScheme;

    // 1.8.6：字号一大，这一行就塞不下了。分组签、数量、单位都是「内容多长
    // 就多宽」的东西，135% 下光它们三个就把宽度吃光，名称只剩 60dp，
    // 数量框的「数量」两字被裁掉——看起来像个坏掉的空槽（实拍确认）。
    // 大字号下改成两行：第一行分组签 + 名称 + 删除，第二行数量 + 单位。
    final double scale = MediaQuery.textScalerOf(context).scale(1.0);
    final bool stacked = scale >= 1.2;

    final Widget tag = GestureDetector(
      onTap: onPickGroup,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          e.grp,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: scheme.onSecondaryContainer),
        ),
      ),
    );

    final Widget nameField = AppTextField(
      controller: e.nameCtrl,
      hint: '名称',
      // 识别没把握：整块换成淡橙底。原来是一圈 Material 的橙线，
      // 换 M3E 后没有逐点边框，用底色表达同一件事。
      tint: e.low ? const Color(0x1FE69138) : null,
    );

    final Widget qtyField = SizedBox(
      width: stacked ? 96 : 58,
      child: AppTextField(
        controller: e.qtyCtrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
        ],
        hint: '数量',
      ),
    );

    final Widget unitField = AppTappable(
      borderRadius: BorderRadius.circular(12),
      onTap: onPickUnit,
      child: Container(
        height: appFieldHeight(context),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          e.unit.isEmpty ? '无' : e.unit,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );

    final Widget removeBtn = AppIconButton(
      onPressed: onRemove,
      icon: const Icon(Icons.remove_circle_outline, size: 20),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (e.low) lowConfidenceMark(onClearLow),
                    tag,
                    const SizedBox(width: 6),
                    Expanded(child: nameField),
                    removeBtn,
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    qtyField,
                    const SizedBox(width: 6),
                    // 不定宽拉伸的话，「克」会孤零零吊在一个超宽框的左边。
                    SizedBox(width: 150, child: unitField),
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (e.low) lowConfidenceMark(onClearLow),
                tag,
                const SizedBox(width: 6),
                Expanded(flex: 4, child: nameField),
                const SizedBox(width: 6),
                qtyField,
                const SizedBox(width: 6),
                SizedBox(width: 86, child: unitField),
                removeBtn,
              ],
            ),
    );
  }
}

class StepEditCard extends StatelessWidget {
  const StepEditCard({
    super.key,
    required this.index,
    required this.value,
    required this.onPickImage,
    required this.onClearImage,
    required this.onTimerSelected,
    required this.onCustomTimer,
    required this.onRemove,
    required this.onClearLow,
  });

  final int index;
  final StepEdit value;
  final VoidCallback onPickImage;
  final VoidCallback onClearImage;

  /// null = 不用计时；[timerPresets] 里的是预设。
  final ValueChanged<int?> onTimerSelected;

  /// 点「自定义」：交给页面弹时长对话框。
  final VoidCallback onCustomTimer;
  final VoidCallback onRemove;
  final VoidCallback onClearLow;

  @override
  Widget build(BuildContext context) {
    final s = value;
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    (index + 1).toString(),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                ),
                if (s.low) ...[
                  const SizedBox(width: 6),
                  lowConfidenceMark(onClearLow),
                ],
                const Spacer(),
                ReorderableDragStartListener(
                  index: index,
                  child: const M3ETooltip(
                    message: '按住拖动排序',
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Icon(Icons.drag_handle, size: 18),
                    ),
                  ),
                ),
                AppIconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                ),
              ],
            ),
            AppTextField(
              controller: s.textCtrl,
              maxLines: null,
              minLines: 2,
              hint: '这一步做什么…',
              // 直接写在卡片上，不要输入框自己的底色和圆角。
              borderless: true,
            ),
            if (s.imagePath != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      imageFile(s.imagePath!),
                      width: double.infinity,
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: AppIconButton(
                        dense: true,
                        icon: const Icon(Icons.close, size: 16),
                        tooltip: '去掉这一步的配图',
                        onPressed: onClearImage,
                      ),
                    ),
                  ),
                ],
              ),
            Row(
              children: [
                AppTextButton.icon(
                  onPressed: onPickImage,
                  icon: const Icon(Icons.image_outlined, size: 16),
                  label: Text(s.imagePath == null ? '配图' : '换图'),
                ),
                const Spacer(),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final opt in timerPresets)
                  AppChoiceChip(
                    label: Text(opt == null ? '不用计时' : timerLabel(opt)),
                    selected: s.timerSeconds == opt,
                    onSelected: (_) => onTimerSelected(opt),
                  ),
                AppChoiceChip(
                  label: Text(
                    isCustomTimer(s.timerSeconds)
                        ? timerLabel(s.timerSeconds!) + ' 自定义'
                        : '自定义',
                  ),
                  selected: isCustomTimer(s.timerSeconds),
                  onSelected: (_) => onCustomTimer(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
