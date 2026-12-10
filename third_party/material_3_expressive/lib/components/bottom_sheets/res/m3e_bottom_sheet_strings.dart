/// Default strings for bottom sheets.
///
/// 1.9.114：原文件是英文（'Drag handle' / 'Dismiss' / 'Collapsed'…），
/// 这些串只进语义树、不出现在画面上，所以中文界面里读屏会念英文。
/// 本 App 只做中文，直接改成中文默认值（本项目 vendored，见 VENDORED.md）。
abstract final class M3EBottomSheetStrings {
  const M3EBottomSheetStrings._();

  /// Drag handle label.
  static const String dragHandle = '拖动把手';

  /// Expand action.
  static const String expand = '展开';

  /// Collapse action.
  static const String collapse = '收起';

  /// Dismiss action.
  static const String dismiss = '关闭';

  /// Close action.
  static const String close = '关闭';

  /// Preview height value.
  static const String preview = '预览高度';

  /// Collapsed height value.
  static const String collapsed = '已收起';

  /// Expanded height value.
  static const String expanded = '已展开';

  /// Full-screen height value.
  static const String fullScreen = '全屏';
}
