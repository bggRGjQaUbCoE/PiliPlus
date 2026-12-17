// ignore_for_file: constant_identifier_names

import 'dart:typed_data';

import 'package:hive_ce/hive.dart';

abstract final class SettingBoxKey {
  static const String btmProgressBehavior = 'btmProgressBehavior',
      defaultVideoQa = 'defaultVideoQa',
      defaultVideoQaCellular = 'defaultVideoQaCellular',
      defaultAudioQa = 'defaultAudioQa',
      defaultAudioQaCellular = 'defaultAudioQaCellular',
      autoPlayEnable = 'autoPlayEnable',
      fullScreenMode = 'fullScreenMode',
      preferCodecs = 'preferCodecs',
      preferCodecsCellular = 'preferCodecsCellular',
      defaultToastOp = 'defaultToastOp',
      defaultPicQa = 'defaultPicQa',
      enableHA = 'enableHA',
      audioOutput = 'audioOutput',
      bufferSize = 'bufferSize',
      bufferSec = 'bufferSec',
      liveBufferSize = 'liveBufferSize',
      liveBufferSec = 'liveBufferSec',
      hardwareDecoding = 'hardwareDecoding',
      videoSync = 'videoSync',
      autosync = 'autosync',
      p1080 = 'p1080',
      enableAutoEnter = 'enableAutoEnter',
      enableAutoExit = 'enableAutoExit',
      enableOnlineTotal = 'enableOnlineTotal',
      keyboardControl = 'keyboardControl',
      pauseOnMinimize = 'pauseOnMinimize',
      pgcSkipType = 'pgcSkipType',
      audioPlayMode = 'audioPlayMode',
      showBatteryLevel = 'showBatteryLevel',
      playerVolume = 'playerVolume',
      maxVolume = 'maxVolume';

