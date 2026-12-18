import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';

abstract class BaseRcmdVideoItemModel extends BaseVideoItemModel {
  String? goto;
  String? uri;
  String? rcmdReason;

  // app推荐专属
  int? param;
  String? pgcBadge;
}

class RcmdVideoItemModel extends BaseRcmdVideoItemModel {
  RcmdVideoItemModel.fromJson(Map<String, dynamic> json) {
    aid = json["id"];
    bvid = json["bvid"];
    cid = json["cid"];
    goto = json["goto"];
    uri = json["uri"];
    cover = json["pic"];
    title = json["title"] is String ? json["title"] as String : '';
    duration = json["duration"] is int ? json["duration"] as int : -1;
    pubdate = json["pubdate"];
    owner = Owner.fromJson(_jsonMap(json["owner"]));
    stat = Stat.fromJson(_jsonMap(json["stat"]));
    isFollowed = json["is_followed"] == 1;
    // rcmdReason = json["rcmd_reason"] != null
    //     ? RcmdReason.fromJson(json["rcmd_reason"])
    //     : RcmdReason(content: '');
    final rcmd = json["rcmd_reason"];
    rcmdReason = rcmd is Map && rcmd['content'] is String
        ? rcmd['content'] as String
        : null;
  }

  /// `owner`/`stat` 缺失、为 null 或类型错时回落空 map。
  ///
  /// 以前直接 `Owner.fromJson(json["owner"])`：字段缺失就抛 `TypeError`，
  /// 一条坏推荐项打断整片推荐流。空 map 让 [Owner]/[Stat] 的字段保持 null 默认值。
  static Map<String, dynamic> _jsonMap(Object? value) =>
      value is Map<String, dynamic> ? value : const <String, dynamic>{};

  // @override
  // String? get desc => null;
}

// @HiveType(typeId: 2)
// class RcmdReason {
//   RcmdReason({
//     this.reasonType,
//     this.content,
//   });
// //   int? reasonType;
// //   String? content;
//
//   RcmdReason.fromJson(Map<String, dynamic> json) {
//     reasonType = json["reason_type"];
//     content = json["content"] ?? '';
//   }
// }
