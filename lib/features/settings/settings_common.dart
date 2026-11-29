import 'package:material_ui/material_ui.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_surfaces.dart';

/// 设置页几个二级页面共用的格式化与提示。

void showSnack(BuildContext context, String msg) {
  appSnack(msg, context: context);
}

String fmtTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return t.year.toString() +
      '-' +
      two(t.month) +
      '-' +
      two(t.day) +
      ' ' +
      two(t.hour) +
      ':' +
      two(t.minute);
}

String fmtSize(int b) {
  if (b < 1024) return b.toString() + ' B';
  if (b < 1024 * 1024) return (b / 1024).toStringAsFixed(0) + ' KB';
  return (b / 1024 / 1024).toStringAsFixed(1) + ' MB';
}

/// 设置分组卡片，统一圆角底色。
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(children: children),
    );
  }
}
