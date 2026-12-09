import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/db_holder.dart';
import '../data/ocr_raw_store.dart';
import 'ocr.dart';
import 'screenshot_parser.dart';

/// 压测批量入口。
///
/// 走 UI 点「从图片识别菜谱」一轮要 dump 二十来次界面，一次两秒多，
/// 单张百秒里六成耗在等界面。这条路只在测试包里生效，直接把图片喂给
/// [recognizeLayout]，跳掉选图器、复核页、编辑页，单张只剩下识别时间。
///
/// 约定：应用外部目录（`/sdcard/Android/data/<包名>/files`）下存在
/// `ocr_bench/queue.txt` 时，main 在起界面之前就把它读走，逐行跑完、
/// 结果写到同目录 `result.json`，最后落一个 `done.txt` 再退出。
/// 队列不存在时返回 false，正式流程一点不受影响。
///
/// 正式包永不触发：包名不是测试包就立刻返回。
const String kBenchPackage = 'com.yg.recipe_book.test';

/// 单张结果。
Future<Map<String, Object?>> _runOne(String path, int index) async {
  final file = File(path);
  final out = <String, Object?>{'index': index, 'image': p.basename(path)};
  final sw = Stopwatch()..start();

  if (!file.existsSync()) {
    sw.stop();
    return {...out, 'ok': false, 'error': 'file not found', 'seconds': _secs(sw)};
  }

  debugLog('ocr bench start: ' + path);
  final layout = await recognizeLayout(file);
  sw.stop();
  if (layout == null) {
    return {...out, 'ok': false, 'error': 'layout null', 'seconds': _secs(sw)};
  }

  // 和生产路径完全一致：同一套数据库规则，改过分组/单位立刻反映进来。
  final parsed = parseScreenRecipe(layout, rules: appDb.ingredientRuleSet());
  // 原始行照常留档，出问题时跟线上看到的是同一份数据。
  await OcrRawStore.save(layout, sourceImage: path, recipeName: parsed.name);

  debugLog('ocr bench done: ' +
      p.basename(path) +
      ' ' +
      _secs(sw).toString() +
      's lines=' +
      layout.lines.length.toString() +
      ' steps=' +
      parsed.steps.length.toString());
  return {
    ...out,
    'ok': true,
    'seconds': _secs(sw),
    'width': layout.width,
    'height': layout.height,
    'lineCount': layout.lines.length,
    'droppedCount': layout.droppedLines.length,
    'empty': parsed.isEmpty,
    'recipe': {
      'name': parsed.name,
      'nameConfident': parsed.nameConfident,
      'stepsFallback': parsed.stepsFallback,
      'description': parsed.description,
      'tips': parsed.tips,
      'coverRect': _rect(parsed.coverRect),
      'ingredients': [
        for (final i in parsed.ingredients)
          <String, Object?>{
            'group': i.group,
            'name': i.name,
            'qty': i.qty,
            'unit': i.unit,
            'low': i.low,
          },
      ],
      'steps': [
        for (final s in parsed.steps)
          <String, Object?>{
            'text': s.text,
            'low': s.low,
            'imageRect': _rect(s.imageRect),
          },
      ],
    },
  };
}

Map<String, Object?>? _rect(Rect? r) {
  if (r == null) return null;
  return {
    'left': r.left,
    'top': r.top,
    'width': r.width,
    'height': r.height,
  };
}

double _secs(Stopwatch sw) => sw.elapsedMilliseconds / 1000.0;

/// 测试包才走这条路。返回 true 表示已经接管启动流程（正常不会返回，
/// 跑完直接 exit）。
Future<bool> maybeRunOcrBench() async {
  if (!Platform.isAndroid) return false;

  Directory? base;
  try {
    final pkg = (await PackageInfo.fromPlatform()).packageName;
    if (pkg != kBenchPackage) return false;
    base = await getExternalStorageDirectory();
  } catch (_) {
    return false;
  }
  if (base == null) return false;

  final dir = Directory(p.join(base.path, 'ocr_bench'));
  final queue = File(p.join(dir.path, 'queue.txt'));
  if (!queue.existsSync()) return false;

  if (!dir.existsSync()) dir.createSync(recursive: true);
  final resultFile = File(p.join(dir.path, 'result.json'));
  final doneFile = File(p.join(dir.path, 'done.txt'));
  // 上一次的完成标记先清掉，脚本靠它判断这一轮跑完了没有。
  try {
    if (doneFile.existsSync()) doneFile.deleteSync();
  } catch (_) {}

  final paths = queue
      .readAsLinesSync()
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty && !e.startsWith('#'))
      .toList();

  debugLog('ocr bench queue: ' + paths.length.toString() + ' 张');
  final items = <Map<String, Object?>>[];
  final total = Stopwatch()..start();

  for (var i = 0; i < paths.length; i++) {
    final item = await _runOne(paths[i], i);
    items.add(item);
    // 每张存一次：脚本能看进度，中途崩了也知道跑到哪。
    _write(resultFile, {
      'running': true,
      'done': i + 1,
      'total': paths.length,
      'items': items,
    });
  }

  total.stop();
  final okCount = items.where((e) => e['ok'] == true).length;
  _write(resultFile, {
    'running': false,
    'done': items.length,
    'total': paths.length,
    'okCount': okCount,
    'totalSeconds': _secs(total),
    'items': items,
  });
  doneFile.writeAsStringSync(
    'ok=' +
        okCount.toString() +
        '/' +
        paths.length.toString() +
        ' seconds=' +
        _secs(total).toString() +
        '\n',
    flush: true,
  );
  debugLog('ocr bench finished: ' +
      okCount.toString() +
      '/' +
      paths.length.toString() +
      ' in ' +
      _secs(total).toString() +
      's');

  // 结果全落盘了，没有再回到界面的必要。force-stop 由脚本负责。
  exit(0);
}

void _write(File f, Map<String, Object?> data) {
  try {
    f.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
  } catch (_) {}
}

/// release 包里 debugPrint 照常进 logcat，压测脚本靠它看进度。
void debugLog(String msg) {
  // ignore: avoid_print
  print('ocr-bench: ' + msg);
}
