/// 一道菜算荤、素还是主食——随机挑菜靠它凑「至少一道肉、一道素」。
///
/// 判断顺序：菜名 → 用料 → 标签。菜名最准（「红烧排骨」一眼是荤），
/// 菜名看不出来再看用料（「蚂蚁上树」靠肉末）。三样都看不出来就记「其他」，
/// 不硬猜——猜错比不猜更烦人。
enum DishKind { meat, veg, staple, unknown }

String dishKindLabel(DishKind kind) => switch (kind) {
      DishKind.meat => '荤',
      DishKind.veg => '素',
      DishKind.staple => '主食',
      DishKind.unknown => '其他',
    };

/// 带肉字的调味料，先剔掉再判，不然「蚝油生菜」会被算成荤。
const List<String> _seasonings = [
  '蚝油', '鱼露', '鱼香', '鸡精', '鸡粉', '鸡汁', '猪油', '牛油', '虾皮', '肉汤',
];

/// 看着像荤、其实不是的名字，先换掉再判。
const List<List<String>> _aliases = [
  ['鸡毛菜', '菜'],
  ['牛油果', '菜'],
  ['鱼腥草', '菜'],
  ['鸡蛋', '蛋'],
  ['鸭蛋', '蛋'],
  ['鹅蛋', '蛋'],
  ['皮蛋', '蛋'],
  ['咸蛋', '蛋'],
  ['鹌鹑蛋', '蛋'],
];

const List<String> _meatWords = [
  '猪', '牛', '羊', '鸡', '鸭', '鹅', '鱼', '虾', '蟹', '贝', '排骨', '五花',
  '肉', '翅', '腿', '里脊', '牛腩', '培根', '香肠', '火腿', '肉丸', '丸子',
  '鱿鱼', '蛤', '螺', '生蚝', '腊肠', '腊肉', '午餐肉', '肥肠', '猪蹄',
  '毛肚', '牛肚', '鸭血', '鸡胸', '三文鱼', '鳕鱼', '带鱼', '黄鱼',
  '龙利鱼', '巴沙鱼', '虾仁', '鱼片', '鱼头', '肉末', '肉丝', '肉片',
];

const List<String> _stapleWords = [
  '米饭', '炒饭', '盖饭', '煲仔饭', '饭', '粥', '面条', '拌面', '炒面', '汤面',
  '焖面', '拉面', '意面', '挂面', '乌冬', '面', '馒头', '花卷', '饺', '包子',
  '馄饨', '烧麦', '吐司', '面包', '披萨', '年糕', '汤圆', '粽', '饼', '馍',
  '油条', '粉丝', '米粉', '河粉', '粉条',
];

const List<String> _vegWords = [
  '菜', '瓜', '茄', '椒', '豆', '菌', '菇', '笋', '藕', '萝卜', '土豆', '山药',
  '南瓜', '西兰花', '菠菜', '番茄', '西红柿', '洋葱', '黄瓜', '木耳', '银耳',
  '海带', '紫菜', '玉米', '豌豆', '毛豆', '四季豆', '豇豆', '秋葵', '苦瓜',
  '冬瓜', '丝瓜', '芦笋', '芥兰', '油麦', '空心菜', '卷心菜', '包菜', '花菜',
  '菜花', '蘑菇', '香菇', '平菇', '金针菇', '杏鲍菇', '茶树菇', '香椿',
  '荠菜', '茼蒿', '豆苗', '荷兰豆', '芹菜', '韭菜', '香菜', '生菜', '白菜',
  '青菜', '芥菜', '莴笋', '魔芋', '马蹄', '莲子', '百合', '芋头', '红薯',
  '紫薯', '板栗', '豆腐', '豆干', '豆皮', '腐竹', '豆芽', '千张', '蛋',
];

/// 把名字洗一遍：换掉「鸡毛菜」这类误判词，剔掉带肉字的调味料。
String _clean(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return s;
  for (final a in _aliases) {
    s = s.replaceAll(a[0], a[1]);
  }
  for (final w in _seasonings) {
    s = s.replaceAll(w, '');
  }
  return s;
}

DishKind _kindOfText(String text) {
  if (text.isEmpty) return DishKind.unknown;
  for (final w in _meatWords) {
    if (text.contains(w)) return DishKind.meat;
  }
  for (final w in _stapleWords) {
    if (text.contains(w)) return DishKind.staple;
  }
  for (final w in _vegWords) {
    if (text.contains(w)) return DishKind.veg;
  }
  return DishKind.unknown;
}

/// 判一道菜是荤是素。用料只看名字，不看数量。
DishKind classifyDish({
  required String name,
  List<String> ingredients = const [],
  List<String> tags = const [],
}) {
  final byName = _kindOfText(_clean(name));
  if (byName != DishKind.unknown) return byName;

  var meat = false;
  var staple = false;
  var veg = false;
  for (final raw in ingredients) {
    switch (_kindOfText(_clean(raw))) {
      case DishKind.meat:
        meat = true;
      case DishKind.staple:
        staple = true;
      case DishKind.veg:
        veg = true;
      case DishKind.unknown:
        break;
    }
  }
  if (meat) return DishKind.meat;
  if (staple) return DishKind.staple;
  if (veg) return DishKind.veg;

  for (final t in tags) {
    if (t.contains('荤')) return DishKind.meat;
    if (t.contains('素')) return DishKind.veg;
    if (t.contains('主食')) return DishKind.staple;
  }
  return DishKind.unknown;
}
