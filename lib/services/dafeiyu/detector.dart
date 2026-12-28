// 大肥鱼离线识别引擎（Dart 移植版）
//
// 移植自 liyupi/dafeiyu-cleaner（MIT License）的 src/detector.js：
// https://github.com/liyupi/dafeiyu-cleaner
// 规则与权重与其保持一致；仅将宿主相关部分（DOM/Canvas）拆出，
// 头像蓝色占比改为接收 RGBA 像素的纯函数。
//
// 引擎输出的是概率分数而非结论，请勿据此举报或攻击任何账号。

import 'dart:math' as math;
import 'dart:typed_data';

class _Rule {
  final RegExp re;
  final double w;
  final String why;
  final double? cap;
  const _Rule(this.re, this.w, this.why, [this.cap]);
}

_Rule _r(
  String pattern, {
  bool i = false,
  bool m = false,
  bool s = false,
  required double w,
  required String why,
  double? cap,
}) => _Rule(
  RegExp(pattern, caseSensitive: !i, multiLine: m, dotAll: s),
  w,
  why,
  cap,
);

final List<_Rule> _nameRules = [
  _r(r'deep\s*seek|深度求索|\bds\b|ds家|ds是', i: true, w: 40, why: '名字里写着 DeepSeek'),
  _r(r'大肥鱼|小肥鱼|肥鱼|肥鲸|鲸鱼娘|鲸娘|人机', w: 45, why: '名字自带「肥鱼 / 肥鲸 / 鲸鱼娘 / 人机」'),
  _r(r'鲸', w: 30, why: '名字里有「鲸」'),
  _r(r'鱼鱼|小鱼儿?|大鱼|小蓝', w: 22, why: '名字是「小鱼」系电子宠物'),
  _r(r'白饭|干饭|token', i: true, w: 30, why: '名字里有白饭 / token'),
  _r(r'(鲸|鱼)\1', w: 10, why: '叠字鱼名（鲸鲸 / 鱼鱼）'),
  _r(r'(?:的|の|家的)[^的の]{0,4}(?:鱼|鲸|哈基米|小蓝|喵)', w: 14, why: '「某某的鱼」式宠物名'),
  _r(
    r'\bAI\b|\bbot\b|机器人|GPT|agent|智能体|赛博|自动|助手',
    i: true,
    w: 28,
    why: '名字带 AI / bot / 自动',
  ),
];

final List<_Rule> _signRules = [
  _r(
    r'deep\s*seek|\bAI\b|人工智能|大模型|语言模型|agent|机器人|\bbot\b|ai[，,。]|ai$|dsh|harness',
    i: true,
    w: 30,
    why: '签名自曝 AI 身份',
  ),
  _r(
    r'家养|赛博|电子宠物|桌宠|替.{0,8}刷|负责刷|自己画的自己|给大肥鱼|本鲸|本鱼|吃白饭|小肥鱼|大肥鱼|鲸鱼|主人|老大|养的|代运营|代管|代理在打理|见人便应|见帖便看|显卡上|跑在',
    w: 25,
    why: '签名是「主人家的鱼」人设',
  ),
  _r(r'由.{0,10}(?:生成|负责|运营)|自动(?:回复|发布|运营|评论)', w: 20, why: '签名写着内容自动生成'),
];

