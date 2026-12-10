import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 到点的系统通知。
///
/// 为什么需要它：前台靠页面里的 ticker 提醒就够了，但应用切到后台、被系统
/// 冻结或锁屏之后 ticker 会停，锅里那一步到点就没人告诉你。所以切到后台时
/// 把「还剩多少秒」交给系统闹钟，到点由系统发通知，跟前台无关。
///
/// 只有 Android 有原生实现；Windows 和测试环境走不到这个通道，全部静默忽略，
/// 绝不能因为通知失败影响到做菜流程。
class CookTimerNotify {
  static const MethodChannel _ch = MethodChannel('yg/timer');

  /// 已经排给系统的通知，退出页面时要按 id 逐个撤掉。
  static final Set<int> _scheduled = {};

  /// 测试专用：装上之后所有原生调用只记一行日志，不真的发出去。
  ///
  /// 为什么需要它：`flutter test` 跑在桌面 VM 上，[_supported] 恒为 false，
  /// 原生闹钟和铃声一条都走不到，于是「到点到底喊没喊响」在单测里原本完全
  /// 看不见——1.9.115 修的那个「设置里开了响提示音、Android 上到点一声不响」
  /// 正是这么漏出去的。测试断言的就是这里记下的调用序列。
  @visibleForTesting
  static List<String>? debugCallLog;

  /// 调试日志开着就记一条并返回 true（调用方据此直接返回）。
  static bool _logged(String call) {
    final log = debugCallLog;
    if (log == null) return false;
    log.add(call);
    return true;
  }

  static bool get _supported {
    if (Platform.isAndroid) return true;
    return false;
  }

  /// 申请通知权限（Android 13+ 需要运行时授权）。失败就算了，不影响前台。
  static Future<void> ensurePermission() async {
    if (_logged('ensurePermission')) return;
    if (!_supported) return;
    try {
      await _ch.invokeMethod<void>('requestPermission');
    } catch (_) {}
  }

  static Future<void> schedule({
    required int id,
    required int seconds,
    required String title,
    required String body,
    bool silent = false,
  }) async {
    if (seconds <= 0) return;
    if (_logged('schedule id=$id seconds=$seconds silent=$silent')) {
      _scheduled.add(id);
      return;
    }
    if (!_supported) return;
    try {
      await _ch.invokeMethod<void>('schedule', {
        'id': id,
        'seconds': seconds,
        'title': title,
        'body': body,
        'silent': silent,
      });
      _scheduled.add(id);
    } catch (_) {}
  }

  /// 前台到点的提示音。
  ///
  /// Android 走原生：借系统的闹铃铃声播 2.5 秒（USAGE_ALARM，勿扰下也响）。
  /// 不能只靠 Flutter 的 `SystemSound.play(alert)`——`SystemSoundType.alert`
  /// 是桌面平台专有的，Android / iOS 上引擎直接忽略，实机到点一声不响，
  /// 而设置里明明写着「计时到点响提示音」（1.9.115 实机巡检发现）。
  /// 其它平台继续用系统提示音，无声就算了，不额外引音频资源。
  static Future<void> playSound() async {
    if (_logged('sound')) return;
    if (!_supported) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
      return;
    }
    try {
      await _ch.invokeMethod<void>('sound');
    } catch (_) {}
  }

  static Future<void> cancel(int id) async {
    if (_logged('cancel id=$id')) {
      _scheduled.remove(id);
      return;
    }
    if (!_supported) return;
    _scheduled.remove(id);
    try {
      await _ch.invokeMethod<void>('cancel', {'id': id});
    } catch (_) {}
  }

  /// 退出烹饪页、或回到前台自己接管提醒时调用。
  static Future<void> cancelAll() async {
    if (_logged('cancelAll')) {
      _scheduled.clear();
      return;
    }
    if (!_supported) return;
    final ids = _scheduled.toList();
    _scheduled.clear();
    try {
      await _ch.invokeMethod<void>('cancelAll');
      return;
    } catch (_) {}
    for (final id in ids) {
      try {
        await _ch.invokeMethod<void>('cancel', {'id': id});
      } catch (_) {}
    }
  }
}