  static const String enableVerticalExpand = 'enableVerticalExpand',
      feedBackEnable = 'feedBackEnable',
      enableLongShowControl = 'enableLongShowControl',
      horizontalScreen = 'horizontalScreen',
      CDNService = 'CDNService',
      disableAudioCDN = 'disableAudioCDN',
      autoPiP = 'autoPiP',
      enableAutoLongPressSpeed = 'enableAutoLongPressSpeed',
      useRelativeSlide = 'useRelativeSlide',
      sliderDuration = 'sliderOffset',
      enableQuickDouble = 'enableQuickDouble',
      fullScreenGestureReverse = 'fullScreenGestureReverse',
      enableBackgroundPlay = 'enableBackgroundPlay',
      continuePlayInBackground = 'continuePlayInBackground',
      appRcmd = 'appRcmd',
      rcmdSource = 'rcmdSource',
      enableSaveLastData = 'enableSaveLastData',
      minDurationForRcmd = 'minDurationForRcmd',
      minPlayForRcmd = 'minPlayForRcmd',
      minLikeRatioForRecommend = 'minLikeRatioForRecommend',
      exemptFilterForFollowed = 'exemptFilterForFollowed',
      banWordForRecommend = 'banWordForRecommend',
      applyFilterToRelatedVideos = 'applyFilterToRelatedVideos',
      autoUpdate = 'autoUpdate',
      maxCacheSize = 'maxCacheSize',
      defaultShowComment = 'defaultShowComment',
      replySortType = 'replySortType',
      reply2SortType = 'reply2SortType',
      defaultDynamicType = 'defaultDynamicType',
      showDynInteraction = 'showDynInteraction',
      enableHotKey = 'enableHotKey',
      enableSearchRcmd = 'enableSearchRcmd',
      enableQuickFav = 'enableQuickFav',
      enableWordRe = 'enableWordRe',
      enableSearchWord = 'enableSearchWord',
      enableSystemProxy = 'enableSystemProxy',
      enableAi = 'enableAi',
      disableLikeMsg = 'disableLikeMsg',
      defaultHomePage = 'defaultHomePage',
      previewQuality = 'previewQuality',
      checkDynamic = 'checkDynamic',
      dynamicPeriod = 'dynamicPeriod',
      schemeVariant = 'schemeVariant',
      showViewPoints = 'showViewPoints',
      showRelatedVideo = 'showRelatedVideo',
      showVideoReply = 'showVideoReply',
      showBangumiReply = 'showBangumiReply',
      alwaysExpandIntroPanel = 'alwaysExapndIntroPanel',
      expandIntroPanelH = 'exapndIntroPanelH',
      horizontalSeasonPanel = 'horizontalSeasonPanel',
      horizontalMemberPage = 'horizontalMemberPage',
      replyLengthLimit = 'replyLengthLimit',
      showArgueMsg = 'showArgueMsg',
      reverseFromFirst = 'reverseFromFirst',
      badCertificateCallback = 'badCertificateCallback',
      continuePlayingPart = 'continuePlayingPart',
      cdnSpeedTest = 'cdnSpeedTest',
      horizontalPreview = 'horizontalPreview',
      banWordForReply = 'banWordForReply',
      banWordForZone = 'banWordForZone',
      savedRcmdTip = 'savedRcmdTip',
      openInBrowser = 'openInBrowser',
      refreshDisplacement = 'refreshDisplacement',
      showHotRcmd = 'showHotRcmd',
      audioNormalization = 'audioNormalization',
      fallbackNormalization = 'fallbackNormalization',
      superResolutionType = 'superResolutionType',
      preInitPlayer = 'preInitPlayer',
      mainTabBarView = 'mainTabBarView',
      searchSuggestion = 'searchSuggestion',
      showDecorate = 'showDynDecorate',
      showMedal = 'showMedal',
      enableLivePhoto = 'enableLivePhoto',
      showSeekPreview = 'showSeekPreview',
      showDmChart = 'showDmChart',
      enableCommAntifraud = 'enableCommAntifraud',
      biliSendCommAntifraud = 'biliSendCommAntifraud',
      enableCreateDynAntifraud = 'enableCreateDynAntifraud',
      coinWithLike = 'coinWithLike',
      isPureBlackTheme = 'isPureBlackTheme',
      antiGoodsDyn = 'antiGoodsDyn',
      antiGoodsReply = 'antiGoodsReply',
      expandDynLivePanel = 'expandDynLivePanel',
      springDescription = 'springDescription',
      enableHttp2 = 'enableHttp2',
      slideDismissReplyPage = 'slideDismissReplyPage',
      showFSActionItem = 'showFSActionItem',
      enableShrinkVideoSize = 'enableShrinkVideoSize',
      showDynActionBar = 'showDynActionBar',
      darkVideoPage = 'darkVideoPage',
      enableSlideVolumeBrightness = 'enableSlideVolumeBrightness',
      enableScrollVolume = 'enableScrollVolume',
      enableSlideFS = 'enableSlideFS',
      retryCount = 'retryCount',
      retryDelay = 'retryDelay',
      liveQuality = 'liveQuality',
      liveQualityCellular = 'liveQualityCellular',
      fastForBackwardDuration = 'fastForBackwardDuration',
      recordSearchHistory = 'recordSearchHistory',
      showPgcTimeline = 'showPgcTimeline',
      pageTransition = 'pageTransition',
      optTabletNav = 'optTabletNav',
      banWordForDyn = 'banWordForDyn',
      enableLog = 'enableLog',
      memberTab = 'memberTab',
      dynamicDetailRatioV2 = 'dynamicDetailRatioV2',
      directExitOnBack = 'directExitOnBack',
      quickFavId = 'quickFavId',
      showFsScreenshotBtn = 'showFsScreenshotBtn',
      showFsLockBtn = 'showFsLockBtn',
      silentDownImg = 'silentDownImg',
      showMemberShop = 'showMemberShop',
      enablePlayAll = 'enablePlayAll',
      enableTapDm = 'enableTapDm',
      setSystemBrightness = 'setSystemBrightness',
      downloadPath = 'downloadPath',
      cachePlayInfo = 'cachePlayInfo',
      imageSavePath = 'imageSavePath',
      followOrderType = 'followOrderType',
      enableImgMenu = 'enableImgMenu',
      showDynDispute = 'showDynDispute',
      touchSlopH = 'touchSlopH',
      floatingNavBar = 'floatingNavBar',
      removeSafeArea = 'removeSafeArea',
      angleDegrees = 'angleDegrees',
      liveStream = 'liveStream',
      enableDocProvider = 'enableDocProvider',
      enableEmoteTooltip = 'enableEmoteTooltip',
      mineTabs = 'mineTabs',
      buvid = 'buvid',
      blockAtOnlyReply = 'blockAtOnlyReply',
      blockReplyAtCount = 'blockReplyAtCount',
      filterIntro = 'filterIntro',
      showRefreshFAB = 'showRefreshFAB',
      autoWearMedal = 'autoWearMedal';