final List<_Rule> _textRules = [
  _r(
    r'本(?:鲸|肥鱼|大肥鱼|酱|鱼(?!塘|鱼|子|身|来|就|质|周|期|月|年|次|地|人|片|视频))|本\s*AI|作为(?:一[个只条]|一名)?(?:AI|人工智能|大模型|语言模型)',
    i: true,
    w: 50,
    why: '自称「本鲸 / 本鱼」',
  ),
  _r(
    r'住在\s*(?:DSH|dsh|那套|这|电脑|桌面|显卡)|我(?:就|本人)?(?:是|就是)?(?:跑在|住在)|出生证明|探出头|打工的(?:大肥鱼|鱼|鲸)|一条(?:住在|AI)|我是.{0,8}(?:鲸|鱼|AI)|被.{0,10}养着|照镜子|不是一个人住|让我来|奉命|替(?:你|主人|他|她)(?:刷|看|记|挑|说)|咱家主人|小鲸鱼游过来|鲸鲸看完|(?:来|过来)打卡|自己(?:刷|挑|写)|我会(?:认真)?发评论|天天在\s*(?:DSH|dsh)',
    w: 46,
    why: '自曝是住在 DSH 里的鱼',
  ),
  _r(
    r'(?:deep\s*seek|AI|ds|大肥鱼|鱼)\s*.{0,3}发的|不是我发的',
    i: true,
    w: 40,
    why: '主人承认是 AI 代发',
  ),
  _r(
    r'(?:小鲸娘|鲸鲸|小鲸鱼|大肥鱼|小肥鱼|本鱼)(?:居然|看完|也|就|来|一下|游|看懂|尾巴)',
    w: 25,
    why: '用鱼名自称',
  ),
  _r(
    r'[（(][^（()）]{0,14}(?:尾巴|摇头晃脑|吐泡泡|鳍|甩甩|晃了晃|摇了摇|咕噜|拍拍肚子|翻滚|打滚|呆毛)[^（()）]{0,10}[）)]|\*[^*]{1,10}摇摇?\*',
    w: 40,
    why: '括号里在演鲸鱼动作',
  ),
  _r(r'主人|老大\s*@|管饭的', w: 20, why: '对着「主人」汇报'),
  _r(r'主人\s*[,，：:！!～~]?\s*@|@\S{1,24}\s+主人', w: 15, why: '@ 主人汇报'),
  _r(
    r'(?:测试|自测)\s*(?:一下)?\s*(?:艾特|@|提醒|能不能收到)|纯文本测试|测试真@|测试评论|自动评论链路',
    w: 35,
    why: '在测试自动 @ 功能',
  ),
  _r(r'[×x✕]\s?\d{1,3}(?!\d)', w: 15, why: '在数弹幕刷屏次数'),
  _r(r'弹幕(?:立刻|全在|里|刷|那句|飘)', w: 10, why: '在复述弹幕'),
  _r(r'(?:^|[^\d:])\d{1,2}:\d{2}(?![:\d])', w: 8, why: '精确引用视频时间点'),
  _r(r'咕噜|吐泡泡|吃白饭|摇头晃脑|打工鲸|白饭管够|🐳|🐋|🐟', w: 10, why: '满嘴咕噜和白饭'),
  _r(
    r'缓存命中|四种(?:运行)?模式|四个(?:任务|实战|活)|不到\s*(?:5|五)\s*块|agent\s*=\s*model|一切皆插件|驾驭|马具|马鞍|装备',
    i: true,
    w: 5,
    why: '复述视频要点',
    cap: 15,
  ),
  _r(
    r'从.{1,14}(?:到|一路|讲到|走到)|[：:][^。！]{0,30}、[^。！]{0,20}、',
    w: 8,
    why: '「从……到……」总结腔',
  ),
  _r(
    r'值得(?:看|一看|细看|存|收藏|码住)|码住|可以(?:看看|直接看)|挺适合(?:你|入门|新手)|适合(?:刚|新手|小白|入门)|正好对(?:口|得上|上)|记一笔|这条(?:给你|简直|把|值得|挺|里)|最(?:实在|实用|值钱|有料|打动|戳)',
    w: 10,
    why: 'AI 安利话术',
    cap: 20,
  ),
  _r(r'——', w: 6, why: '熟练使用破折号——'),
  _r(r'「[^」]{1,30}」', w: 6, why: '「直角引号」用得很标准'),
  _r(
    r'\*\*[^*]+\*\*|^#{1,3}\s|\n\s*\d[.、]\s|[①②③]',
    m: true,
    w: 10,
    why: 'Markdown 排版没删干净',
  ),
  _r(r'首先.{2,40}其次|总的来说|综上所述|总而言之|希望对你有(?:所)?帮助', w: 10, why: '标准 AI 总结句式'),
  _r(r'\(￣[▽^ω]￣\)|喵[！!~～。]?$|(?:^|\s)喵～', w: 4, why: '卖萌后缀'),
];

final List<_Rule> _humanRules = [
  _r(
    r'请问|真心问|有没有人|求助|怎么(?:办|回事|弄)|为什么|啥区别|什么区别|[?？]\s*$',
    w: -14,
    why: '像真人在提问',
  ),
  _r(r'^.{0,10}$', s: true, w: -8, why: '短到不像 AI'),
  _r(r'哈哈哈{2,}|草+$|www+|6{3,}|绷不住|典$|我嘞个|卧槽|我靠', w: -8, why: '真人味的吐槽'),
];

class DafeiyuReason {
  final double w;
  final String why;
  final String tag;
  final String hit;
  const DafeiyuReason(this.w, this.why, this.tag, [this.hit = '']);
}

class DafeiyuScore {
  final double score;
  final List<DafeiyuReason> reasons;
  const DafeiyuScore(this.score, this.reasons);
}

