/// 抓下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮菜谱页与图片（纯 dart:io，不依赖第三方包）。
///
/// 下厨房手机站背后挂着阿里云人机验证（滑块）。同一台机器第一次请求
/// 往往会被重定向到 `humancheck_captcha` 验证页，这时候返回
/// [LinkFetchError.humanCheck]，由界面层弹内置 WebView 让用户滑一下，
/// 验证通过后的页面 HTML 从 WebView 里取（见 `link_verify_page.dart`）。
/// 懒饭网页版（lanfanapp.com）同为 Nuxt SSR，直接 GET 返回正文，
/// 复用同一套抓取与错误分类，Referer 换成 lanfanapp.com。
/// 图片在 chuimg CDN 上，不受验证影响，直接下载。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'link_guards.dart';

/// 手机站 UA：桌面 UA 更容易触发验证，手机站返回的也是同一套 Nuxt 页面。
const String kXiachufangMobileUA =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

enum LinkFetchError {
  /// 连不上 / 超时
  network,

  /// 404 或页面写着「页面不存在」
  notFound,

  /// 撞上了阿里云人机验证
  humanCheck,

  /// 响应体超过 [kMaxLinkHtmlBytes] 上限
  tooLarge,

  /// 其它 HTTP 状态码
  http,
}

class LinkFetchResult {
  const LinkFetchResult.ok(this.html) : error = null, statusCode = 200;

  const LinkFetchResult.fail(LinkFetchError this.error, {this.statusCode})
    : html = null;

  final String? html;
  final LinkFetchError? error;
  final int? statusCode;

  bool get ok => html != null && html!.isNotEmpty;
}

/// 判断一段 HTML 是不是人机验证页。
bool looksLikeHumanCheck(String html) =>
    html.contains('滑动验证') ||
    html.contains('humancheck_captcha') ||
    html.contains('aliyundrive-validate') ||
    html.contains('AliyunCaptcha');

/// 抓一页下厨房菜谱。
Future<LinkFetchResult> fetchXiachufangRecipe(
  Uri uri, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) => _fetchRecipePage(
  uri,
  referer: 'https://m.xiachufang.com/',
  timeout: timeout,
  client: client,
);

/// 抓一页懒饭菜谱（lanfanapp.com 也是 Nuxt SSR，直接返回正文）。
Future<LinkFetchResult> fetchLanfanRecipe(
  Uri uri, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) => _fetchRecipePage(
  uri,
  referer: 'https://lanfanapp.com/',
  timeout: timeout,
  client: client,
);

/// 抓一页豆果美食菜谱（移动站服务端渲染）。
Future<LinkFetchResult> fetchDouguoRecipe(
  Uri uri, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) => _fetchRecipePage(
  uri,
  referer: 'https://m.douguo.com/',
  timeout: timeout,
  client: client,
);

/// 抓一页美食杰菜谱（m.meishi.cc 服务端渲染；页面固定走 http，
/// 该站 https 证书链在 Dart/BoringSSL 下缺中间证书）。
Future<LinkFetchResult> fetchMeishiRecipe(
  Uri uri, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) {
  // 调用方若仍传了 https://m.meishi.cc/…，统一降级成 http 再抓。
  final u =
      uri.isScheme('https') && uri.host.toLowerCase().endsWith('meishi.cc')
      ? uri.replace(scheme: 'http')
      : uri;
  return _fetchRecipePage(
    u,
    referer: 'http://m.meishi.cc/',
    timeout: timeout,
    client: client,
  );
}

/// 抓一页日日煮菜谱（Next.js 服务端渲染）。
Future<LinkFetchResult> fetchDaydaycookRecipe(
  Uri uri, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) => _fetchRecipePage(
  uri,
  referer: 'https://www.daydaycook.com/zh-Hans/recipes',
  timeout: timeout,
  client: client,
);