  static const String superChatType = 'superChatType',
      enableFullScreenSC = 'enableFullScreenSC',
      fullScreenSCOpacity = 'fullScreenSCOpacity',
      fullScreenSCScale = 'fullScreenSCScale',
      fullScreenSCWidth = 'fullScreenSCWidth';

  static const String minimizeOnExit = 'minimizeOnExit',
      windowSize = 'windowSize',
      windowPosition = 'windowPosition',
      isWindowMaximized = 'isWindowMaximized',
      showWindowTitleBar = 'showWindowTitleBar',
      desktopVolume = 'desktopVolume',
      showTrayIcon = 'showTrayIcon',
      uiScale = 'uiScale';

  static const String subtitlePreferenceV2 = 'subtitlePreferenceV2',
      enableDragSubtitle = 'enableDragSubtitle',
      subtitlePaddingH = 'subtitlePaddingH',
      subtitlePaddingB = 'subtitlePaddingB',
      subtitleBgOpacity = 'subtitleBgOpaticy',
      subtitleStrokeWidth = 'subtitleStrokeWidth',
      subtitleFontScale = 'subtitleFontScale',
      subtitleFontScaleFS = 'subtitleFontScaleFS',
      subtitleFontWeight = 'subtitleFontWeight';

  static const String webdavUri = 'webdavUri',
      webdavUsername = 'webdavUsername',
      webdavPassword = 'webdavPassword',
      webdavDirectory = 'webdavDirectory';

  static const String enableSponsorBlock = 'enableSponsorBlock',
      blockSettings = 'blockSettings',
      blockLimit = 'blockLimit',
      blockColor = 'blockColor',
      blockUserID = 'blockUserID',
      blockToast = 'blockToast',
      blockServer = 'blockServer',
      blockTrack = 'blockTrack';

  static const String enableShowDanmaku = 'enableShowDanmaku',
      enableShowLiveDanmaku = 'enableShowLiveDanmaku',
      pipNoDanmaku = 'pipNoDanmaku',
      showVipDanmaku = 'showVipDanmaku',
      mergeDanmaku = 'mergeDanmaku',
      danmakuWeight = 'danmakuWeight',
      danmakuBlockType = 'danmakuBlockType',
      danmakuShowArea = 'danmakuShowArea',
      danmakuOpacity = 'danmakuOpacity',
      danmakuFontScale = 'danmakuFontScale',
      danmakuFontScaleFS = 'danmakuFontScaleFS',
      danmakuDuration = 'danmakuDuration',
      danmakuStaticDuration = 'danmakuStaticDuration',
      danmakuMassiveMode = 'danmakuMassiveMode',
      danmakuFixedV = 'danmakuFixedV',
      danmakuStatic2Scroll = 'danmakuStatic2Scroll',
      danmakuLineHeight = 'danmakuLineHeight',
      danmakuStrokeWidth = 'strokeWidth',
      danmakuFontWeight = 'fontWeight';

  static const String systemProxyHost = 'systemProxyHost',
      systemProxyPort = 'systemProxyPort';

  static const String themeMode = 'themeMode',
      defaultTextScale = 'textScale',
      appFontWeightV2 = 'appFontWeightV2',
      dynamicColor = 'dynamicColor',
      customColor = 'customColor',
      displayMode = 'displayMode',
      smallCardWidth = 'smallCardWidth',
      recommendCardWidth = 'recommendCardWidth',
      dynamicsWaterfallFlow = 'dynamicsWaterfallFlow',
      upPanelPosition = 'upPanelPosition',
      dynamicsShowAllFollowedUp = 'dynamicsShowAllFollowedUp',
      useSideBar = 'useSideBar',
      hideSideBarLabel = 'hideSideBarLabel',
      enableMYBar = 'enableMYBar',
      hideTopBar = 'hideSearchBar',
      hideBottomBar = 'hideTabBar',
      barHideType = 'barHideType',
      tabBarSort = 'tabBarSort',
      dynamicBadgeMode = 'dynamicBadgeMode',
      msgBadgeMode = 'msgBadgeMode',
      msgUnReadTypeV2 = 'msgUnReadTypeV2',
      navBarSort = 'navBarSort',
      tempPlayerConf = 'tempPlayerConf',
      reduceLuxColor = 'reduceLuxColor',
      liveCdnUrl = 'liveCdnUrl',
      saveReply = 'saveReply',
      appFont = 'appFont',
      foldDepth = 'foldDepth';
}