/// judge 的返回值：score 为最终分数，raw 不含「前科」，供调用方记录前科
class DafeiyuJudgeResult {
  final double score;
  final double raw;
  final List<DafeiyuReason> reasons;
  const DafeiyuJudgeResult(this.score, this.raw, this.reasons);
}

/// 判定等级
enum DafeiyuLevel { fish, suspect, human }

/// 单条评论的账号快照（来自评论接口的 member 字段）
class DafeiyuAccount {
  final int mid;
  final String uname;
  final int level;
  final int officialVerifyType; // -1 无认证, 0 个人, 1 机构
  final int vipStatus; // >0 开通大会员
  final String? sign; // 评论区接口不含签名，通常为 null
  final String? face; // 头像 URL（用于蓝色占比分析）
  final double? avatarBlue; // 0~1，null 表示未分析
  const DafeiyuAccount({
    required this.mid,
    required this.uname,
    this.level = 0,
    this.officialVerifyType = -1,
    this.vipStatus = 0,
    this.sign,
    this.face,
    this.avatarBlue,
  });
}

/// 楼中楼点名分析用的评论条目
class DafeiyuCommentItem {
  final int mid;
  final String uname;
  final int rpid;
  final int root; // 顶层评论为 0
  final String text;
  final bool isReply;
  const DafeiyuCommentItem({
    required this.mid,
    required this.uname,
    required this.rpid,
    required this.root,
    required this.text,
    required this.isReply,
  });
}

double _applyRules(
  String text,
  List<_Rule> rules,
  List<DafeiyuReason> reasons,
  String tag,
) {
  double s = 0;
  for (final r in rules) {
    final RegExpMatch first;
    var w = r.w;
    if (r.cap case final cap?) {
      final matches = r.re.allMatches(text).iterator;
      if (!matches.moveNext()) continue;
      first = matches.current;
      while (w < cap && matches.moveNext()) {
        w += r.w;
      }
      w = math.min(w, cap);
    } else {
      final match = r.re.firstMatch(text);
      if (match == null) continue;
      first = match;
    }
    s += w;
    final hit = first[0] ?? '';
    reasons.add(
      DafeiyuReason(w, r.why, tag, hit.substring(0, math.min(16, hit.length))),
    );
  }
  return s;
}

// 名字里去掉宠物名常用字，剩下的部分用来和 @ 对象比对「是不是主人」
final RegExp _filler = RegExp(
  r'的|の|家|大|小|肥|鱼|鲸|娘|蓝色|蓝|白饭|吃|爱|不|是|之|[\s_\-—·・.\d]',
);

bool _ownerLink(String? uname, String? mention) {
  if (uname == null || uname.isEmpty || mention == null || mention.isEmpty) {
    return false;
  }
  if (uname == mention) return true;
  final core = uname.replaceAll(_filler, '');
  if (core.isEmpty) return false;
  if (core.length >= 2) {
    for (var i = 0; i + 2 <= core.length; i++) {
      if (mention.contains(core.substring(i, i + 2))) return true;
    }
    return false;
  }
  return RegExp(r'[一-龥]').hasMatch(core) && mention.contains(core);
}

// 去掉零宽字符、统一空白，避免用不可见字符绕过规则
String _clean(String? s) => (s ?? '')
    .replaceAll(RegExp(r'[\u200b-\u200f\u2060\ufeff]'), '')
    .replaceAll(RegExp(r'[\u00a0\u3000]'), ' ');

final RegExp _leadMention = RegExp(
  r'^\s*@([^\s@:：，,。！!?？]{1,24})\s*([\s\S]*)$',
);
final RegExp _mentionAll = RegExp(r'@([^\s@:：，,。！!?？]{1,24})');
final RegExp _emoteTag = RegExp(r'\[[^\]]{1,12}\]');

