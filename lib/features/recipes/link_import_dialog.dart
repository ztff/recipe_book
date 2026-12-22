import 'package:flutter/services.dart';

import '../../core/link_recipe.dart';
import '../../platform/material_bridge.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';

/// 让用户贴一条下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书分享链接
/// （1.9.128，1.9.138 加懒饭，1.9.139 加豆果和美食杰，1.9.140 加日日煮，1.9.141 加小红书）。
///
/// 打开时先读一眼剪贴板：里面正好是支持的菜谱链接就直接填进去，省一步粘贴；
/// 不是就留空，用户自己贴。返回用户确认的原始文本，取消返回 null。
Future<String?> showLinkImportDialog(BuildContext context) {
  return showAppDialog<String>(
    context: context,
    builder: (_) => const _LinkImportDialog(),
  );
}

class _LinkImportDialog extends StatefulWidget {
  const _LinkImportDialog();

  @override
  State<_LinkImportDialog> createState() => _LinkImportDialogState();
}

class _LinkImportDialogState extends State<_LinkImportDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _fillFromClipboard();
  }

  Future<void> _fillFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final t = (data?.text ?? '').trim();
      if (!mounted || _ctrl.text.trim().isNotEmpty) return;
      if (parseRecipeLink(t) != null) {
        _ctrl.text = t;
        _ctrl.selection = TextSelection.collapsed(offset: t.length);
      }
    } catch (_) {
      // 读不到剪贴板（部分桌面环境/权限）就当没这回事，用户手贴
    }
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final t = (data?.text ?? '').trim();
      if (!mounted || t.isEmpty) return;
      setState(() {
        _ctrl.text = t;
        _ctrl.selection = TextSelection.collapsed(offset: t.length);
        _error = null;
      });
    } catch (_) {}
  }

  void _submit() {
    final t = _ctrl.text.trim();
    // 在弹窗里就拦下来：认不出链接时别把弹窗关掉，用户改一改还能接着贴
    if (t.isEmpty) {
      setState(() => _error = '把分享链接贴进来');
      return;
    }
    if (isWechatMiniProgramLink(t)) {
      setState(() => _error = kWechatMiniProgramLinkHint);
      return;
    }
    if (parseRecipeLink(t) == null) {
      setState(
        () => _error = '没认出菜谱链接（支持下厨房、懒饭、豆果、美食杰、日日煮、小红书）',
      );
      return;
    }
    Navigator.of(context).pop(t);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: const Text('从链接导入'),
      content: SizedBox(
        width: 320,
        child: AppTextField(
          controller: _ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          label: '菜谱链接',
          hint: '粘贴下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书链接或整段文案',
          supportingText: '支持下厨房、懒饭、豆果、美食杰、日日煮、小红书的菜谱链接',
          errorText: _error,
          textInputAction: TextInputAction.done,
          onChanged: (v) {
            if (isWechatMiniProgramLink(v)) {
              if (_error != kWechatMiniProgramLinkHint) {
                setState(() => _error = kWechatMiniProgramLinkHint);
              }
            } else if (_error != null) {
              setState(() => _error = null);
            }
          },
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        AppTextButton(
          muted: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        AppTextButton(onPressed: _paste, child: const Text('粘贴')),
        AppFilledButton(onPressed: _submit, child: const Text('导入')),
      ],
    );
  }
}