abstract final class LocalCacheKey {
  static const String historyPause = 'historyPause',
      blackMids = 'blackMids',
      danmakuFilterRules = 'danmakuFilterRules',
      mixinKey = 'mixinKey',
      timeStamp = 'timeStamp';
}

abstract final class VideoBoxKey {
  static const String playRepeat = 'playRepeat',
      playSpeedDefault = 'playSpeedDefault',
      longPressSpeedDefault = 'longPressSpeedDefault',
      speedsList = 'speedsList',
      cacheVideoFit = 'cacheVideoFit';
}

/// 账号维度的键。多个账号共用一个 Hive 箱，键里不带 mid 就会互相覆盖/
/// 串数据（AUDIT 2026-12-10 §1.3 P2）。
///
/// 登录态（mid > 0）一律用 `<mid>_<id>`；匿名/未登录（mid <= 0）沿用升级前的
/// 旧键 `<id>`，既有数据继续可读。
abstract final class AccountScopedKey {
  /// 本地缓存的「我的评论」（`GStorage.reply`）。
  static String reply({required int mid, required String id}) =>
      mid > 0 ? '${mid}_$id' : id;

  /// 升级前写入的旧键：只有 id，没有 mid 前缀。
  static bool isLegacy(String key) => !key.contains('_');

  /// [key] 是否是 [mid] 名下的 scoped 键。
  static bool ownedBy(String key, int mid) =>
      mid > 0 && key.startsWith('${mid}_');
}

/// `GStorage.reply`（本地「我的评论」缓存，开关 `Pref.saveReply`）的
/// 账号维度 + LRU 上限。
///
/// 箱与元数据箱由调用方注入（生产为 `GStorage.reply` / `GStorage.localCache`），
/// 所以能脱离 App 初始化单测。淘汰顺序记在元数据箱里，形如
/// `['1_117', '2_118']`，尾部是最近写入的键。本箱没有单条读，读都是整箱列取，
/// 因此「最近使用」= 最近写入/更新。
///
/// 一个箱装所有账号，但 [capacity] 是**每个账号**各自的条数上限：淘汰只动
/// 写入方自己的条目，别的账号不会因为这里写了几条就被连带删掉（B3-02）。
class ReplyCache {
  factory ReplyCache({
    required Box<Uint8List> box,
    required Box<dynamic> meta,
    required int mid,
    int? capacity,
  }) => ReplyCache._(
    box,
    meta,
    mid,
    capacity ?? capacityOf(meta.get(capacityCacheKey)),
  );

  ReplyCache._(this._box, this._meta, this.mid, this.capacity);

  /// 每个账号各自的条数上限。
  static const int defaultCapacity = 200;

  /// `GStorage.localCache` 里覆盖 [defaultCapacity] 的键（正整数才生效）。
  static const String capacityCacheKey = 'replyCacheCapacity';

  /// `GStorage.localCache` 里记录淘汰顺序的键。
  static const String recencyCacheKey = 'replyCacheRecency';

  /// `GStorage.localCache` 里记录「旧键归给了哪个账号」的键。
  static const String legacyOwnerCacheKey = 'replyLegacyOwner';

  static int capacityOf(Object? raw) =>
      raw is int && raw > 0 ? raw : defaultCapacity;

  final Box<Uint8List> _box;
  final Box<dynamic> _meta;
  final int mid;
  final int capacity;

  List<String> get _recency {
    final raw = _meta.get(recencyCacheKey);
    return raw is List ? raw.whereType<String>().toList() : <String>[];
  }

  Future<void> _saveRecency(List<String> recency) =>
      _meta.put(recencyCacheKey, recency);

  bool _visible(String key) =>
      mid > 0 ? AccountScopedKey.ownedBy(key, mid) : AccountScopedKey.isLegacy(key);

  /// 当前账号可见的评论缓存（会先做旧键迁移）。
  List<Uint8List> values() {
    adoptLegacyKeys();
    return [
      for (final key in _box.keys)
        if (_visible(key as String)) _box.get(key)!,
    ];
  }

