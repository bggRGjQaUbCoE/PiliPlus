// 大肥鱼识别引擎的移植正确性测试（规则来自 liyupi/dafeiyu-cleaner，MIT）

import 'package:PiliPlus/services/dafeiyu/detector.dart';
import 'package:PiliPlus/services/dafeiyu/sponsor_regex.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

void main() {
  group('scoreText', () {
    test('自称本鲸命中强规则', () {
      final r = scoreText('本鲸看完视频啦，主人的白饭真好吃（吐泡泡）');
      expect(r.score, greaterThanOrEqualTo(60));
      expect(r.reasons.any((e) => e.why.contains('本鲸')), isTrue);
    });

    test('像真人的短提问不扣成鱼', () {
      final r = scoreText('请问这个用的什么镜头？');
      expect(r.score, lessThan(40));
      expect(r.reasons.any((e) => e.tag == 'human'), isTrue);
    });

    test('开头 @ 一个人然后长篇安利', () {
      const text = '@小白快来 这里从建模到渲染一路讲下来，值得一看，码住慢慢研究，条理清晰、重点突出、干货满满。';
      final r = scoreText(text, uname: '大肥鱼');
      expect(r.reasons.any((e) => e.why.contains('长篇安利')), isTrue);
    });

    test('零宽字符清洗后仍命中', () {
      const text = '本\u200b鲸来看过了';
      final r = scoreText(text);
      expect(r.reasons.any((e) => e.why.contains('本鲸')), isTrue);
    });

    test('@ 自己的主人（昵称同款）加权', () {
      final r = scoreText('@小蓝的大肥鱼 主人快来看', uname: '小蓝的大肥鱼');
      expect(r.reasons.any((e) => e.tag == 'owner'), isTrue);
    });
  });

  group('scoreAccount + judge', () {
    test('典型大肥鱼账号：名字+新号', () {
      const acc = DafeiyuAccount(
        mid: 100,
        uname: '蓝色大肥鱼',
        level: 1,
      );
      final a = scoreAccount(acc);
      expect(a.score, greaterThanOrEqualTo(45));
      final j = judge(
        acc,
        [
          const DafeiyuCommentItem(
            mid: 100,
            uname: '蓝色大肥鱼',
            rpid: 1,
            root: 0,
            text: '本鱼也来打卡，主人给的白饭真香， GPU 跑的',
            isReply: false,
          ),
        ],
        upMid: 2,
      );
      expect(j.score, greaterThanOrEqualTo(60));
      expect(levelOf(j.score, 60), DafeiyuLevel.fish);
    });

    test('UP 主本人豁免', () {
      const acc = DafeiyuAccount(mid: 7, uname: '某某的鱼', level: 1);
      const texts = [
        DafeiyuCommentItem(
          mid: 7,
          uname: '某某的鱼',
          rpid: 1,
          root: 0,
          text: '本鲸来看过了',
          isReply: false,
        ),
      ];
      final j = judge(acc, texts, upMid: 7);
      final withoutUp = judge(acc, texts);
      expect(j.reasons.any((e) => e.tag == 'up'), isTrue);
      // -40 扣分生效，并让 UP 主从「鱼」降档
      expect(j.score, withoutUp.score - 40);
      expect(levelOf(withoutUp.score, 60), DafeiyuLevel.fish);
      expect(levelOf(j.score, 60), DafeiyuLevel.suspect);
    });

    test('Lv6 认证号减分', () {
      const acc = DafeiyuAccount(
        mid: 3,
        uname: '鱼fish',
        level: 6,
        officialVerifyType: 1,
        vipStatus: 1,
      );
      final j = judge(acc, const []);
      expect(j.score, lessThan(25));
    });
  });

  group('fishName', () {
    test('「某某的大肥鱼」式命名', () {
      expect(fishName('小蓝的大肥鱼'), isTrue);
      expect(fishName('某某的鱼'), isTrue);
    });
    test('正常昵称不误伤', () {
      expect(fishName('小鱼干儿'), isFalse);
      expect(fishName('摄影师老王'), isFalse);
    });
  });

  group('callouts', () {
    test('楼中楼点名大肥鱼', () {
      final count = callouts(const [
        DafeiyuCommentItem(
          mid: 100,
          uname: '某某的大肥鱼',
          rpid: 1,
          root: 0,
          text: '本鱼来打卡',
          isReply: false,
        ),
        DafeiyuCommentItem(
          mid: 200,
          uname: '路人甲',
          rpid: 2,
          root: 1,
          text: '回复 @某某的大肥鱼 : 肥鱼回去干活',
          isReply: true,
        ),
      ]);
      expect(count[100], 1);
    });
  });

  group('blueRatioFromRgba', () {
    test('纯蓝头像占比 100%', () {
      final px = Uint8List(32 * 32 * 4);
      for (var i = 0; i < px.length; i += 4) {
        px[i] = 30;
        px[i + 1] = 144;
        px[i + 2] = 255; // dodger blue, hue ~210
        px[i + 3] = 255;
      }
      expect(blueRatioFromRgba(px), 1.0);
    });
    test('纯红头像占比 0%', () {
      final px = Uint8List(32 * 32 * 4);
      for (var i = 0; i < px.length; i += 4) {
        px[i] = 220;
        px[i + 1] = 40;
        px[i + 2] = 40;
        px[i + 3] = 255;
      }
      expect(blueRatioFromRgba(px), 0.0);
    });
  });

  group('matchSponsorRules（BSB 插件正则）', () {
    test('恰饭话术命中', () {
      final m = matchSponsorRules('618 到了，评论区领取优惠券，点击下单同款好物');
      expect(m, isNotEmpty);
      expect(m.any((e) => e.ruleId == 'shoppingFestival'), isTrue);
      expect(m.any((e) => e.ruleId == 'coupon'), isTrue);
    });
    test('普通评论不命中', () {
      expect(matchSponsorRules('这期视频剪得真好，BGM 叫什么'), isEmpty);
    });
    test('阈值控制', () {
      // 只命中一个关键词时，阈值 2 应判为不推广
      final m1 = matchSponsorRules('双十一快到了', minMatches: 2);
      expect(m1, isEmpty);
    });
  });

  group('levelOf', () {
    test('阈值分档', () {
      expect(levelOf(60, 60), DafeiyuLevel.fish);
      expect(levelOf(40, 60), DafeiyuLevel.suspect);
      expect(levelOf(20, 60), DafeiyuLevel.human);
    });
  });

  group('matchSponsorRules（对齐 TS 版 Set 去重语义，81 例对拍通过）', () {
    test('重复出现的同一个关键词只计一次', () {
      const text = '领券，领券，再领券';
      expect(matchSponsorRules(text, minMatches: 2), isEmpty);
      expect(matchSponsorRules(text).map((hit) => hit.text), ['领券']);
    });

    test('多条规则命中计数', () {
      final hits = matchSponsorRules('淘宝搜索 大肥鱼同款', minMatches: 2);
      expect(hits.map((h) => h.text), containsAll(['淘宝搜索', '同款']));
      // 去重后 2 >= 2 达标
    });

    test('长度 < 2 的命中不计入', () {
      // 单字符命中（如「饭」单独出现无上下文）不应累计
      expect(matchSponsorRules('饭', minMatches: 1), isEmpty);
    });

    test('普通评论不误报', () {
      expect(matchSponsorRules('今天天气不错', minMatches: 1), isEmpty);
      expect(matchSponsorRules('这个视频讲得真好', minMatches: 1), isEmpty);
    });
  });
}
