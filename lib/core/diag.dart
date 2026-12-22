import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'paths.dart';

/// 1.9.130 诊断包专用：把运行过程写到文件，用来定位真机「导入后编辑页整页没反应」。
///
/// 正式包把 [kDiagBuild] 改回 false 即全部不生效（所有出口都判这个常量）。
///
/// 写两份：
/// - 外部私有目录 `Android/data/com.yg.recipe_book/files/diag.log`（adb 可直接 pull）；
/// - 内存里留最近 [kDiagTailMax] 行，设置页「诊断日志」里能看、能复制。
///
/// 另外起一个看门狗 isolate：主 isolate（跑界面的那个）每 250ms 摸一下心跳文件，
/// 看门狗每秒看一次；心跳停了 4 秒就写一行 `UI_STALL`。主 isolate 卡死时它自己
/// 不卡，所以能证明「是 Dart 界面线程卡了多久、从哪一秒开始」；卡住前的最后几行
/// 就是卡死发生的位置。
const bool kDiagBuild = true;

const int kDiagTailMax = 800;

File? _diagFile;
File? _hbFile;
bool _diagReady = false;
final List<String> _tail = <String>[];
int _lastFrameLogMs = 0;
int _frameNo = 0;
String _filePath = '';

/// 诊断日志所在路径（设置页展示用；没初始化成功为空串）。
String get diagFilePath => _filePath;

String _stamp() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  String three(int v) => v.toString().padLeft(3, '0');
  return two(n.hour) +
      ':' +
      two(n.minute) +
      ':' +
      two(n.second) +
      '.' +
      three(n.millisecond);
}

void _pushLine(String line) {
  _tail.add(line);
  if (_tail.length > kDiagTailMax) {
    _tail.removeRange(0, _tail.length - kDiagTailMax);
  }
  final f = _diagFile;
  if (f == null) return;
  try {
    f.writeAsStringSync(line + '\n', mode: FileMode.append, flush: true);
  } catch (_) {}
}

/// 记一行。任何地方都能调；未初始化时只进内存尾部。
void diag(String msg) {
  if (!kDiagBuild) return;
  _pushLine(_stamp() + '  ' + msg);
}

/// 设置页「诊断日志」展示用：最近若干行。
String diagTail() {
  if (!kDiagBuild) return '';
  final head = 'diag.log: ' + (_filePath.isEmpty ? '(未初始化)' : _filePath);
  return head + '\n' + _tail.join('\n');
}

void _touchHeartbeat() {
  final f = _hbFile;
  if (f == null) return;
  try {
    f.setLastModifiedSync(DateTime.now());
  } catch (_) {}
}

/// 看门狗：独立 isolate，只看心跳文件的 mtime。
/// 主 isolate 卡住 → 心跳不再刷新 → 这里每 5 秒写一行 UI_STALL；恢复后写 UI_RESUMED。
void _watchdogMain(String logPath) {
  final hb = File(logPath + '.hb');
  final log = File(logPath);
  var inStall = false;
  var lastStallLog = DateTime.fromMillisecondsSinceEpoch(0);
  var stallStart = '';
  while (true) {
    sleep(const Duration(milliseconds: 500));
    try {
      final now = DateTime.now();
      final m = hb.lastModifiedSync();
      final age = now.difference(m).inMilliseconds;
      if (age > 4000) {
        if (!inStall || now.difference(lastStallLog).inSeconds >= 5) {
          if (!inStall) {
            inStall = true;
            stallStart = m.toIso8601String();
          }
          lastStallLog = now;
          log.writeAsStringSync(
            now.toIso8601String() +
                '  [watchdog] UI_STALL age=' +
                age.toString() +
                'ms lastBeat=' +
                stallStart +
                '\n',
            mode: FileMode.append,
            flush: true,
          );
        }
      } else if (inStall) {
        inStall = false;
        log.writeAsStringSync(
          now.toIso8601String() +
              '  [watchdog] UI_RESUMED (stalled since ' +
              stallStart +
              ')\n',
          mode: FileMode.append,
          flush: true,
        );
      }
    } catch (_) {}
  }
}

/// 启动最早调用（main 里 ensureInitialized 之后）。
Future<void> diagInit() async {
  if (!kDiagBuild || _diagReady) return;
  _diagReady = true;
  try {
    File? f;
    try {
      final d = await getExternalStorageDirectory();
      if (d != null) {
        try {
          if (!d.existsSync()) d.createSync(recursive: true);
        } catch (_) {}
        f = File(p.join(d.path, 'diag.log'));
      }
    } catch (_) {}
    if (f == null) {
      try {
        f = File(p.join(appImageDir.parent.path, 'diag.log'));
      } catch (_) {}
    }
    final ff = f;
    if (ff != null) {
      try {
        if (ff.existsSync() && ff.lengthSync() > 512 * 1024) {
          ff.writeAsStringSync('', flush: true);
        }
      } catch (_) {}
      _diagFile = ff;
      _filePath = ff.path;
      _hbFile = File(ff.path + '.hb');
      try {
        _hbFile!.writeAsStringSync('0', flush: true);
      } catch (_) {}
    }
  } catch (_) {}

  // 未捕获错误：Flutter 框架异常（build/layout/paint 里抛的）和 Zone 外异步异常。
  final prevOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    String info = '';
    try {
      final parts = d.informationCollector?.call() ?? const <DiagnosticsNode>[];
      info = parts.take(4).map((n) => n.toString()).join(' | ');
    } catch (_) {}
    diag(
      'FLUTTER_ERROR: ' +
          d.exceptionAsString() +
          ' @ ' +
          info +
          '\n' +
          (d.stack?.toString().split('\n').take(8).join('\n') ?? ''),
    );
    prevOnError?.call(d);
  };
  PlatformDispatcher.instance.onError = (Object e, StackTrace st) {
    diag(
      'PLATFORM_ERROR: ' +
          e.toString() +
          '\n' +
          st.toString().split('\n').take(8).join('\n'),
    );
    return false;
  };

  // 帧：每出一帧摸一次心跳；只记间隔较大的帧（空闲后重新出帧）和慢帧。
  SchedulerBinding.instance.addPersistentFrameCallback((Duration ts) {
    _touchHeartbeat();
    _frameNo++;
    final nowMs = ts.inMilliseconds;
    final gap = nowMs - _lastFrameLogMs;
    if (_lastFrameLogMs == 0 || gap > 500) {
      diag('frame#' + _frameNo.toString() + ' gap=' + gap.toString() + 'ms');
    }
    _lastFrameLogMs = nowMs;
  });
  SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> list) {
    _touchHeartbeat();
    for (final t in list) {
      final b = t.buildDuration.inMilliseconds;
      final r = t.rasterDuration.inMilliseconds;
      if (b > 300 || r > 300) {
        diag(
          'SLOW_FRAME build=' +
              b.toString() +
              'ms raster=' +
              r.toString() +
              'ms',
        );
      }
    }
  });

  // 心跳：Timer 排在事件循环里；事件循环一卡住它就不跑了。
  Timer.periodic(const Duration(milliseconds: 250), (_) => _touchHeartbeat());

  if (_filePath.isNotEmpty) {
    try {
      await Isolate.spawn(_watchdogMain, _filePath);
    } catch (e) {
      diag('diag.watchdog spawn failed: ' + e.toString());
    }
  }
  diag('diag.ready path=' + _filePath);
}