import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/link_fetch.dart';
import 'package:recipe_book/core/link_guards.dart';

/// 第三轮审查 N2/N3/N4 的回归测试：
/// - 菜谱页 HTML 超过 4MB 上限中止；
/// - 图片下载仅允许站点/CDN 白名单，逐跳校验重定向；
/// - 两个内置 WebView 的导航域名白名单。
void main() {
  group('N2 HTML 响应体上限', () {
    Future<HttpServer> startServer(
      Future<void> Function(HttpRequest req) handler,
    ) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        try {
          await handler(req);
        } catch (_) {
          // 客户端因超限提前断开时，服务端写响应可能抛错，测试忽略。
        }
      });
      addTearDown(() => server.close(force: true));
      return server;
    }

    test('正常小页面照常返回', () async {
      final server = await startServer((req) async {
        req.response.headers.contentType = ContentType.html;
        req.response.write(
          '<html><body><h1 class="recipe-name">测试菜</h1></body></html>',
        );
        await req.response.close();
      });
      final res = await fetchXiachufangRecipe(
        Uri.parse('http://127.0.0.1:${server.port}/recipe/1/'),
      );
      expect(res.ok, isTrue);
      expect(res.html, contains('测试菜'));
    });

    test('Content-Length 超过上限时直接放弃', () async {
      final server = await startServer((req) async {
        final body = 'a' * (kMaxLinkHtmlBytes + 1);
        req.response.headers.contentType = ContentType.html;
        req.response.contentLength = body.length;
        try {
          req.response.write(body);
          await req.response.close();
        } catch (_) {
          // 客户端不读大响应直接断开，忽略服务端写失败。
        }
      });
      final res = await fetchXiachufangRecipe(
        Uri.parse('http://127.0.0.1:${server.port}/recipe/big/'),
      );
      expect(res.error, LinkFetchError.tooLarge);
      expect(res.html, isNull);
    });

    test('无 Content-Length 的流式大响应也在超过上限时中止', () async {
      final server = await startServer((req) async {
        req.response.headers.contentType = ContentType.html;
        req.response.add(List<int>.filled(kMaxLinkHtmlBytes + 1, 0x61));
        try {
          await req.response.close();
        } catch (_) {
          // 客户端提前中止，忽略服务端写失败。
        }
      });
      final res = await fetchXiachufangRecipe(
        Uri.parse('http://127.0.0.1:${server.port}/recipe/stream-big/'),
      );
      expect(res.error, LinkFetchError.tooLarge);
      expect(res.html, isNull);
    });
  });

  group('N3 图片下载主机白名单', () {
    test('允许六家站点/CDN 的图片地址', () {
      for (final url in [
        'https://i2.chuimg.com/a.jpg',
        'https://i1.chuimg.com/a.jpg?imageView2/1/w/1280/h/960',
        'http://st-cn.meishi.cc/r/102/131/a.jpg',
        'https://cp1.douguo.com/upload/caiku/a.jpg',
        'https://cdn.sanity.io/images/0ue7ztht/production/a.jpg',
        'https://www.daydaycook.com/img/a.jpg',
        'https://sns-webpic-qc.xhscdn.com/note/a.jpg',
        'https://www.xiaohongshu.com/img/a.jpg',
      ]) {
        expect(isAllowedLinkImageUrl(url), isTrue, reason: url);
      }
    });

    test('拒绝环回、私网、链路本地与非站点主机', () {
      for (final url in [
        'http://127.0.0.1/a.jpg',
        'http://localhost/a.jpg',
        'http://192.168.1.10/a.jpg',
        'http://10.0.0.5/a.jpg',
        'http://169.254.169.254/latest/meta-data/',
        'http://[::1]/a.jpg',
        'https://evil.example.com/a.jpg',
        'https://i2.chuimg.com.evil.com/a.jpg',
        'https://chuimg.com.evil.com/a.jpg',
        'ftp://i2.chuimg.com/a.jpg',
        'https://i2.chuimg.com:8443/a.jpg',
        'https://user:pass@i2.chuimg.com/a.jpg',
      ]) {
        expect(isAllowedLinkImageUrl(url), isFalse, reason: url);
      }
    });

    test('非白名单地址在发起请求前就返回 null', () async {
      final client = _FakeHttpClient(
        (uri) => _FakeResponse.redirect('http://example.com/never.jpg'),
      );
      final bytes = await downloadLinkImage(
        'http://127.0.0.1:8080/secret.jpg',
        client: client,
      );
      expect(bytes, isNull);
      expect(client.requested, isEmpty);
    });

    test('白名单主机重定向到内网/非白名单主机时拦截，不再发第二跳', () async {
      final client = _FakeHttpClient(
        (uri) => _FakeResponse.redirect('http://127.0.0.1:8080/secret.jpg'),
      );
      final bytes = await downloadLinkImage(
        'https://i2.chuimg.com/a.jpg',
        client: client,
      );
      expect(bytes, isNull);
      expect(client.requested, hasLength(1));
      expect(client.requested.single.host, 'i2.chuimg.com');
    });

    test('白名单主机正常图片仍能下载并通过魔数校验', () async {
      final jpeg = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
      ]);
      final client = _FakeHttpClient((uri) => _FakeResponse.image(jpeg));
      final bytes = await downloadLinkImage(
        'https://i2.chuimg.com/a.jpg',
        client: client,
      );
      expect(bytes, isNotNull);
      expect(bytes!.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
      expect(client.requested, hasLength(1));
    });
  });

  group('N4 WebView 导航域名白名单', () {
    test('小红书导入页允许短链与笔记/登录页', () {
      for (final url in [
        'https://xhslink.com/a/abc',
        'https://xhslink.cn/a/abc',
        'https://www.xiaohongshu.com/explore/abc',
        'https://www.xiaohongshu.com/discovery/item/abc?xsec_token=1',
        'https://www.xiaohongshu.com/website-login?redirect=1',
        'https://accounts.xiaohongshu.com/login',
      ]) {
        expect(isAllowedXiaohongshuWebUrl(url), isTrue, reason: url);
      }
    });

    test('小红书导入页拦截外部站点、脚本与内网地址', () {
      for (final url in [
        'https://evil.example.com/',
        'https://xiaohongshu.com.evil.com/',
        'https://www.xiaohongshu.com:8443/',
        'http://127.0.0.1/',
        'http://192.168.1.2/',
        'javascript:alert(1)',
        'intent://open/#Intent;scheme=app;end',
        'file:///etc/passwd',
      ]) {
        expect(isAllowedXiaohongshuWebUrl(url), isFalse, reason: url);
      }
    });

    test('菜谱验证页允许五家菜谱站点，拦截外部站点与非 http(s)', () {
      for (final url in [
        'https://m.xiachufang.com/recipe/1/',
        'https://m.xiachufang.com/humancheck_captcha?redirect=1',
        'https://lanfanapp.com/recipe/1/',
        'https://m.douguo.com/cookbook/1.html',
        'http://m.meishi.cc/html5/zuofa/a_1.html',
        'https://www.daydaycook.com/zh-Hans/recipe/abc',
      ]) {
        expect(isAllowedRecipeWebUrl(url), isTrue, reason: url);
      }
      for (final url in [
        'https://evil.example.com/',
        'https://m.xiachufang.com.evil.com/',
        'http://127.0.0.1:8080/',
        'javascript:alert(1)',
        'data:text/html,<script>alert(1)</script>',
      ]) {
        expect(isAllowedRecipeWebUrl(url), isFalse, reason: url);
      }
    });
  });
}

