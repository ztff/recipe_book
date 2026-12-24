import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 调起系统分享面板发纯文本（1.9.151，Android `yg/share` 的 `shareText`）。
///
/// 接收分享也走同一个 channel（见 `share_intake.dart`）：那边管 Android 的
/// `ACTION_SEND` 进 App，这边管把一条文本送出 App。
const MethodChannel _shareChannel = MethodChannel('yg/share');

/// 当前平台有没有实现「把纯文本交给系统分享」。目前只有 Android 原生侧有；
/// Windows 桌面端只给复制文本，不显示这一项。
bool get canShareTextToSystem => defaultTargetPlatform == TargetPlatform.android;

/// 打开系统分享选择器发送一段纯文本。成功调起返回 true；
/// 平台不支持、文本为空或原生调用失败返回 false（由界面提示改用复制）。
Future<bool> shareTextToSystem(String text, {String title = ''}) async {
  if (!canShareTextToSystem || text.trim().isEmpty) return false;
  try {
    final ok = await _shareChannel.invokeMethod<bool>('shareText', {
      'text': text,
      'title': title,
    });
    return ok ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}