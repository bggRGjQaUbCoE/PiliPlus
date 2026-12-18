/// 关键词过滤正则的统一构建入口。
///
/// 历史缺陷：4 处过滤字段（分区/推荐/评论/动态）把用户设置项当正则裸编译，
/// 用户填 `[`、`(?<x`、`\` 等非法模式即抛 `FormatException`（设置页一改就崩，
/// 或启动即崩）。本文件收口：非法模式回退为字面量匹配，**绝不抛**。
library;

/// 判断用户输入的关键词串是否为合法正则。
///
/// 空串/全空白视为合法（语义 = 未启用过滤）。此函数与 [buildFilterRegExp]
/// 的判定完全一致，供测试与调用方做可判定性检查（选型：另导出谓词而非
/// 包装记录对象——所有调用点继续持有普通 `RegExp` 类型，不改字段签名）。
bool isFilterPatternValid(String raw) {
  if (raw.trim().isEmpty) return true;
  try {
    RegExp(raw, caseSensitive: false);
    return true;
  } on FormatException {
    return false;
  }
}

/// 构建过滤用正则；非法模式回退为按 `|` 切段的字面量匹配。
///
/// - `raw` 为空/全空白 ⇒ 返回 `RegExp('')`（`pattern.isEmpty` 语义不变，
///   各调用点的 `enableFilter = pattern.isNotEmpty` 判定照旧）。
/// - `raw` 能编译 ⇒ 与直接 `RegExp(raw, caseSensitive: caseSensitive)` 完全等价。
/// - `raw` 抛 `FormatException` ⇒ 回退字面量：按 `|` 切段、每段
///   [RegExp.escape]、空段丢弃后 `join('|')`。语义 = 「按用户写的字符去找」。
RegExp buildFilterRegExp(String raw, {bool caseSensitive = false}) {
  if (raw.trim().isEmpty) return RegExp('', caseSensitive: caseSensitive);
  try {
    return RegExp(raw, caseSensitive: caseSensitive);
  } on FormatException {
    final literal = raw
        .split('|')
        .where((part) => part.isNotEmpty)
        .map(RegExp.escape)
        .join('|');
    return RegExp(literal, caseSensitive: caseSensitive);
  }
}
