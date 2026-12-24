import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../platform/material_bridge.dart';
import '../../core/diag.dart';
import '../../core/link_guards.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';

/// 当前平台能不能开内置 WebView 做人机验证（webview_flutter 只带 Android/iOS）。
bool get linkVerifySupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// 下厨房要求人机验证时，在 App 里开一页 WebView 让用户滑一下。
///
/// 验证通过后对方页面自己 `location.replace` 回菜谱页；这里在每次
/// 主页面加载完成时试读一次 `document.documentElement.outerHTML`，
/// 认出是菜谱页（有 `recipe-name`）就把它带回上一页。
/// 用户取消返回 null。
class LinkVerifyPage extends StatefulWidget {
  const LinkVerifyPage({super.key, required this.url});

  final Uri url;

  @override
  State<LinkVerifyPage> createState() => _LinkVerifyPageState();
}

class _LinkVerifyPageState extends State<LinkVerifyPage> {
  WebViewController? _controller;
  String _hint = '如果出现滑块，滑一下就好；通过后自动继续';
  bool _grabbing = false;

  @override
  void initState() {
    super.initState();
    diag('verify.init url=' + widget.url.toString());
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame) return NavigationDecision.navigate;
            if (isAllowedRecipeWebUrl(request.url)) {
              return NavigationDecision.navigate;
            }
            diag('verify.blockedNav url=' + request.url);
            if (mounted) {
              setState(() => _hint = '已拦截外部页面跳转；返回取消或重试一次');
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (url) => _onPageFinished(url),
          onWebResourceError: (e) {
            // 子资源（图片、统计脚本）失败不影响验证，只报主页面
            if (e.isForMainFrame != true || !mounted) return;
            setState(() => _hint = '页面没打开：${e.description}');
          },
        ),
      )
      ..loadRequest(widget.url);
    _controller = c;
  }

  Future<void> _onPageFinished(String url) async {
    diag(
      'verify.pageFinished url=' +
          url +
          ' grabbing=' +
          _grabbing.toString() +
          ' mounted=' +
          mounted.toString(),
    );
    if (!mounted || _grabbing) return;
    if (!isAllowedRecipeWebUrl(url)) {
      diag('verify.blockedPage url=' + url);
      setState(() => _hint = '已拦截外部页面跳转；返回取消或重试一次');
      return;
    }
    if (url.contains('humancheck_captcha')) {
      setState(() => _hint = '请滑动完成验证，通过后会自动读取菜谱');
      return;
    }
    _grabbing = true;
    // 1.9.130：已经 pop 过一次就不再复位 _grabbing。
    // 退场动画期间 WebView 还可能再报一次 onPageFinished，复位了会二次 pop，
    // 把底下还在继续导入的编辑页一起弹掉。
    var popped = false;
    try {
      final raw = await _controller!.runJavaScriptReturningResult(
        'document.documentElement.outerHTML',
      );
      final html = _jsString(raw);
      diag(
        'verify.jsDone len=' +
            html.length.toString() +
            ' mounted=' +
            mounted.toString(),
      );
      if (!mounted) return;
      if (_isRecipeHtml(html)) {
        popped = true;
        // 第二道闸：本页已经不是当前路由（正在退场 / 已被取消 / 已 pop 过）就不再 pop，
        // 否则 pop 会落到下面的编辑页头上，把还在导入的编辑页弹掉。
        final route = ModalRoute.of(context);
        if (route == null || !route.isCurrent) {
          diag('verify.pop skipped notCurrent');
          return;
        }
        diag('verify.pop withHtml');
        Navigator.of(context).pop(html);
        return;
      }
      setState(() => _hint = '页面还在加载菜谱内容，稍等一下…');
    } catch (_) {
      if (mounted) setState(() => _hint = '没读到页面内容，返回重试一次');
    } finally {
      if (!popped) _grabbing = false;
    }
  }

  @override
  void dispose() {
    diag('verify.dispose');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = _controller;
    return Scaffold(
      appBar: appTopBar(
        context,
        title: '人机验证',
        backgroundColor: scheme.surface,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: scheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Text(
              _hint,
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
          Expanded(
            child: c == null
                ? const Center(child: AppProgress.circular())
                : WebViewWidget(controller: c),
          ),
        ],
      ),
    );
  }
}

/// 页面是否已经是菜谱正文页（不是验证页/错误页）。
/// 下厨房靠 `recipe-name` + `id="ings"`，懒饭靠 `recipe-name` + `recipe-ings`，
/// 豆果靠 `detail-name` + `catelink`/`buzhou`，美食杰靠 `cpc_c1` + `stepitem`/`c_mtr_li`。
bool _isRecipeHtml(String html) {
  if (html.contains('recipe-name') &&
      (html.contains('id="ings"') || html.contains('recipe-ings'))) {
    return true;
  }
  if (html.contains('detail-name') &&
      (html.contains('catelink') ||
          html.contains('buzhou') ||
          html.contains('detail-step'))) {
    return true;
  }
  if (html.contains('cpc_c1') &&
      html.contains('stepitem') &&
      html.contains('c_mtr_li')) {
    return true;
  }
  if (html.contains('DayDayCook') &&
      html.contains('分步说明') &&
      html.contains('配料')) {
    return true;
  }
  return false;
}

/// `runJavaScriptReturningResult` 在不同平台返回的形态不一样：
/// Android 上常常是带引号的 JSON 字符串，iOS 上是原文。统一解成原文。
String _jsString(Object raw) {
  if (raw is String) {
    var s = raw;
    if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
      try {
        final d = jsonDecode(s);
        if (d is String) s = d;
      } catch (_) {}
    }
    return s;
  }
  return raw.toString();
}