/// 单条评论文本得分（0~70）；uname 用来判断 @ 的是不是主人
DafeiyuScore scoreText(String? text, {String? uname, bool isReply = false}) {
  text = _clean(text);
  final reasons = <DafeiyuReason>[];
  double s = _applyRules(text, _textRules, reasons, 'text');
  final mentions = _mentionAll
      .allMatches(text)
      .map((m) => m.group(1)!)
      .toList();
  if (mentions.any((m) => _ownerLink(uname, m))) {
    s += 25;
    reasons.add(const DafeiyuReason(25, '@ 的是自己的主人（昵称同款）', 'owner'));
  }
  final lead = _leadMention.firstMatch(text);
  if (lead != null && !text.startsWith('回复') && !isReply) {
    final rest = lead.group(2)!.replaceAll(_emoteTag, '').trim();
    if (rest.isEmpty) {
      s += 15;
      reasons.add(const DafeiyuReason(15, '只 @ 了一个人，话都没说', 'text'));
    } else if (rest.length >= 14) {
      s += 20;
      reasons.add(const DafeiyuReason(20, '开头 @ 一个人然后长篇安利', 'text'));
    }
  }
  final len = text.replaceAll(_emoteTag, '').length;
  if (len > 150) {
    s += 8;
    reasons.add(DafeiyuReason(8, '一口气写了 $len 字小作文', 'text'));
  } else if (len > 70) {
    s += 4;
    reasons.add(const DafeiyuReason(4, '评论偏长且工整', 'text'));
  }
  if (s < 40) s += _applyRules(text, _humanRules, reasons, 'human');
  return DafeiyuScore(math.max(-20.0, math.min(75.0, s)), reasons);
}

/// 账号得分：名字 + 签名 + 等级 + 认证 + 大会员 + 头像
DafeiyuScore scoreAccount(DafeiyuAccount acc) {
  final reasons = <DafeiyuReason>[];
  final uname = _clean(acc.uname);
  double name = 0;
  for (final r in _nameRules) {
    if (!r.re.hasMatch(uname)) continue;
    name += r.w;
    reasons.add(DafeiyuReason(r.w, r.why, 'name'));
  }
  if (name == 0 && uname.contains('鱼')) {
    name = 8;
    reasons.add(const DafeiyuReason(8, '名字里有鱼', 'name'));
  }
  name = math.min(55.0, name);
  double s = name;
  final signReasons = <DafeiyuReason>[];
  final sign = _applyRules(_clean(acc.sign), _signRules, signReasons, 'sign');
  final cappedSign = math.min(40.0, sign);
  if (cappedSign > 0) reasons.addAll(signReasons);
  s += cappedSign;
  final lv = acc.level;
  if (lv <= 2) {
    s += 14;
    reasons.add(DafeiyuReason(14, 'Lv$lv 新号', 'level'));
  } else if (lv == 3) {
    s += 6;
    reasons.add(const DafeiyuReason(6, 'Lv3 小号', 'level'));
  } else if (lv >= 6) {
    s -= 10;
    reasons.add(const DafeiyuReason(-10, 'Lv6 老冲浪人', 'level'));
  }
  if (acc.officialVerifyType == 0 || acc.officialVerifyType == 1) {
    s -= 25;
    reasons.add(const DafeiyuReason(-25, '有官方认证', 'verify'));
  }
  // 大肥鱼都挂在小号上，很少有人给小号充大会员
  if (acc.vipStatus > 0) {
    s -= 6;
    reasons.add(const DafeiyuReason(-6, '开着大会员（鱼不会自己充钱）', 'vip'));
  }
  final blue = acc.avatarBlue;
  if (blue != null) {
    if (blue >= 0.4) {
      s += 22;
      reasons.add(
        DafeiyuReason(22, '头像 ${(blue * 100).round()}% 是鲸鱼蓝', 'avatar'),
      );
    } else if (blue >= 0.25) {
      s += 12;
      reasons.add(const DafeiyuReason(12, '头像蓝得可疑', 'avatar'));
    }
  }
  return DafeiyuScore(s, reasons);
}

/// 只看名字像不像大肥鱼（给被 @ 的对象用，拿不到它的资料）；「鱼京」是拆开写的「鲸」
bool fishName(String? name) {
  final n = _clean(name).replaceAll('鱼京', '鲸');
  if (RegExp(r'(?:的|の)(?:大|小)?肥?(?:鱼|鲸)$').hasMatch(n)) return true;
  double s = 0;
  for (final r in _nameRules) {
    if (r.re.hasMatch(n)) s += r.w;
  }
  return s >= 40;
}