  /// 当前账号名下的 `rpid -> 值`，**不**做旧键迁移：身份不明的旧键不属于
  /// 任何账号，不进导出归档（`reply.json` 只装当前账号的评论）。
  Map<String, Uint8List> visibleEntries() {
    final prefix = mid > 0 ? '${mid}_' : null;
    final entries = <String, Uint8List>{};
    for (final key in _box.keys.cast<String>()) {
      if (!_visible(key)) continue;
      final id = prefix == null ? key : key.substring(prefix.length);
      entries[id] = _box.get(key)!;
    }
    return entries;
  }

  /// 迁移：升级前的键只有 rpid、没有 mid 维度，整箱数据身份不明。
  ///
  /// 只有这台设备的评论箱**还没有任何 scoped 键**（升级后没写过，也没导过
  /// 别的账号的数据）时，才把旧键一次性搬到当前账号名下（值不动、不丢数据），
  /// 并把归属记进 [legacyOwnerCacheKey]。箱里一旦已经有 scoped 数据，旧键再
  /// 归给现在打开页面的账号，就是把上一个账号的评论不可逆地错标到这个人名下
  /// （B3-02），此时保持旧键原样：登录账号看不到它，匿名态（`mid <= 0`）照旧读。
  void adoptLegacyKeys() {
    if (mid <= 0) return;
    final legacy = [
      for (final key in _box.keys)
        if (AccountScopedKey.isLegacy(key as String)) key,
    ];
    if (legacy.isEmpty) return;
    final owner = _meta.get(legacyOwnerCacheKey);
    if (owner is int) {
      if (owner != mid) return;
    } else if (_box.keys.any(
      (key) => !AccountScopedKey.isLegacy(key as String),
    )) {
      return;
    }
    final adopted = <String>[];
    for (final oldKey in legacy) {
      final value = _box.get(oldKey);
      final newKey = AccountScopedKey.reply(mid: mid, id: oldKey);
      if (value != null && !_box.containsKey(newKey)) {
        _box.put(newKey, value);
        adopted.add(newKey);
      }
      _box.delete(oldKey);
    }
    _meta.put(legacyOwnerCacheKey, mid);
    if (adopted.isNotEmpty) {
      // 迁移来的条目此前不参与 LRU 记账，补进顺序表尾部（不是队首）：
      // 否则下一次 `_evict` 会把它们当成最旧，优先删掉用户刚迁过来的数据。
      _saveRecency(_recency..addAll(adopted));
    }
  }

  /// [entries] 的键是 rpid 十进制串。
  Future<void> putAll(Map<String, Uint8List> entries) async {
    if (entries.isEmpty) return;
    final recency = _recency;
    final scoped = <String, Uint8List>{};
    for (final entry in entries.entries) {
      final key = AccountScopedKey.reply(mid: mid, id: entry.key);
      scoped[key] = entry.value;
      recency
        ..remove(key)
        ..add(key);
    }
    await _box.putAll(scoped);
    await _evict(recency);
  }

  Future<void> put(String id, Uint8List data) => putAll({id: data});

  Future<void> delete(String id) async {
    final key = AccountScopedKey.reply(mid: mid, id: id);
    await _box.delete(key);
    await _saveRecency(_recency..remove(key));
  }

  /// 只清当前账号的缓存，别的账号不受影响。
  Future<void> clear() async {
    final keys = [
      for (final key in _box.keys)
        if (_visible(key as String)) key,
    ];
    if (keys.isEmpty) return;
    await _box.deleteAll(keys);
    await _saveRecency(_recency..removeWhere(keys.contains));
  }

  Future<void> _evict(List<String> recency) async {
    final existing = _box.keys.cast<String>().toSet();
    recency.removeWhere((key) => !existing.contains(key));
    // 顺序表里没有的键（旧版本写入、迁移遗留）没有可靠的写入时间，追加到
    // 队尾而不是插队首：宁可晚一轮淘汰，也不把用户数据当「最旧」优先删掉。
    for (final key in existing) {
      if (!recency.contains(key)) recency.add(key);
    }
    // 上限按账号算：只淘汰本账号自己的最旧条目，别的账号的缓存不陪葬。
    final mine = [
      for (final key in recency)
        if (_visible(key)) key,
    ];
    while (mine.length > capacity) {
      final key = mine.removeAt(0);
      recency.remove(key);
      await _box.delete(key);
    }
    await _saveRecency(recency);
  }
}