class _FakeHeaders implements HttpHeaders {
  final Map<String, String> _values = {};
  @override
  ContentType? contentType;

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = value.toString();
  }

  @override
  String? value(String name) => _values[name.toLowerCase()];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse({
    required this.statusCode,
    required this.headers,
    this._body = const [],
  });

  @override
  final int statusCode;
  @override
  final HttpHeaders headers;
  final List<int> _body;

  factory _FakeResponse.redirect(String location) {
    final headers = _FakeHeaders()..set(HttpHeaders.locationHeader, location);
    return _FakeResponse(statusCode: 302, headers: headers);
  }

  factory _FakeResponse.image(List<int> bytes) {
    final headers = _FakeHeaders()..contentType = ContentType('image', 'jpeg');
    return _FakeResponse(statusCode: 200, headers: headers, body: bytes);
  }

  @override
  int get contentLength => _body.length;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = Stream<List<int>>.fromIterable(<List<int>>[
      if (_body.isNotEmpty) _body,
    ]);
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this.uri, this._onClose);

  @override
  final Uri uri;
  final HttpClientResponse Function() _onClose;

  @override
  final HttpHeaders headers = _FakeHeaders();

  @override
  bool followRedirects = true;

  @override
  Future<HttpClientResponse> close() async => _onClose();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this._handler);

  final HttpClientResponse Function(Uri uri) _handler;
  final List<Uri> requested = [];

  @override
  Duration? connectionTimeout;

  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requested.add(url);
    return _FakeRequest(url, () => _handler(url));
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