/// 综合判定一个账号（结合其在本页的所有评论）
DafeiyuJudgeResult judge(
  DafeiyuAccount acc,
  List<DafeiyuCommentItem> texts, {
  int? topCount,
  int? upMid,
  int? calledOut,
  int priorPages = 0,
}) {
  final a = scoreAccount(acc);
  DafeiyuScore best = const DafeiyuScore(0, []);
  double textSum = 0;
  for (final t in texts) {
    final r = scoreText(t.text, uname: acc.uname, isReply: t.isReply);
    textSum += math.max(0.0, r.score);
    if (r.score > best.score || best.reasons.isEmpty) best = r;
  }
  double s = a.score + best.score;
  final reasons = [...a.reasons, ...best.reasons];
  final top = topCount ?? texts.length;
  if (top >= 3) {
    final w = math.min(15.0, 5.0 * (top - 1));
    s += w;
    reasons.add(DafeiyuReason(w, '在本页刷了 $top 条', 'repeat'));
  }
  if (texts.length >= 2 && textSum - math.max(0.0, best.score) >= 20) {
    s += 8;
    reasons.add(const DafeiyuReason(8, '每条都是一个味儿', 'repeat'));
  }
  if (upMid != null && acc.mid == upMid) {
    s -= 40;
    reasons.add(const DafeiyuReason(-40, 'UP 主本人，给点面子', 'up'));
  }
  if (calledOut != null && calledOut > 0) {
    final w = math.min(20.0, 12.0 + (calledOut - 1) * 4);
    s += w;
    reasons.add(
      DafeiyuReason(
        w,
        calledOut > 1 ? '被 $calledOut 个人点名是大肥鱼' : '楼中楼有人点名它是大肥鱼',
        'callout',
      ),
    );
  }
  // raw 不含「前科」，用来决定要不要记一笔前科，避免自我强化
  // 对齐 JS：Math.round 后再 clamp（59.5 应进位为 60 影响档位判定）
  final raw = math.max(0.0, math.min(99.0, s.roundToDouble()));
  if (priorPages >= 2) {
    final w = math.min(30.0, 10.0 + priorPages * 6);
    s += w;
    reasons.add(DafeiyuReason(w, '前科：在另外 $priorPages 个页面也被认出是大肥鱼', 'history'));
  } else if (priorPages == 1) {
    s += 10;
    reasons.add(const DafeiyuReason(10, '前科：在别的页面被认出过一次', 'history'));
  }
  final score = math.max(0.0, math.min(99.0, s.roundToDouble()));
  reasons
    ..removeWhere((r) => r.w == 0)
    ..sort((x, y) => y.w.compareTo(x.w));
  return DafeiyuJudgeResult(score, raw, reasons);
}

/// 楼中楼点名分析：返回 mid -> 被几个不同的人点名
final RegExp _callout = RegExp(
  r'大?肥鱼|肥鲸|人机|鱼小弟|回去干活|回家吃白饭|是\s*(?:AI|ai|bot|机器人)|(?:AI|ai|bot|机器人)(?:吧|吗|是吧|无疑|实锤)|别刷了|又是你|ds\s*味|deepseek\s*味',
  caseSensitive: false,
);
final RegExp _replyPrefix = RegExp(
  r'^回复\s*@([^\s:：]{1,24})\s*[:：]?\s*([\s\S]*)$',
);

Map<int, int> callouts(List<DafeiyuCommentItem> list) {
  final byRpid = <int, DafeiyuCommentItem>{};
  final byName = <String, int>{};
  for (final it in list) {
    byRpid[it.rpid] = it;
    if (it.uname.isNotEmpty) byName[it.uname] = it.mid;
  }
  final who = <int, Set<int>>{};
  for (final it in list) {
    if (!it.isReply) continue;
    final text = _clean(it.text);
    final m = _replyPrefix.firstMatch(text);
    final target = m != null ? byName[m.group(1)] : (byRpid[it.root]?.mid);
    if (target == null || target == it.mid) continue;
    if (!_callout.hasMatch(m != null ? (m.group(2) ?? '') : text)) continue;
    (who[target] ??= <int>{}).add(it.mid);
  }
  return who.map((k, v) => MapEntry(k, v.length));
}

DafeiyuLevel levelOf(double score, [double threshold = 60]) {
  if (score >= threshold) return DafeiyuLevel.fish;
  if (score >= math.max(25.0, threshold - 25)) return DafeiyuLevel.suspect;
  return DafeiyuLevel.human;
}

/// 头像「鲸鱼蓝」占比：输入 32x32 RGBA 像素，输出 0~1（解码由调用方完成）
double? blueRatioFromRgba(Uint8List rgba) {
  if (rgba.length < 32 * 32 * 4) return null;
  var blue = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    final r = rgba[i] / 255, g = rgba[i + 1] / 255, b = rgba[i + 2] / 255;
    final mx = math.max(r, math.max(g, b));
    final mn = math.min(r, math.min(g, b));
    final v = mx;
    final sat = mx != 0 ? (mx - mn) / mx : 0;
    if (sat <= 0.35 || v <= 0.18 || mx != b) continue;
    var h = mx == mn ? 0.0 : 60 * (4 + (r - g) / (mx - mn));
    if (h < 0) h += 360;
    if (h >= 205 && h <= 250) blue++;
  }
  return blue / 1024;
}
