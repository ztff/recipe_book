import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// 局域网里两台设备互相找对方、递一道菜谱。
///
/// 发现：一台在固定端口上广播一个小包，另一台收到就单播回「我的 HTTP 端口 + 名字」。
/// 传输：接收端开一个随机端口的 HTTP 服务，发送端 POST 一份 JSON（图片在里面）。
/// 全在局域网内，不经过任何服务器。

/// 发现用的固定 UDP 端口。
const int kLanDiscoverPort = 45455;

/// 广播包内容。带版本号，以后改了协议老版本会直接忽略。
const String kLanMagic = 'RECIPE_BOOK_V1';

class FoundDevice {
  const FoundDevice({required this.name, required this.host, required this.port});

  final String name;
  final String host;
  final int port;

  String get label => name.isEmpty ? host : name;
}

/// 本机设备名：安卓取机型（Build.MODEL），桌面取主机名。
Future<String> detectDeviceName() async {
  if (Platform.isAndroid) {
    try {
      final m = await const MethodChannel('yg/device').invokeMethod<String>('model');
      if (m != null && m.trim().isNotEmpty) return m.trim();
    } catch (_) {}
  }
  try {
    final h = Platform.localHostname;
    if (h.isNotEmpty && h != 'localhost') return h;
  } catch (_) {}
  return '我的设备';
}

/// 找附近开着接收的设备。最多等 [rounds] × [gap]。
Future<List<FoundDevice>> discoverDevices({
  int rounds = 3,
  Duration gap = const Duration(milliseconds: 400),
}) async {
  final out = <String, FoundDevice>{};
  RawDatagramSocket? socket;
  StreamSubscription<RawSocketEvent>? sub;
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    sub = socket.listen((e) {
      if (e != RawSocketEvent.read) return;
      final dg = socket!.receive();
      if (dg == null) return;
      // OK|端口|名字（名字里可能有 |
      final parts = utf8.decode(dg.data, allowMalformed: true).split('|');
      if (parts.length < 3 || parts[0] != 'OK') return;
      final port = int.tryParse(parts[1]);
      if (port == null || port <= 0) return;
      final name = parts.sublist(2).join('|').trim();
      out[dg.address.address + ':' + port.toString()] =
          FoundDevice(name: name, host: dg.address.address, port: port);
    });
    final payload = utf8.encode(kLanMagic);
    final targets = await _broadcastTargets();
    for (var i = 0; i < rounds; i++) {
      for (final t in targets) {
        try {
          socket.send(payload, t, kLanDiscoverPort);
        } catch (_) {}
      }
      await Future<void>.delayed(gap);
      if (out.isNotEmpty) break;
    }
  } catch (_) {
    // 没有网络、被系统禁了广播，都当作「没找到」
  } finally {
    await sub?.cancel();
    socket?.close();
  }
  final list = out.values.toList()..sort((a, b) => a.label.compareTo(b.label));
  return list;
}

/// 受限广播 255.255.255.255 在部分路由/安卓上发不出去，
/// 再按 /24 补一份各网卡子网的广播地址。
Future<List<InternetAddress>> _broadcastTargets() async {
  final out = <String, InternetAddress>{
    '255.255.255.255': InternetAddress('255.255.255.255'),
  };
  try {
    for (final ni in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    )) {
      for (final a in ni.addresses) {
        final parts = a.address.split('.');
        if (parts.length != 4) continue;
        final b = parts.sublist(0, 3).join('.') + '.255';
        out[b] = InternetAddress(b);
      }
    }
  } catch (_) {}
  return out.values.toList();
}

/// 把一份菜谱 JSON 发给对方，失败抛异常（消息里带对方给的原因）。
Future<void> sendRecipeTo(FoundDevice device, Map<String, dynamic> payload) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final uri = Uri.parse('http://' + device.host + ':' + device.port.toString() + '/recipe');
    final req = await client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    final bytes = utf8.encode(jsonEncode(payload));
    req.contentLength = bytes.length;
    req.add(bytes);
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {}
    if (res.statusCode != 200 || body == null || body['ok'] != true) {
      final why = (body?['error'] as String?) ?? ('HTTP ' + res.statusCode.toString());
      throw Exception(why);
    }
  } finally {
    client.close(force: true);
  }
}

