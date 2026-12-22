import 'package:wakelock_plus/wakelock_plus.dart';

import 'app_settings.dart';
import 'diag.dart';

/// 屏幕常亮（1.9.133）。
///
/// 1.9.132 的诊断日志抓到真因：`cook.wakelock enable` 之后用户回到了菜谱详情页
/// （他平时就是停在这一页边看边做），做菜页 dispose 时把常亮还了回去，而详情页
/// 从来没要过常亮——于是两分钟左右就熄屏。
///
/// 现在详情页和做菜页都持有一份常亮。wakelock_plus 底层是窗口的
/// FLAG_KEEP_SCREEN_ON，一个全局开关；两页会一前一后叠在一起（详情 → 做菜 →
/// 返回详情），如果谁走谁就 disable，会把还留在下面的那一页也一起关掉。
/// 所以这里按「持有者」计数：只要还有一个页面拿着、且设置里的「保持屏幕常亮」
/// 是开的，就保持 enable。
abstract final class KeepAwake {
  static final Set<Object> _holders = <Object>{};
  static bool _applied = false;

  /// 页面声明自己要/不要常亮（设置项变化时也调它）。
  static void hold(Object owner, {required bool on}) {
    if (on) {
      _holders.add(owner);
    } else {
      _holders.remove(owner);
    }
    _apply('hold');
  }

  /// 页面走了：把这一份还回去。
  static void release(Object owner) {
    if (_holders.remove(owner)) _apply('release');
  }

  /// 回到前台时再补一次（个别 ROM 会在 pause 时把窗口标记清掉）。
  static void reapply() {
    if (!_applied) return;
    diag('awake.reapply holders=${_holders.length}');
    WakelockPlus.enable().catchError((Object e) {
      diag('awake.err ' + e.toString());
    });
  }

  /// 测试用：只清计数，不碰平台通道。
  static void resetForTest() {
    _holders.clear();
    _applied = false;
  }

  static void _apply(String why) {
    final want = _holders.isNotEmpty && appSettings.value.keepAwake;
    if (want == _applied) {
      diag('awake.keep on=$want holders=${_holders.length} ($why)');
      return;
    }
    _applied = want;
    diag(
      'awake.wakelock ' + (want ? 'enable' : 'disable') +
          ' holders=${_holders.length} ($why)',
    );
    final f = want ? WakelockPlus.enable() : WakelockPlus.disable();
    f.catchError((Object e) {
      diag('awake.err ' + e.toString());
    });
  }
}