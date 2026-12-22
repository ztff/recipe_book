import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'link_recipe.dart';
import 'diag.dart';

/// 系统「分享」进 App 的请求（Android ACTION_SEND text/plain，1.9.129）。
///
/// 原生侧（MainActivity.kt / `yg/share`）把 `EXTRA_TEXT` 原样送过来：
/// - 冷启动：文本先存进 pending，等 Dart 调 `getSharedText` 来取（取完原生清掉）；
/// - 运行中收到新分享：直接走 channel 的 `shared` 方法推过来。
///
/// 这里只负责「收」并把文本放进 [incomingShare]；要不要开导入页由界面层决定
/// （见 app.dart 的 HomeShell）。
final ValueNotifier<String?> incomingShare = ValueNotifier<String?>(null);

const MethodChannel _shareChannel = MethodChannel('yg/share');

/// 从一段分享文本里挑出下厨房链接；认不出返回 null。
String? sharedXiachufangLink(String text) {
  if (text.trim().isEmpty) return null;
  if (xiachufangRecipeId(text) == null) return null;
  return text.trim();
}

/// 从一段分享文本里挑出支持导入的菜谱链接
/// （下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书）；
/// 认不出返回 null（微信小程序短链也返回 null，由界面层单独提示）。
String? sharedRecipeLink(String text) {
  if (text.trim().isEmpty) return null;
  if (parseRecipeLink(text) == null) return null;
  return text.trim();
}

/// 挂在启动时调一次（main.dart）：先挂热启动回调，再问原生要冷启动带来的文本。
Future<void> initShareIntake() async {
  if (!Platform.isAndroid) return;
  diag('share.init');
  _shareChannel.setMethodCallHandler((call) async {
    if (call.method == 'shared') {
      final text = call.arguments;
      diag('share.push method=shared len=${text is String ? text.length : -1}');
      if (text is String && text.trim().isNotEmpty) {
        incomingShare.value = text;
      }
    }
    return null;
  });
  try {
    final initial = await _shareChannel.invokeMethod<String>('getSharedText');
    diag('share.getSharedText len=${initial?.length ?? -1}');
    if (initial != null && initial.trim().isNotEmpty) {
      incomingShare.value = initial;
    }
  } catch (_) {
    // 没有原生实现（桌面端 / 旧包）就当没有分享入口
  }
}