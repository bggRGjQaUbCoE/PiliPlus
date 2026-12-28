// 大肥鱼识别的持久化设置（评论 AI 机器人过滤）
// 规则引擎移植自 liyupi/dafeiyu-cleaner（MIT License）

import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:hive_ce/hive.dart';

/// 会话级「前科」：mid -> 被判定为大肥鱼时出现过的 oid 集合。
/// 仅保留在内存中，用于跨视频的重复刷屏加权（原版跨页面持久化，此处收敛为会话内）。
final Map<int, Set<String>> dafeiyuPrior = {};

/// 持久化的白名单（UID 字符串列表）：人工判定「这是真人」的账号
List<String> dafeiyuWhitelist() => Pref.dafeiyuWhitelist;

Future<void> dafeiyuWhitelistAdd(String uid) async {
  final list = [...dafeiyuWhitelist()];
  if (uid.isEmpty || list.contains(uid)) return;
  list.add(uid);
  await _box().put(SettingBoxKey.dafeiyuWhitelist, list);
}

Future<void> dafeiyuWhitelistRemove(String uid) async {
  final list = [...dafeiyuWhitelist()];
  if (!list.remove(uid)) return;
  await _box().put(SettingBoxKey.dafeiyuWhitelist, list);
}

Box _box() => GStorage.setting;
