/// Default dialog labels.
///
/// 1.9.114：原文件是英文，这些串大多只进语义树、或作为兜底按钮文案，
/// 中文界面里读屏会念「Dismiss」。本 App 只做中文，直接改成中文默认值
/// （本项目 vendored，见 VENDORED.md）。
abstract final class M3EDialogStrings {
  /// Close action label.
  static const String close = '关闭';

  /// Dismissive action label.
  static const String cancel = '取消';

  /// Confirming action label.
  static const String confirm = '确定';

  /// Scrim barrier label.
  static const String dismiss = '关闭';

  /// Full-screen route barrier label.
  static const String fullScreen = '全屏对话框';

  /// Discard dialog headline.
  static const String discardTitle = '放弃未保存的改动？';

  /// Discard dialog keep action.
  static const String keepEditing = '继续编辑';

  /// Discard dialog confirm action.
  static const String discard = '放弃';

  /// Semantic hint for a truncated headline.
  static const String expandHeadline = '展开完整标题';
}