Future<LinkFetchResult> _fetchRecipePage(
  Uri uri, {
  required String referer,
  required Duration timeout,
  HttpClient? client,
}) async {
  final c = client ?? HttpClient();
  c.connectionTimeout = timeout;
  c.userAgent = kXiachufangMobileUA;
  try {
    final req = await c.getUrl(uri).timeout(timeout);
    req.headers.set(
      HttpHeaders.acceptHeader,
      'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    );
    req.headers.set(HttpHeaders.acceptLanguageHeader, 'zh-CN,zh;q=0.9');
    req.headers.set(HttpHeaders.refererHeader, referer);
    final resp = await req.close().timeout(timeout);
    if (resp.contentLength > kMaxLinkHtmlBytes) {
      await _discardResponse(resp);
      return const LinkFetchResult.fail(LinkFetchError.tooLarge);
    }
    final body = await _readCappedHtml(resp).timeout(timeout);
    if (looksLikeHumanCheck(body)) {
      return const LinkFetchResult.fail(LinkFetchError.humanCheck);
    }
    if (resp.statusCode == 404 || body.contains('页面不存在')) {
      return LinkFetchResult.fail(
        LinkFetchError.notFound,
        statusCode: resp.statusCode,
      );
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return LinkFetchResult.fail(
        LinkFetchError.http,
        statusCode: resp.statusCode,
      );
    }
    return LinkFetchResult.ok(body);
  } on _HtmlTooLarge {
    return const LinkFetchResult.fail(LinkFetchError.tooLarge);
  } on TimeoutException {
    return const LinkFetchResult.fail(LinkFetchError.network);
  } on SocketException {
    return const LinkFetchResult.fail(LinkFetchError.network);
  } on HandshakeException {
    return const LinkFetchResult.fail(LinkFetchError.network);
  } on HttpException {
    return const LinkFetchResult.fail(LinkFetchError.network);
  } catch (_) {
    return const LinkFetchResult.fail(LinkFetchError.network);
  } finally {
    if (client == null) c.close(force: true);
  }
}

/// 按块读取页面 HTML，并在超过 [kMaxLinkHtmlBytes] 时立即中止。
Future<String> _readCappedHtml(HttpClientResponse resp) async {
  final b = BytesBuilder(copy: false);
  await for (final chunk in resp) {
    b.add(chunk);
    if (b.length > kMaxLinkHtmlBytes) throw const _HtmlTooLarge();
  }
  return utf8.decode(b.takeBytes(), allowMalformed: true);
}

class _HtmlTooLarge implements Exception {
  const _HtmlTooLarge();
}

/// 取消/丢弃不再读取的响应流，避免连接或缓冲继续占用。
Future<void> _discardResponse(HttpClientResponse resp) async {
  try {
    await resp.listen(null).cancel();
  } catch (_) {}
}

/// 下载一张图，返回字节；失败返回 null（调用方跳过这张图，不中断导入）。
///
/// 图片 URL 来自第三方页面 HTML，必须先过 [isAllowedLinkImageUri] 主机
/// 白名单；重定向手动逐跳跟随，每一跳都重新校验目标主机，避免被跳转到
/// 内网/环回地址或无关站点。
Future<Uint8List?> downloadLinkImage(
  String url, {
  Duration timeout = const Duration(seconds: 20),
  HttpClient? client,
}) async {
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } catch (_) {
    return null;
  }
  if (!isAllowedLinkImageUri(uri)) return null;
  final c = client ?? HttpClient();
  c.connectionTimeout = timeout;
  c.userAgent = kXiachufangMobileUA;
  try {
    var current = uri;
    // 最多跟 3 次重定向；每一跳都重新校验白名单。
    for (var redirects = 0; redirects < 4; redirects++) {
      if (!isAllowedLinkImageUri(current)) return null;
      final req = await c.getUrl(current).timeout(timeout);
      req.followRedirects = false;
      final host = current.host.toLowerCase();
      final referer = host.contains('douguo.com')
          ? 'https://m.douguo.com/'
          : host.contains('meishi')
          ? 'http://m.meishi.cc/'
          : host.contains('sanity.io') || host.contains('daydaycook.com')
          ? 'https://www.daydaycook.com/'
          : host.contains('xhscdn.com') || host.contains('xiaohongshu.com')
          ? 'https://www.xiaohongshu.com/'
          : host.contains('lanfanapp.com')
          ? 'https://lanfanapp.com/'
          : 'https://m.xiachufang.com/';
      req.headers.set(HttpHeaders.refererHeader, referer);
      req.headers.set(HttpHeaders.acceptHeader, 'image/*,*/*;q=0.8');
      final resp = await req.close().timeout(timeout);
      if (_isRedirectStatus(resp.statusCode)) {
        final location = resp.headers.value(HttpHeaders.locationHeader);
        await _discardResponse(resp);
        if (location == null || location.isEmpty) return null;
        final next = current.resolve(location);
        if (!isAllowedLinkImageUri(next)) return null;
        current = next;
        continue;
      }
      if (resp.statusCode != 200) {
        await _discardResponse(resp);
        return null;
      }
      final mime = resp.headers.contentType?.mimeType ?? '';
      if (mime.isNotEmpty && !mime.startsWith('image/')) {
        await _discardResponse(resp);
        return null;
      }
      if (resp.contentLength > kMaxLinkImageBytes) {
        await _discardResponse(resp);
        return null;
      }
      final bytes = await _readCappedImage(resp).timeout(timeout);
      if (bytes == null || !_looksLikeImageBytes(bytes)) return null;
      return bytes;
    }
    return null;
  } on TimeoutException {
    return null;
  } on SocketException {
    return null;
  } on HttpException {
    return null;
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close(force: true);
  }
}

bool _isRedirectStatus(int code) =>
    code == 301 || code == 302 || code == 303 || code == 307 || code == 308;

/// 按块读取图片字节，超过 [kMaxLinkImageBytes] 立即放弃。
Future<Uint8List?> _readCappedImage(HttpClientResponse resp) async {
  final b = BytesBuilder(copy: false);
  await for (final chunk in resp) {
    b.add(chunk);
    if (b.length > kMaxLinkImageBytes) return null;
  }
  return b.takeBytes();
}

/// 别把 CDN 返回的 HTML 错误页当图片存进相册目录。
bool _looksLikeImageBytes(Uint8List b) {
  if (b.length < 12) return false;
  // JPEG: FF D8 FF
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return true;
  // PNG: 89 50 4E 47
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return true;
  }
  // GIF: GIF8
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x38) {
    return true;
  }
  // WEBP: RIFF....WEBP
  if (b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return true;
  }
  return false;
}