/// 接收端：HTTP 收菜谱 + UDP 回「我在」。
class LanReceiver {
  LanReceiver._();

  static final LanReceiver instance = LanReceiver._();

  HttpServer? _http;
  RawDatagramSocket? _udp;
  String deviceName = '';
  bool _starting = false;

  /// 收到并落库后调用，参数是最终存下来的菜名（重名时带了后缀）。
  void Function(String name)? onArrived;

  /// 把收到的 JSON 存进库，由外层注入（这里不碰数据库）。
  Future<({int id, String name})> Function(Map<String, dynamic> json)? save;

  bool get running => _http != null;
  int? get port => _http?.port;

  /// 按设置开或关。已开着就不再重复创建。
  Future<void> sync(bool enabled) async {
    if (!enabled) {
      await stop();
      return;
    }
    await start();
  }

  /// [forceLoopback] 只给自动化测试用：绑 127.0.0.1、不开 UDP，也不想让
  /// 系统防火墙弹窗。
  Future<void> start({bool forceLoopback = false}) async {
    if (_http != null || _starting) return;
    // 单元测试里不起真服务：绑定端口在测试环境没有意义，还会互相抢端口
    if (!forceLoopback && Platform.environment['FLUTTER_TEST'] == 'true') return;
    _starting = true;
    try {
      deviceName = await detectDeviceName();
      final http = await HttpServer.bind(
        forceLoopback ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
        0,
      );
      _http = http;
      http.listen(_handle, onError: (_) {});
      if (forceLoopback) return;
      try {
        final udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          kLanDiscoverPort,
          reuseAddress: true,
        );
        udp.broadcastEnabled = true;
        udp.listen((e) {
          if (e != RawSocketEvent.read) return;
          final dg = udp.receive();
          if (dg == null) return;
          if (utf8.decode(dg.data, allowMalformed: true).trim() != kLanMagic) return;
          final reply = utf8.encode('OK|' + http.port.toString() + '|' + deviceName);
          try {
            udp.send(reply, dg.address, dg.port);
          } catch (_) {}
        });
        _udp = udp;
      } catch (_) {
        // 45455 被占用（比如电脑上开了两份）：仍可收，只是别人找不到我
        _udp = null;
      }
    } catch (_) {
      _http = null;
    } finally {
      _starting = false;
    }
  }

  Future<void> stop() async {
    try {
      await _http?.close(force: true);
    } catch (_) {}
    _http = null;
    try {
      _udp?.close();
    } catch (_) {}
    _udp = null;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.method == 'GET' && req.uri.path == '/hello') {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'app': 'recipe_book', 'name': deviceName}));
        await res.close();
        return;
      }
      if (req.method == 'POST' && req.uri.path == '/recipe') {
        final bytes = await _readBody(req);
        if (bytes == null) {
          res.statusCode = 413;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'ok': false, 'error': '文件太大'}));
          await res.close();
          return;
        }
        final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        final save = this.save;
        if (save == null) throw StateError('接收还没准备好');
        final r = await save(map);
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'ok': true, 'id': r.id, 'name': r.name}));
        await res.close();
        try {
          onArrived?.call(r.name);
        } catch (_) {}
        return;
      }
      res.statusCode = 404;
      await res.close();
    } catch (e) {
      try {
        res.statusCode = 500;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'ok': false, 'error': e.toString()}));
        await res.close();
      } catch (_) {}
    }
  }

  /// 读请求体，超过 32MB 直接拒绝，避免一个坏包把内存吃光。
  Future<List<int>?> _readBody(HttpRequest req) async {
    const max = 32 * 1024 * 1024;
    final chunks = <int>[];
    await for (final c in req) {
      chunks.addAll(c);
      if (chunks.length > max) return null;
    }
    return chunks;
  }
}
