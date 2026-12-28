// ignore_for_file: constant_identifier_names

import 'package:PiliPlus/utils/reply_utils.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('replyCast', () {
    final replyInfo = ReplyUtils.replyCast(_replyHttpJson);

    final memberV2 = replyInfo.memberV2;
    final vip = memberV2.vip;
    final garb = memberV2.garb;
    final basic = memberV2.basic;
    final senior = memberV2.senior;
    final official = memberV2.official;
    final medal = memberV2.medal;

    expect(replyInfo.id, Int64(_rpid));
    expect(replyInfo.mid, Int64(_mid));

    expect(basic.mid, Int64(_mid));
    expect(basic.name, _uname);
    expect(basic.face, _avatar);
    expect(basic.level, Int64(_level));

    expect(senior.isSeniorMember, _is_senior_member);

    expect(official.verifyType, Int64(_official_verify_type));

    expect(vip.type, Int64(_vip_type));
    expect(vip.status, Int64(_vip_status));

    expect(garb.pendantImage, _pendantImage);
    expect(garb.cardImage, _garbImage);
    expect(garb.cardFanColor, _fanNumColor);
    expect(garb.cardNumber, _fanNumDesc);
    expect(garb.fanNumPrefix, _fanNumPrefix);

    expect(medal.name, _medal_name);
    expect(medal.level, Int64(_medal_level));
    expect(medal.colorName, Int64(_medal_color_name));
    expect(medal.colorStart, Int64(_medal_color_start));

    expect(replyInfo.content.message, _message);
    expect(replyInfo.content.pictures.first.imgSrc, _imageUrl);
  });
}

const _rpid = 11111111111;
const _mid = 22222222222;

const _uname = "3333333333333333333";
const _avatar = "4444444444444444444";
const _is_senior_member = 555;
const _level = 66666;

const _official_verify_type = 888888;

const _vip_type = 9999;
const _vip_status = 111222;

const _pendantImage = '7777777777777777';
const _garbImage = 'AAAAAAAAAAAAAAA';
const _fanNumColor = '#BBBBBBB';
const _fanNumDesc = 'CCCCCCCCC';
const _fanNumPrefix = 'DDDDDDDDDDDD';

const _medal_name = 'EEEEEEEEEEEEE';
const _medal_level = 333444;
const _medal_color_name = 555666;
const _medal_color_start = 777888;

const _message = 'IIIIIIIIIIIIII';
const _imageUrl = 'JJJJJJJJJJJJJJJJ';

final _replyHttpJson = {
  "rpid": _rpid,
  "mid": _mid,
  "member": {
    "mid": "$_mid",
    "uname": _uname,
    "avatar": _avatar,
    "is_senior_member": _is_senior_member,
    "level_info": {
      "current_level": _level,
    },
    "pendant": {
      "image": _pendantImage,
    },
    "official_verify": {"type": _official_verify_type},
    "vip": {
      "vipType": _vip_type,
      "vipStatus": _vip_status,
    },
    "user_sailing_v2": {
      "pendant": {
        "image": _pendantImage,
      },
      "card_bg": {
        "image": _garbImage,
        "fan": {
          "color": _fanNumColor,
          "num_desc": _fanNumDesc,
          "num_prefix": _fanNumPrefix,
        },
      },
      "mid": "$_mid",
    },
    'fans_detail': {
      "medal_name": _medal_name,
      "level": _medal_level,
      "medal_color_name": _medal_color_name,
      "medal_color": _medal_color_start,
    },
  },
  "content": {
    "message": _message,
    "members": [],
    "pictures": [
      {
        "img_src": _imageUrl,
      },
    ],
  },
};
