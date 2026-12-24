import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// 一条待确认的来菜谱。
///
/// 1.7.48 起接收不再「收到就存」：先把这条信息交给界面，用户点了接收才落库。
/// 里面只放「判断要不要收」需要的字段，不放整份 JSON —— 界面拿不到原始数据，
/// 也就不可能在确认阶段误写库。
class IncomingRecipe {
  const IncomingRecipe({
    required this.from,
    required this.name,
    required this.ingredientCount,
    required this.stepCount,
    required this.imageCount,
    required this.host,
  });

  /// 发送端设备名（对方没报名字时为空）。
  final String from;

  /// 菜名，可能是空串（坏包）。
  final String name;

  final int ingredientCount;
  final int stepCount;
  final int imageCount;

  /// 来源 IP，用于「同一台机器又发了一次」这类判断。
  final String host;

  String get label => from.isEmpty ? host : from;
}

/// 本机设备名缓存：发送时每次调用 MethodChannel 太浪费。
String? _selfName;

Future<String> selfDeviceName() async {
  final cached = _selfName;
  if (cached != null) return cached;
  final n = await detectDeviceName();
  _selfName = n;
  return n;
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
///
/// 请求头里会带本机设备名（URL 编码，避免中文塞不进 header），
/// 对方的确认弹窗要显示「谁发来的」。
Future<void> sendRecipeTo(FoundDevice device, Map<String, dynamic> payload) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final uri = Uri.parse('http://' + device.host + ':' + device.port.toString() + '/recipe');
    final req = await client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    req.headers.set('x-device-name', Uri.encodeComponent(await selfDeviceName()));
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

  /// 收到并落库后调用：菜名（重名时带了后缀）+ 这条请求的来源信息。
  void Function(String name, IncomingRecipe request)? onArrived;

  /// 落库**之前**的确认闸门：返回 true 才存。由界面注入（见 `app.dart`）。
  ///
  /// 没注入（App 还没起界面 / 测试里没设）一律当拒绝：宁可丢一条别人发来的菜谱，
  /// 也不能让同网段的设备绕过用户直接改数据。
  Future<bool> Function(IncomingRecipe request)? askAccept;

  /// 同一时刻只处理一条：并发写库会争用，也会让确认弹窗叠一屏。
  bool _busy = false;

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
      // 1.7.48：/hello 只报「这里是什么应用」，不再回机型名。
      // 设备名属于弱指纹，没必要让同网段随便谁都能读。
      if (req.method == 'GET' && req.uri.path == '/hello') {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'app': 'recipe_book'}));
        await res.close();
        return;
      }
      if (req.method == 'POST' && req.uri.path == '/recipe') {
        if (_busy) {
          await _reply(res, 429, {'ok': false, 'error': '对方正在接收另一条，稍后再试'});
          return;
        }
        // 1.9.151：检查后立刻占位，再读请求体。原来 _busy 在 await _readBody
        // 之后才置 true，两个并发 POST 可以同时通过上面的检查。
        _busy = true;
        try {
          final bytes = await _readBody(req);
          if (bytes == null) {
            await _reply(res, 413, {'ok': false, 'error': '文件太大（上限 8MB）'});
            return;
          }
          final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          final save = this.save;
          if (save == null) throw StateError('接收还没准备好');

          // 用户确认。没有界面可问、超时、用户点了拒绝，都算不收。
          final req0 = _describe(map, req);
          final ask = askAccept;
          var accepted = false;
          if (ask != null) {
            try {
              accepted = await ask(req0).timeout(const Duration(seconds: 30));
            } catch (_) {
              accepted = false;
            }
          }
          if (!accepted) {
            await _reply(res, 403, {'ok': false, 'error': '对方没有接收这道菜'});
            return;
          }

          final r = await save(map);
          await _reply(res, 200, {'ok': true, 'id': r.id, 'name': r.name});
          try {
            onArrived?.call(r.name, req0);
          } catch (_) {}
          return;
        } finally {
          _busy = false;
        }
      }
      await _reply(res, 404, {'ok': false, 'error': '不认识这个地址'});
    } catch (e) {
      try {
        await _reply(res, 500, {'ok': false, 'error': e.toString()});
      } catch (_) {}
    }
  }

  Future<void> _reply(HttpResponse res, int code, Map<String, Object?> body) async {
    res.statusCode = code;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  /// 从原始 JSON 里挑出「要不要收」要看的几个数。坏包也不能在这里抛。
  IncomingRecipe _describe(Map<String, dynamic> json, HttpRequest req) {
    var ingredients = 0;
    var steps = 0;
    var images = 0;
    final rawIngs = json['ingredients'];
    if (rawIngs is List) ingredients = rawIngs.length;
    final rawSteps = json['steps'];
    if (rawSteps is List) {
      steps = rawSteps.length;
      for (final s in rawSteps) {
        if (s is Map && s['image'] is String && (s['image'] as String).isNotEmpty) {
          images++;
        }
      }
    }
    if (json['cover'] is String && (json['cover'] as String).isNotEmpty) images++;
    String from = '';
    final raw = req.headers.value('x-device-name');
    if (raw != null && raw.isNotEmpty) {
      try {
        from = Uri.decodeComponent(raw).trim();
      } catch (_) {
        from = raw;
      }
    }
    final name = (json['name'] as String?)?.trim() ?? '';
    return IncomingRecipe(
      from: from,
      name: name,
      ingredientCount: ingredients,
      stepCount: steps,
      imageCount: images,
      host: req.connectionInfo?.remoteAddress.address ?? '',
    );
  }

  /// 读请求体，超过 8MB 直接拒绝。
  ///
  /// 1.7.48 把上限从 32MB 收到 8MB：一份正常菜谱（含几张压过的图）远用不到，
  /// 而 32MB 会让「一次请求」就能把低端机的内存顶穿。
  ///
  /// 1.9.101：原来用 `List<int>` 累加，每来一块就 `addAll` 到末尾——一块
  /// 64KB 的 chunk 进来要搬一遍已有数据，8MB 的成品会被反复搬几百次。
  /// 换成 `BytesBuilder` 分块堆放，最后一次性拼成 `Uint8List`。
  Future<Uint8List?> _readBody(HttpRequest req) async {
    const max = 8 * 1024 * 1024;
    final buf = BytesBuilder(copy: false);
    var total = 0;
    await for (final c in req) {
      total += c.length;
      if (total > max) return null;
      buf.add(c);
    }
    return buf.takeBytes();
  }
}
