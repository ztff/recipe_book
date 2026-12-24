import 'dart:async';
import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

import '../../core/diag.dart';
import '../../core/link_guards.dart';
import '../../core/link_recipe.dart';
import '../../platform/material_bridge.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';

/// 1.9.141 最小原型：在小红书内置 WebView 里打开分享链接，
/// 等笔记渲染完再读页面 `outerHTML`，解析成「标题 + 正文 + 封面」草稿。
///
/// 短链（xhslink.com）会由 WebView 自动跟随 302；如果撞上登录/验证页，
/// 用户先在页面里完成，再点右上角「读取」重试。
class XiaohongshuImportPage extends StatefulWidget {
  const XiaohongshuImportPage({super.key, required this.url});

  final Uri url;

  @override
  State<XiaohongshuImportPage> createState() => _XiaohongshuImportPageState();
}

class _XiaohongshuImportPageState extends State<XiaohongshuImportPage> {
  WebViewController? _controller;
  String _hint = '正在打开小红书笔记…';
  bool _grabbing = false;
  bool _popped = false;
  bool _navBlocked = false;
  int _attempts = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    diag('xhs.init url=' + widget.url.toString());
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame) return NavigationDecision.navigate;
            if (isAllowedXiaohongshuWebUrl(request.url)) {
              return NavigationDecision.navigate;
            }
            diag('xhs.blockedNav url=' + request.url);
            _cancelRetry();
            _navBlocked = true;
            if (mounted && !_popped) {
              setState(() => _hint = '已拦截外部页面跳转；点右上角「读取」重试或取消');
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (url) => _onPageFinished(url),
          onWebResourceError: (e) {
            if (e.isForMainFrame != true || !mounted) return;
            setState(() => _hint = '页面没打开：${e.description}');
          },
        ),
      )
      ..loadRequest(widget.url);
    _controller = c;
  }

  void _cancelRetry() {
    _retry?.cancel();
    _retry = null;
  }

  bool _looksBlockedUrl(String raw) {
    final u = Uri.tryParse(raw);
    if (u == null) return false;
    final path = u.path.toLowerCase();
    return u.host.toLowerCase().contains('login') ||
        path.contains('login') ||
        path.contains('captcha') ||
        path.contains('verify') ||
        path.contains('humancheck');
  }

  bool _looksBlockedHtml(String html) =>
      html.contains('扫码验证') ||
      html.contains('请登录') ||
      html.contains('登录后查看') ||
      html.contains('website-login') ||
      html.contains('humancheck');

  bool _looksUnavailableUrl(String raw) {
    final u = Uri.tryParse(raw);
    if (u == null) return raw.contains('error_code=300031');
    return u.path.toLowerCase().contains('/404') ||
        u.queryParameters['error_code'] == '300031' ||
        raw.contains('error_code=300031');
  }

  bool _looksUnavailable(String html, String url) =>
      isXiaohongshuUnavailableHtml(html, sourceUrl: url) ||
      _looksUnavailableUrl(url);

  static const _unavailableHint = '这条小红书笔记暂时无法浏览（可能已删除、仅自己可见或链接过期），换一条分享链接试试';

  void _onPageFinished(String url) {
    diag(
      'xhs.pageFinished url=' +
          url +
          ' grabbing=' +
          _grabbing.toString() +
          ' mounted=' +
          mounted.toString(),
    );
    if (!mounted || _popped) return;
    if (!isAllowedXiaohongshuWebUrl(url)) {
      _cancelRetry();
      _navBlocked = true;
      diag('xhs.blockedPage url=' + url);
      setState(() => _hint = '已拦截外部页面跳转；点右上角「读取」重试或取消');
      return;
    }
    _navBlocked = false;
    if (_looksBlockedUrl(url)) {
      _cancelRetry();
      setState(() => _hint = '小红书要求登录或验证，先在页面里完成，再点右上角「读取」');
      return;
    }
    if (_looksUnavailableUrl(url)) {
      _cancelRetry();
      diag('xhs.unavailable url=' + url);
      setState(() => _hint = _unavailableHint);
      return;
    }
    _grab();
  }

  Future<void> _grab({bool manual = false}) async {
    if (_grabbing || _popped) return;
    final c = _controller;
    if (c == null) return;
    _grabbing = true;
    if (manual) {
      _cancelRetry();
      _attempts = 0;
      _navBlocked = false;
      if (mounted) setState(() => _hint = '正在读取笔记标题、正文和封面…');
    }
    try {
      final raw = await c.runJavaScriptReturningResult(
        'document.documentElement.outerHTML',
      );
      final html = _jsString(raw);
      final current = await c.currentUrl() ?? widget.url.toString();
      diag(
        'xhs.jsDone len=' +
            html.length.toString() +
            ' url=' +
            current +
            ' mounted=' +
            mounted.toString(),
      );
      if (!mounted || _popped) return;
      if (_navBlocked) return;
      if (!isAllowedXiaohongshuWebUrl(current)) {
        _cancelRetry();
        _navBlocked = true;
        diag('xhs.blockedCurrentUrl url=' + current);
        setState(() => _hint = '已拦截外部页面跳转；点右上角「读取」重试或取消');
        return;
      }
      if (_looksUnavailable(html, current)) {
        _cancelRetry();
        diag('xhs.unavailable html url=' + current);
        setState(() => _hint = _unavailableHint);
        return;
      }
      final draft = parseXiaohongshuHtml(html, sourceUrl: current);
      if (draft != null) {
        final route = ModalRoute.of(context);
        if (route == null || !route.isCurrent) {
          diag('xhs.pop skipped notCurrent');
          return;
        }
        _popped = true;
        _cancelRetry();
        diag('xhs.pop name=' + draft.name);
        Navigator.of(context).pop(draft);
        return;
      }
      if (_looksBlockedHtml(html)) {
        _cancelRetry();
        setState(() => _hint = '小红书要求登录或验证，先在页面里完成，再点右上角「读取」');
        return;
      }
      _attempts++;
      if (_attempts >= 5) {
        _cancelRetry();
        setState(() => _hint = '没读到笔记正文，点右上角「读取」重试；如果出现登录/验证，请先完成');
      } else {
        setState(() => _hint = '页面还在加载笔记内容，稍等一下…');
        _cancelRetry();
        _retry = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) _grab();
        });
      }
    } catch (_) {
      if (mounted && !_popped) {
        setState(() => _hint = '没读到页面内容，点右上角「读取」重试一次');
      }
    } finally {
      _grabbing = false;
    }
  }

  @override
  void dispose() {
    _cancelRetry();
    diag('xhs.dispose');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = _controller;
    return Scaffold(
      appBar: appTopBar(
        context,
        title: '读取小红书笔记',
        backgroundColor: scheme.surface,
        actions: [
          AppTextButton(
            onPressed: () => _grab(manual: true),
            child: const Text('读取'),
          ),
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
