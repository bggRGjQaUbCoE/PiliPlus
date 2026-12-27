// 评论/动态推广关键词正则规则（移植自 BilibiliSponsorBlock/plugin，GPL-3.0）
// 来源：ota/sponsorRegex.json 与 src/utils/sponsorRegex.ts 的 matchSponsorRules。
// 判定：一条评论去重后的命中文本数 >= 阈值判为推广。

import 'dart:math' as math;

class SponsorRegexRule {
  final String id;
  final String name;
  final RegExp re;
  const SponsorRegexRule(this.id, this.name, this.re);
}

final List<SponsorRegexRule> kSponsorRegexRules = [
  SponsorRegexRule(
    'shoppingFestival',
    '购物节日',
    RegExp(
      r'618|11(?!1).11(?:日)?|双(?:11|十一|12|十二)|女神节|开学季|年货节',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'adLanguage',
    '恰饭暗示',
    RegExp(r'恰(?:个|了|到)?饭|金主|(他|它|她)(?:们)?家(?:的)?', caseSensitive: false),
  ),
  SponsorRegexRule(
    'coupon',
    '优惠券',
    RegExp(
      r'(?:评论区)?(?:领(?:取|张|到)?|抢|送|得|叠)(?:我的)?(?:神|优惠|红包|折扣|福利|无门槛|隐藏|秘密|专属|(?:超)?大(?:额)?|额外)+(?:券|卷|劵|q(?:uan)?)?(?:后|到手|价|使用|下单)?|(?:领|抢|得|送)(?:红包|优惠|券|福利)|(?:优惠|(?:券|卷|劵)后|到手|促销|活动|神)价',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'shoppingSite',
    '购物网站',
    RegExp(r'(?:淘宝|tb|京东|jd|狗东|拼多多|pdd|天猫|tmall)搜索', caseSensitive: false),
  ),
  SponsorRegexRule(
    'returnPolicy',
    '退换货承诺',
    RegExp(
      r'(?:随(便|时)|任意)(?:退|退货|换货)|(?:免费|无偿)(?:换(?:个)?新|替换|更换|试用)(?:商品|物品)?',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'purchaseLink',
    '购买链接',
    RegExp(
      r'(?:点(?:击)?|戳|来|我)评论区(?:置顶)?|(?:立即|蓝链|链接|🔗)(?:购买|下单)',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'guideScan',
    '引导扫码',
    RegExp(r'(?:vx|wx|微信|软件)扫码(?:领)?(?:优惠|红包|券)?', caseSensitive: false),
  ),
  SponsorRegexRule(
    'sameProduct',
    '同款',
    RegExp(
      r'(?:我的)?同款(?:[的]?(?:推荐|好物|商品|入手|购买|拥有|分享|安利)?)',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'misc',
    '杂项关键词',
    RegExp(
      r'满\d+|大促|促销|折扣|特价|秒杀|广告|推广|低至|热卖|抢购|新品|豪礼|赠品|密令',
      caseSensitive: false,
    ),
  ),
  SponsorRegexRule(
    'delivery',
    '外卖',
    RegExp(
      r'(?:饿了么|美(?:团|団)|百度外卖|蜂鸟|达达|UU跑腿|(?:淘宝)?闪购)|(?:点|订|送|吃)(?:外卖|餐)|外卖(?:节|服务|平台|app)',
      caseSensitive: false,
    ),
  ),
];

class SponsorRegexMatch {
  final String ruleId;
  final String ruleName;
  final String text;
  const SponsorRegexMatch(this.ruleId, this.ruleName, this.text);
}

const int _minMatchLength = 2;

/// 对一条评论执行全部规则，返回命中明细；
/// 去重后的命中文本数 >= 阈值判为推广（对齐 TS 版 Set 去重语义）。
List<SponsorRegexMatch> matchSponsorRules(
  String? text, {
  int minMatches = 1,
}) {
  if (text == null || text.isEmpty) return const [];
  // 命中文本去重：同一文本被多条规则或同一规则多个分支命中只计一次
  final hits = <String, SponsorRegexMatch>{};
  for (final rule in kSponsorRegexRules) {
    for (final m in rule.re.allMatches(text)) {
      final hit = m[0] ?? '';
      if (hit.length < _minMatchLength) continue;
      hits.putIfAbsent(hit, () => SponsorRegexMatch(rule.id, rule.name, hit));
    }
  }
  final limit = math.max(1, minMatches);
  return hits.length >= limit ? hits.values.toList() : const [];
}
