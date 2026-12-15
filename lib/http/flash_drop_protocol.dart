import 'dart:convert';

import 'package:crypto/crypto.dart';

/// BiliFlashDrop requests a bucket by BV hash, then selects the part locally.
abstract final class FlashDropProtocol {
  static String prefix(String bvid) =>
      sha256.convert(utf8.encode(bvid)).toString().substring(0, 4);

  static String publicId(String id) {
    for (var i = 0; i < 5000; i++) {
      id = sha256.convert(utf8.encode(id)).toString();
    }
    return id;
  }

  static Iterable<Map<String, dynamic>> segments(
    List groups,
    String bvid,
    int cid,
  ) sync* {
    for (final group in groups) {
      if (group is! Map || group['videoID'] != bvid) continue;
      final rows = group['segments'];
      if (rows is! List) continue;
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        if (row['cid'].toString() != cid.toString()) continue;
        if (!const {'skip', 'poi', 'full'}.contains(row['actionType'])) {
          continue;
        }
        yield row;
      }
    }
  }
}
