import '../../platform/material_bridge.dart';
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

/// 短一点的时间：今年的省掉年份。
///
/// 1.9.74：「备份到 Download」那行写「上次 2026-12-01 18:20 · 每 7 天一次」，
/// 135% 字号下正好在「每 7 天」和「一次」之间折断。省掉年份就一行放得下，
/// 而"今年哪个月"本来也不需要年份。
String fmtTimeShort(DateTime t, {DateTime? now}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final today = now ?? DateTime.now();
  final head = t.year == today.year
      ? two(t.month) + '-' + two(t.day)
      : t.year.toString() + '-' + two(t.month) + '-' + two(t.day);
  return head + ' ' + two(t.hour) + ':' + two(t.minute);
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
