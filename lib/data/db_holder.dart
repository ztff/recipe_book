import 'db.dart';

/// 进程级数据库实例的存放点。
///
/// 1.7.50 起从 `main.dart` 搬到这里。以前 core / features 为了拿 `appDb`
/// 都得 `import '../../main.dart'`，形成 `main → app → features → core → main`
/// 的环：`main.dart` 里既有 UI 入口又有全局状态，测试只能靠这个环注入数据。
/// 现在数据库有自己的家，`main.dart` 只负责往里塞实例。
AppDb? _instance;

/// 全局数据库。没初始化就抛（和以前 `late final` 的行为一致）。
AppDb get appDb {
  final db = _instance;
  if (db == null) {
    throw StateError('数据库还没初始化：启动流程要先设置 appDb');
  }
  return db;
}

set appDb(AppDb value) => _instance = value;

/// 有没有初始化过。给「启动失败也要能画界面」这类分支用。
bool get hasAppDb => _instance != null;
