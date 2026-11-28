import 'dart:io';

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

  static bool get _supported {
    if (Platform.isAndroid) return true;
    return false;
  }

  /// 申请通知权限（Android 13+ 需要运行时授权）。失败就算了，不影响前台。
  static Future<void> ensurePermission() async {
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
    if (!_supported || seconds <= 0) return;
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

  static Future<void> cancel(int id) async {
    if (!_supported) return;
    _scheduled.remove(id);
    try {
      await _ch.invokeMethod<void>('cancel', {'id': id});
    } catch (_) {}
  }

  /// 退出烹饪页、或回到前台自己接管提醒时调用。
  static Future<void> cancelAll() async {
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
