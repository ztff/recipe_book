import '../core/screenshot_guess.dart';
import 'db.dart';
import 'image_store.dart';

/// 把「这张封面是不是截图裁的」判一遍，写进 `recipes.cover_kind`（1.9.126）。
///
/// 为什么要落到库里：判据要读文件、解一张 64 宽的缩略图（`guessCoverPatchOfFile`）。
/// 列表一帧要 build 四张卡，把判定塞进渲染路径就是滚动掉帧；判完再切还会让卡片
/// "先糊一下再变成色卡"。所以只在后台判一次，渲染侧读一个字符串。
///
/// 什么时候跑：启动后台一次（`main._backgroundJobs`）、封面体检页扫完一次。
/// 判不出来（文件丢了、图解不出）一律记成 `photo`：宁可照旧铺图，也不要
/// 每次启动把同一张坏图反复解一遍。
///
/// [budget] 是单次上限。几百道菜的库一次扫完要好几秒，让它在两次启动之间分批，
/// 别把启动后的那几秒拿去解图——那几秒正赶上首页第一屏在滚。
///
/// 返回这次写进去几条。
Future<int> sweepCoverKinds(AppDb db, {int budget = 400}) async {
  final rows = db.queryCoverKindPending();
  var visited = 0;
  var written = 0;
  for (final r in rows) {
    if (visited >= budget) break;
    visited++;
    final path = r.imagePath;
    if (path == null || path.isEmpty) continue;

    bool shot;
    try {
      if (!imageExists(path)) {
        shot = false;
      } else {
        final judge = debugCoverKindJudge;
        if (judge != null) {
          final verdict = await judge(path);
          if (verdict == null) continue;
          shot = verdict;
        } else {
          final guess = await guessCoverPatchOfFile(imageFile(path));
          shot = guess?.likely ?? false;
        }
      }
    } catch (_) {
      shot = false;
    }
    // 一条一条写、最后统一 ping：两百条各推一次流，首页会跟着重排两百次。
    db.setCoverKind(r.id, shot, ping: false);
    written++;
  }
  if (written > 0) db.ping();
  return written;
}

/// 测试钩子：替换真像素判定。传 null 返回表示"这次不写，留到下次"。
Future<bool?> Function(String path)? debugCoverKindJudge;
