/// 链接导入边界：限制页面大小、图片下载主机与内置 WebView 主框架导航。
///
/// 页面 HTML 与图片 URL 都来自第三方站点，不能直接信任：这里集中维护
/// 允许的站点/CDN 域名，抓取层与 WebView 导航层共用，测试也直接覆盖这些
/// 纯函数规则。
library;

/// 菜谱页 HTML 响应体上限：单页超过 4MB 直接放弃，避免异常大页面占满内存。
const int kMaxLinkHtmlBytes = 4 * 1024 * 1024;

/// 单张图片上限：超过 12MB 视为不对劲（错误页/被劫持），直接放弃。
const int kMaxLinkImageBytes = 12 * 1024 * 1024;

/// 允许下载菜谱图片的站点及 CDN 域名后缀（精确匹配该域名或其子域名）。
///
/// - 下厨房 / 懒饭：`chuimg.com`（图片 CDN），站点域名兜底直链
/// - 豆果：`douguo.com`（`cp1.douguo.com`、`i1.douguo.com` 等）
/// - 美食杰：`meishi.cc` / `meishij.net`（`st-cn.meishi.cc`
///   `st-cn.meishij.net` 等，部分图片固定走 HTTP）
/// - 日日煮：`cdn.sanity.io`（Next.js `/_next/image` 解包后的原图），
///   `daydaycook.com` 兜底
/// - 小红书：`xhscdn.com`（`sns-webpic-qc.xhscdn.com` 等），
///   `xiaohongshu.com` 兜底
const List<String> kLinkImageHostSuffixes = [
  'chuimg.com',
  'xiachufang.com',
  'lanfanapp.com',
  'douguo.com',
  'meishi.cc',
  'meishij.net',
  'daydaycook.com',
  'cdn.sanity.io',
  'xiaohongshu.com',
  'xhscdn.com',
];

/// 小红书 WebView 主框架允许的域名：短链跳转与笔记/登录/验证页。
const List<String> kXiaohongshuWebHostSuffixes = [
  'xhslink.com',
  'xhslink.cn',
  'xiaohongshu.com',
];

/// 菜谱人机验证 WebView 允许的菜谱站点域名。
const List<String> kRecipeWebHostSuffixes = [
  'xiachufang.com',
  'lanfanapp.com',
  'douguo.com',
  'meishi.cc',
  'meishij.net',
  'daydaycook.com',
];

bool _matchesHostSuffix(String host, String suffix) {
  final h = host.toLowerCase();
  return h == suffix || h.endsWith('.$suffix');
}

bool _isAllowedHttpUri(Uri uri, Iterable<String> suffixes) {
  if (!uri.isScheme('http') && !uri.isScheme('https')) return false;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
  // CDN 只用标准端口；非常规端口不可能是正常图片/菜谱页。
  if (uri.hasPort) {
    final expected = uri.isScheme('https') ? 443 : 80;
    if (uri.port != expected) return false;
  }
  final host = uri.host.toLowerCase();
  for (final suffix in suffixes) {
    if (_matchesHostSuffix(host, suffix)) return true;
  }
  return false;
}

/// 图片 URL 是否允许下载：仅 http/https、标准端口、且命中站点/CDN 白名单。
bool isAllowedLinkImageUri(Uri uri) =>
    _isAllowedHttpUri(uri, kLinkImageHostSuffixes);

/// 字符串形式的图片 URL 是否允许下载。
bool isAllowedLinkImageUrl(String raw) {
  final uri = Uri.tryParse(raw);
  return uri != null && isAllowedLinkImageUri(uri);
}

/// 小红书导入 WebView 的主框架导航是否允许。
bool isAllowedXiaohongshuWebUrl(String raw) {
  final uri = Uri.tryParse(raw);
  return uri != null && _isAllowedHttpUri(uri, kXiaohongshuWebHostSuffixes);
}

/// 菜谱人机验证 WebView 的主框架导航是否允许。
bool isAllowedRecipeWebUrl(String raw) {
  final uri = Uri.tryParse(raw);
  return uri != null && _isAllowedHttpUri(uri, kRecipeWebHostSuffixes);
}
