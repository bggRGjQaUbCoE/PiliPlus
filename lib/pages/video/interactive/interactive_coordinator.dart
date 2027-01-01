import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/story_item.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_graph.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_progress_store.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_session.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// 剧情面板（进度回溯 / 分支图）。
enum SteinPanel { history, graph }

/// 拉取互动节点的可注入入口（便于测试）。
typedef SteinNodeFetch = Future<(EdgeInfoData?, int, String)> Function(
  String bvid,
  int graphVersion, {
  int? edgeId,
});

/// 互动视频协调器：节点加载、变量推进、播放完成驱动、回溯。
///
/// 时序（关键）：
/// 1. [enterNode] 只负责「取节点 → 合并变量 → 规划」，绝不立刻跳走：
///    每个互动节点本身就是一段视频（自己的 cid），必须先播完；
/// 2. 播放器上报 completion → [onPlaybackCompleted]：
///    - 用户选择节点：展示选项（并按 pause_video 暂停）；
///    - 自动节点（type=0）：推进 [kMaxAutoAdvanceDepth] 内的单步跳转；
///    - 叶子节点：展示结束态。
/// 3. 每次跳转前先在变量副本上执行 native_action，切换分 P 成功后才提交，
///    失败则回滚到点击前的快照（不会出现「变量变了但没跳转」）。
class InteractiveCoordinator {
  InteractiveCoordinator({
    required this.onSwitchPart,
    required this.getBvid,
    required this.getGraphVersion,
    required this.onShowQuestion,
    required this.onHideQuestion,
    this.onPausePlayer,
    this.onResumePlayer,
    this.isPlaying,
    this.onReplaySegment,
    this.onHideControls,
    required this.fetchNode,
    this.loadGraph,
    this.saveGraph,
    this.loadProgress,
    this.saveProgress,
    this.clearProgress,
  }) {
    onCountdownEnd = _submitDefault;
  }

  /// 切换分 P（返回是否成功）。
  final Future<bool> Function(int cid, String? title) onSwitchPart;

  /// 当前稿件 bvid。
  final String Function() getBvid;

  /// 当前 graph_version（null 表示非互动视频）。
  final int? Function() getGraphVersion;

  /// 通知 UI 展示互动层。
  final void Function() onShowQuestion;

  /// 通知 UI 隐藏互动层（切换分 P 时用，避免旧选项残留）。
  final void Function() onHideQuestion;

  /// 暂停播放器（pause_video=1 时）。
  final void Function()? onPausePlayer;

  /// 关闭剧情面板后恢复播放（仅当打开面板前正在播放）。
  final void Function()? onResumePlayer;

  /// 当前播放器是否正在播放（可选）。
  final bool Function()? isPlaying;

  /// 重播当前片段（seek 到 0 并播放）。
  final VoidCallback? onReplaySegment;

  /// 打开剧情面板时隐藏播放器控制栏。
  final VoidCallback? onHideControls;

  /// 节点拉取实现（必填，便于测试注入与解耦网络层）。
  final SteinNodeFetch fetchNode;

  /// 已探索分支图加载（可选；为空则每次从空白开始）。
  final InteractiveGraph Function()? loadGraph;

  /// 已探索分支图保存（可选）。
  final void Function(InteractiveGraph graph)? saveGraph;

  /// 本地互动进度存档（可选）。
  final InteractiveProgressData? Function()? loadProgress;
  final void Function(InteractiveProgressData data)? saveProgress;
  final void Function()? clearProgress;

  /// 变量会话。
  InteractiveSession session = InteractiveSession();

  /// 已探索分支图（flowchart 数据）。
  InteractiveGraph graph = InteractiveGraph();

  /// 当前节点。
  EdgeInfoData? currentNode;

  /// 当前节点的规划结果。
  NodePlan? currentPlan;

  /// UI 状态。
  final Rx<SteinUiState> uiState = Rx<SteinUiState>(const SteinUiState.idle());

  /// 回溯栈（每个已到达节点一条，UI 可据此渲染「进度回溯」）。
  final RxList<InteractiveCheckpoint> history = <InteractiveCheckpoint>[].obs;

  /// 当前打开的剧情面板（null = 关闭；底栏「剧情」按钮与浮层共用）。
  final Rx<SteinPanel?> panel = Rx<SteinPanel?>(null);

  /// 互动层是否可见。
  ///
  /// `uiState` 在节点拉取完成时就会变成 question/autoWaiting，但选项必须等
  /// **本段视频播放完成**（或失败需要重试）才允许出现，故另设此开关。
  final RxBool overlayVisible = false.obs;

  /// 变量快照变化计数（驱动计分板 HUD 刷新）。
  final RxInt varsRevision = 0.obs;

  /// 是否强制显示创作者隐藏的变量（is_show == 0），默认关闭，仅当前会话记忆。
  final RxBool showHiddenVars = false.obs;

  /// 分支图数据变化计数（驱动分支图重排与重新定位）。
  final RxInt graphRevision = 0.obs;

  int _generation = 0;
  bool _switching = false;

  /// 当前分 P 是否已播放完成（决定节点就绪后是否立刻展示/推进）。
  bool _segmentCompleted = false;

  /// 正在进入但尚未成功的 edge_id（失败重试用）。
  int? _pendingEdgeId;

  /// 当前分P播放位置（毫秒），用于自动存档与恢复。
  int _lastPositionMs = 0;
  int _lastSavedPosMs = 0;

  /// 自动跳转的「选项 + 变量签名」集合，用于环图保护。
  final Set<String> _visitedSigs = <String>{};
  int _autoDepth = 0;

  /// 本段视频的播放完成事件是否已处理（防止播放器重复上报导致重复展示/重启倒计时）。
  bool _completionHandled = false;

  /// 通过 start_time_r 提前展示选项后置位（拖回触发点前需自动收起）。
  bool _earlyShown = false;

  /// 同一视频会话内记住用户上次选择的剧情面板 Tab。
  SteinPanel? _lastPanel;

  /// 倒计时暂挂（回溯面板打开等 UI 交互期间不计时）。
  bool _countdownHeld = false;
  bool _resumeOnClose = false;

  Timer? _countdownTimer;

  /// 倒计时剩余毫秒（0 表示不倒计时）。
  final RxInt countdownMs = 0.obs;

  /// 倒计时结束回调（默认提交默认项）。
  VoidCallback? onCountdownEnd;

  final RxBool loadFailed = false.obs;
  String? lastError;

  /// 是否允许时间回溯：路径中没有节点声明禁止回溯（no_backtracking），
  /// 且栈里存在上一节点。
  bool get canBacktrack =>
      history.length > 1 &&
      !history.any((InteractiveCheckpoint cp) => cp.noBacktracking);

  int get _nextGen => ++_generation;

  /// 开启一次新的互动会话（换稿 / 重进页面）。
  void initSession() {
    _generation++;
    _stopCountdown();
    session = InteractiveSession();
    graph = loadGraph?.call() ?? InteractiveGraph();
    currentNode = null;
    currentPlan = null;
    _switching = false;
    _segmentCompleted = false;
    _completionHandled = false;
    _earlyShown = false;
    _lastPanel = null;
    _pendingEdgeId = null;
    _visitedSigs.clear();
    _autoDepth = 0;
    _countdownHeld = false;
    _resumeOnClose = false;
    panel.value = null;
    history.clear();
    showHiddenVars.value = false;
    _lastPositionMs = 0;
    _lastSavedPosMs = 0;
    loadFailed.value = false;
    lastError = null;
    _hide();
    uiState.value = const SteinUiState.idle();
    varsRevision.value++;
    graphRevision.value++;
  }

  void dispose() {
    _generation++;
    _switching = false;
    _stopCountdown();
    _completionHandled = false;
    _hide();
    panel.value = null;
    // 离开互动视频/关闭页面：保存进度并清空回溯历史，避免浮层入口残留到普通视频。
    _saveProgress();
    history.clear();
  }

  void _saveProgress() {
    final int? gv = getGraphVersion();
    final int? edgeId = currentNode?.edgeId;
    if (gv == null || edgeId == null || saveProgress == null) {
      return;
    }
    final InteractiveProgressData data = InteractiveProgressData(
      edgeId: edgeId,
      cid: history.lastOrNull?.cid,
      positionMs: _lastPositionMs,
      history: history
          .map((InteractiveCheckpoint cp) => cp.toJson())
          .toList(growable: false),
      vars: session.snapshot(),
    );
    _lastSavedPosMs = _lastPositionMs;
    saveProgress!(data);
  }

  void _clearSavedProgress() {
    _lastPositionMs = 0;
    _lastSavedPosMs = 0;
    clearProgress?.call();
  }

  /// 展示互动层（选项 / 失败重试 / 结束态）。
  void _show() {
    overlayVisible.value = true;
    onShowQuestion();
  }

  /// 隐藏互动层（切换分 P 时用，避免旧选项残留）。
  void _hide() {
    overlayVisible.value = false;
    onHideQuestion();
  }

  Future<(EdgeInfoData?, int, String)> _fetch(
    String bvid,
    int graphVersion, {
    int? edgeId,
  }) {
    return fetchNode(bvid, graphVersion, edgeId: edgeId);
  }

  /// 进入 [edgeId] 对应的节点（null 表示起始节点）。
  ///
  /// [cid] 为刚刚切换到的分P（用于回溯记录）；不传则取节点的 current_cid。
  Future<bool> enterNode(int? edgeId, {int? cid}) async {
    final int? gv = getGraphVersion();
    if (gv == null) {
      return false;
    }
    final int gen = _nextGen;
    _stopCountdown();
    _pendingEdgeId = edgeId;
    // 进入新节点先收起旧浮层（并同步 onHideQuestion），避免旧选项/错误层残留。
    _hide();
    uiState.value = const SteinUiState.loading();
    loadFailed.value = false;

    (EdgeInfoData?, int, String) res;
    try {
      res = await _fetch(getBvid(), gv, edgeId: edgeId);
    } catch (e) {
      res = (null, -1, e.toString());
    }
    final (EdgeInfoData? data, int code, String msg) = res;
    if (gen != _generation) {
      return false;
    }
    if (code != 0 || data == null) {
      _fail('互动节点加载失败(code $code)：$msg');
      return false;
    }
    _pendingEdgeId = null;
    currentNode = data;
    session.mergeHiddenVars(data.hiddenVars);
    varsRevision.value++;
    final NodePlan plan = planNode(data, session);
    currentPlan = plan;
    if (plan.isStalled) {
      _fail(plan.stallReason!);
      return false;
    }
    _pushCheckpoint(data, cid ?? data.currentCid);
    _recordGraph(data, cid ?? data.currentCid);
    _lastPositionMs = 0;
    _lastSavedPosMs = 0;
    _saveProgress();
    _applyPlan(data, plan);
    return true;
  }

  /// 按规划结果落状态；若当前分 P 已播完则立即展示/推进。
  void _applyPlan(EdgeInfoData node, NodePlan plan) {
    if (plan.needUserChoice) {
      uiState.value = SteinUiState.question(node: node, plan: plan);
      if (_segmentCompleted) {
        showQuestion();
      }
      return;
    }
    if (plan.autoChoice != null) {
      // 自动节点（type=0）/ 全员不可见节点：等本段视频播完再推进。
      uiState.value = SteinUiState.autoWaiting(node: node, plan: plan);
      if (_segmentCompleted) {
        unawaited(_advanceAuto());
      }
      return;
    }
    if (node.isLeaf) {
      uiState.value = const SteinUiState.leaf();
      if (_segmentCompleted) {
        _show();
      }
      return;
    }
    _fail('互动节点无可用分支');
  }

  void _pushCheckpoint(EdgeInfoData node, int? cid) {
    final List<StoryItem> storyList = node.storyList ?? const <StoryItem>[];
    // 服务端会回传已走过的路径（含封面），用它补齐历史里的缩略图。
    for (int i = 0; i < history.length; i++) {
      final InteractiveCheckpoint old = history[i];
      if (old.cover?.trim().isNotEmpty == true) {
        continue;
      }
      final String? cover =
          _coverOf(storyList, old.cid, old.edgeId) ?? _screenshotCover(old.cid);
      if (cover != null) {
        history[i] = old.copyWith(cover: cover);
      }
    }
    final InteractiveCheckpoint cp = InteractiveCheckpoint(
      edgeId: node.edgeId,
      cid: cid,
      title: node.title,
      cover: _coverOf(storyList, cid, node.edgeId) ?? _screenshotCover(cid),
      vars: session.snapshot(),
      noBacktracking: node.noBacktracking,
    );
    if (history.isNotEmpty && history.last.edgeId == cp.edgeId) {
      history[history.length - 1] = cp;
    } else {
      history.add(cp);
    }
  }

  /// 从 story_list 中找出对应节点的封面。
  static String? _coverOf(List<StoryItem> storyList, int? cid, int? edgeId) {
    for (final StoryItem item in storyList) {
      if (cid != null && item.cid == cid) {
        final String? cover = _nonEmptyCover(item.cover);
        if (cover != null) {
          return cover;
        }
      }
    }
    for (final StoryItem item in storyList) {
      if (edgeId != null && item.edgeId == edgeId) {
        final String? cover = _nonEmptyCover(item.cover);
        if (cover != null) {
          return cover;
        }
      }
    }
    // A singleton story_list usually describes the root path entry. Do not
    // reuse its cover for an unrelated branch node.
    return null;
  }

  static String? _nonEmptyCover(String? cover) {
    return cover?.trim().isNotEmpty == true ? cover : null;
  }

  /// 分P的服务端截图地址。
  ///
  /// 服务端的 `story_list` 常常只回传根节点（分支节点的 cover 为空），
  /// 但每个分P的截图地址是固定的：`bfs/steins-gate/{cid}_screenshot.jpg`
  /// （根节点 story_list 里的 cover 正是这个地址）。所以分支节点用 cid 拼出来；
  /// 若该分P没有截图，请求会 404，由缩略图的错误占位兜底。
  static String? _screenshotCover(int? cid) {
    if (cid == null) {
      return null;
    }
    return 'https://i0.hdslb.com/bfs/steins-gate/${cid}_screenshot.jpg';
  }

  void _recordGraph(EdgeInfoData node, int? cid) {
    final int? edgeId = node.edgeId;
    if (edgeId == null) {
      return;
    }
    final InteractiveCheckpoint? cp = history.lastOrNull;
    graph.recordNode(
      edgeId: edgeId,
      cid: cid,
      title: node.title,
      cover: cp?.cover,
      depth: history.isEmpty ? 0 : history.length - 1,
      vars: session.snapshot(),
      leaf: node.isLeaf,
    );
    final List<Choice>? choices = node.edges?.questions?.firstOrNull?.choices;
    if (choices != null && choices.isNotEmpty) {
      graph.recordBranches(edgeId, <GraphChoice>[
        for (final Choice c in choices)
          if (c.id != null)
            GraphChoice(
              id: c.id!,
              cid: c.cid,
              option: c.option ?? c.title,
              condition: c.condition,
              nativeAction: c.nativeAction,
              hidden: c.isHidden,
              available: session.isChoiceAvailable(c),
            ),
      ]);
    }
    saveGraph?.call(graph);
    graphRevision.value++;
  }

  /// 播放器上报「本段播放完成」。
  ///
  /// 返回 true 表示已被互动逻辑接管（调用方应跳过普通连播逻辑）。
  bool onPlaybackCompleted() {
    if (getGraphVersion() == null) {
      return false;
    }
    if (_completionHandled) {
      return true;
    }
    _completionHandled = true;
    _segmentCompleted = true;
    switch (uiState.value) {
      case SteinQuestion():
        showQuestion();
      case SteinAutoWaiting():
        unawaited(_advanceAuto());
      case SteinLeaf():
        _clearSavedProgress();
        _show();
      case SteinError():
        _show();
      case SteinIdle():
      case SteinLoading():
        // 节点仍在加载：先抑制普通连播，等加载完成后由 _applyPlan 兜底。
        break;
    }
    return true;
  }

  /// 播放器开始/恢复播放本段（例如用户回拖重看）：重置本段完成标记，
  /// 使再次播完后能重新触发选项展示/自动推进。
  void onPlaybackStarted() {
    if (_segmentCompleted || _completionHandled) {
      _segmentCompleted = false;
      _completionHandled = false;
    }
  }

  /// 播放进度上报：支持 question.start_time_r 提前展示 / 拖回触发点前自动收起。
  void onPlaybackPosition(Duration position, {Duration? totalDuration}) {
    _lastPositionMs = position.inMilliseconds;
    if ((_lastPositionMs - _lastSavedPosMs).abs() >= 2000) {
      _saveProgress();
    }
    final SteinUiState state = uiState.value;
    if (state is! SteinQuestion || _switching) {
      return;
    }
    final int startMs = state.plan.question?.startTimeR ?? 0;
    final int totalMs = totalDuration?.inMilliseconds ?? 0;
    if (startMs <= 0 || totalMs <= 0 || startMs >= totalMs) {
      return;
    }
    final int triggerMs = math.max(0, totalMs - startMs);
    final int posMs = position.inMilliseconds;
    if (posMs >= triggerMs) {
      if (!overlayVisible.value && !_completionHandled) {
        _earlyShown = true;
        showQuestion();
      } else if (overlayVisible.value) {
        _earlyShown = true;
      }
    } else if (_earlyShown && overlayVisible.value && !_completionHandled) {
      _earlyShown = false;
      _stopCountdown();
      _hide();
      _segmentCompleted = false;
      _completionHandled = false;
    }
  }

  /// 展示当前问题的选项层。
  void showQuestion() {
    final SteinUiState state = uiState.value;
    if (state is SteinQuestion) {
      uiState.refresh();
      if (!overlayVisible.value) {
        if (state.plan.question?.pauseVideo ?? true) {
          onPausePlayer?.call();
        }
        _startCountdownIfNeeded(state.plan);
      }
    }
    _show();
  }

  /// 重播本段（选项层右上角「重播」，区别于回到根节点的 restart）。
  void replayCurrentSegment() {
    _stopCountdown();
    _hide();
    _segmentCompleted = false;
    _completionHandled = false;
    _earlyShown = false;
    onReplaySegment?.call();
  }

  /// 自动节点单步推进（仅由播放完成驱动，避免连跳吞掉节点视频）。
  Future<void> _advanceAuto() async {
    if (_switching) {
      return;
    }
    final Choice? auto = currentPlan?.autoChoice;
    if (auto == null) {
      _fail('自动节点无可用分支');
      return;
    }
    if (_autoDepth >= kMaxAutoAdvanceDepth) {
      _fail('自动跳转超过 $kMaxAutoAdvanceDepth 层，已停止（疑似环图）');
      return;
    }
    final Map<String, double>? nextVars = session.tryApplyNativeAction(
      auto.nativeAction,
    );
    if (nextVars == null) {
      _fail('自动节点变量动作执行失败');
      return;
    }
    final String sig = '${auto.id}|${_sigVars(nextVars)}';
    if (_visitedSigs.contains(sig)) {
      _fail('检测到重复的自动分支，已停止（疑似环图）');
      return;
    }
    final int? cid = auto.cid;
    if (cid == null) {
      _fail('自动分支缺少 cid');
      return;
    }

    _switching = true;
    final int gen = _generation;
    _stopCountdown();
    _hide();
    bool ok;
    try {
      ok = await onSwitchPart(cid, auto.option ?? auto.title);
    } catch (e) {
      ok = false;
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return;
    }
    if (!ok) {
      // 变量尚未提交，无需回滚。
      _fail('切换分P失败(cid $cid)');
      _show();
      return;
    }
    // 切换成功后再登记分支签名与提交变量，失败重试不会被误判成环图。
    _visitedSigs.add(sig);
    final int? autoParent = currentNode?.edgeId;
    if (autoParent != null && auto.id != null) {
      graph.markTaken(autoParent, auto.id!);
    }
    session.commitVars(nextVars, action: auto.nativeAction);
    varsRevision.value++;
    _autoDepth++;
    _resetSegment();
    await enterNode(auto.id, cid: cid);
  }

  /// 用户选择某个选项。
  Future<void> selectChoice(Choice choice) async {
    if (_switching) {
      return;
    }
    _switching = true;
    _stopCountdown();
    // 二次校验：节点数据可能在展示期间被刷新。
    if (!session.isChoiceAvailable(choice)) {
      _switching = false;
      _fail('该选项当前不可用');
      _show();
      return;
    }
    final int? cid = choice.cid;
    if (cid == null) {
      _switching = false;
      _fail('选项缺少 cid');
      _show();
      return;
    }
    final Map<String, double> before = session.snapshot();
    final Map<String, double>? nextVars = session.tryApplyNativeAction(
      choice.nativeAction,
    );
    if (nextVars == null) {
      _switching = false;
      _fail('选项变量动作执行失败');
      _show();
      return;
    }

    _hide();
    _switching = true;
    final int gen = _generation;
    bool ok;
    try {
      ok = await onSwitchPart(cid, choice.option ?? choice.title);
    } catch (e) {
      ok = false;
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return;
    }
    if (!ok) {
      session.restoreSnapshot(before);
      _fail('切换分P失败(cid $cid)');
      _show();
      return;
    }
    final int? parentEdgeId = currentNode?.edgeId;
    if (parentEdgeId != null && choice.id != null) {
      graph.markTaken(parentEdgeId, choice.id!);
    }
    session.commitVars(nextVars, action: choice.nativeAction);
    varsRevision.value++;
    // 用户主动选择后开启新的路径：清空自动跳转的环图记录。
    _visitedSigs.clear();
    _autoDepth = 0;
    _resetSegment();
    await enterNode(choice.id, cid: cid);
  }

  /// 时间回溯到上一个节点（issue #2419）。
  Future<void> backtrack() async {
    if (!canBacktrack) {
      return;
    }
    await backtrackTo(history.length - 2);
  }

  /// 时间回溯到回溯栈中的第 [index] 个节点（进度回溯面板用）。
  ///
  /// 变量恢复到该节点的快照，栈中其后的节点被丢弃。
  Future<void> backtrackTo(int index) async {
    if (_switching ||
        !canBacktrack ||
        index < 0 ||
        index >= history.length - 1) {
      return;
    }
    final InteractiveCheckpoint cp = history[index];
    _switching = true;
    final int gen = _generation;
    _stopCountdown();
    _hide();
    final int? cid = cp.cid;
    bool ok = true;
    if (cid != null) {
      try {
        ok = await onSwitchPart(cid, cp.title);
      } catch (e) {
        ok = false;
      }
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return;
    }
    if (!ok) {
      // 切换失败：历史与变量保持原样，避免状态被提前破坏。
      _fail('回溯切换分P失败(cid $cid)');
      return;
    }
    closePanel(resumePlay: false);
    session.restoreSnapshot(cp.vars);
    varsRevision.value++;
    history.removeRange(index + 1, history.length);
    _visitedSigs.clear();
    _autoDepth = 0;
    _resetSegment();
    await enterNode(cp.edgeId, cid: cid);
  }

  /// 从头重新体验：回到首个节点并清空会话（叶子节点「重新体验」入口）。
  Future<void> restart() async {
    if (_switching) {
      return;
    }
    final InteractiveCheckpoint? first = history.firstOrNull;
    final int? startEdgeId = first?.edgeId;
    final int? startCid = first?.cid;
    _switching = true;
    final int gen = _generation;
    _stopCountdown();
    _hide();
    bool ok = true;
    if (startCid != null) {
      try {
        ok = await onSwitchPart(startCid, null);
      } catch (e) {
        ok = false;
      }
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return;
    }
    if (!ok) {
      // 切换失败：保留当前会话与历史，避免旧状态被提前清空。
      _fail('重播切换分P失败(cid $startCid)');
      return;
    }
    // 切换成功后再重建会话。
    _clearSavedProgress();
    initSession();
    await enterNode(startEdgeId, cid: startCid);
  }

  /// 恢复本地存档的节点/历史/变量/播放位置。
  Future<bool> restoreNode({
    required int edgeId,
    int? cid,
    required List<InteractiveCheckpoint> savedHistory,
    required Map<String, double> savedVars,
    required int positionMs,
  }) async {
    history.assignAll(savedHistory);
    final bool ok = await enterNode(edgeId, cid: cid);
    if (!ok) {
      return false;
    }
    session.restoreSnapshot(savedVars);
    if (history.isNotEmpty) {
      history[history.length - 1] = history.last.copyWith(vars: savedVars);
    }
    varsRevision.value++;
    _lastPositionMs = positionMs;
    _lastSavedPosMs = positionMs;
    _saveProgress();
    return true;
  }

  /// 分支图：跳转到已访问节点（恢复该节点变量快照）。
  Future<bool> jumpToNode(int edgeId) async {
    if (_switching) {
      return false;
    }
    final GraphNode? node = graph.nodes[edgeId];
    if (node == null) {
      return false;
    }
    _switching = true;
    final int gen = _generation;
    _stopCountdown();
    _hide();
    bool ok = true;
    final int? cid = node.cid;
    if (cid != null) {
      try {
        ok = await onSwitchPart(cid, node.title);
      } catch (e) {
        ok = false;
      }
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return false;
    }
    if (!ok) {
      _fail('分支图切换分P失败(cid $cid)');
      return false;
    }
    closePanel(resumePlay: false);
    session.restoreSnapshot(<String, double>{...node.vars});
    varsRevision.value++;
    history.clear();
    _visitedSigs.clear();
    _autoDepth = 0;
    _resetSegment();
    await enterNode(edgeId, cid: cid);
    return true;
  }

  /// 分支图：走一条「未走过的分支」。
  ///
  /// 恢复父节点快照 → 执行该选项 native_action → 切分P → 进入目标节点。
  Future<bool> jumpToChoice(int parentEdgeId, GraphChoice choice) async {
    if (_switching) {
      return false;
    }
    final GraphNode? parent = graph.nodes[parentEdgeId];
    if (parent == null) {
      return false;
    }
    final int? cid = choice.cid;
    if (cid == null) {
      _fail('该分支缺少 cid');
      return false;
    }
    _switching = true;
    final int gen = _generation;
    _stopCountdown();
    _hide();
    session.restoreSnapshot(<String, double>{...parent.vars});
    final Map<String, double>? nextVars = session.tryApplyNativeAction(
      choice.nativeAction,
    );
    if (nextVars == null) {
      if (gen == _generation) {
        _switching = false;
      }
      _fail('该分支变量动作执行失败');
      return false;
    }
    bool ok;
    try {
      ok = await onSwitchPart(cid, choice.option);
    } catch (e) {
      ok = false;
    }
    if (gen == _generation) {
      _switching = false;
    }
    if (gen != _generation) {
      return false;
    }
    if (!ok) {
      _fail('分支图切换分P失败(cid $cid)');
      return false;
    }
    closePanel(resumePlay: false);
    session.commitVars(nextVars, action: choice.nativeAction);
    varsRevision.value++;
    graph.markTaken(parentEdgeId, choice.id);
    history.clear();
    _visitedSigs.clear();
    _autoDepth = 0;
    _resetSegment();
    await enterNode(choice.id, cid: cid);
    return true;
  }

  /// 重新加载当前（或目标）节点。
  Future<void> retry() async {
    await enterNode(_pendingEdgeId ?? currentNode?.edgeId);
  }

  void _fail(String message) {
    lastError = message;
    loadFailed.value = true;
    uiState.value = SteinUiState.error(message);
    if (kDebugMode) {
      debugPrint('[InteractiveCoordinator] $message');
    }
    _show();
  }

  void _startCountdownIfNeeded(NodePlan plan) {
    _stopCountdown();
    final Duration? countdown = plan.question?.countdown;
    if (countdown == null) {
      countdownMs.value = 0;
      return;
    }
    countdownMs.value = countdown.inMilliseconds;
    _countdownTimer = Timer.periodic(const Duration(milliseconds: 100), (
      Timer timer,
    ) {
      if (_countdownHeld) {
        return;
      }
      countdownMs.value -= 100;
      if (countdownMs.value <= 0) {
        countdownMs.value = 0;
        _stopCountdown();
        onCountdownEnd?.call();
      }
    });
  }

  /// 倒计时结束：提交默认项；无合法默认项则保持等待（不误跳）。
  void _submitDefault() {
    final SteinUiState state = uiState.value;
    if (state is! SteinQuestion) {
      return;
    }
    final Choice? fallback = state.plan.defaultChoice;
    if (fallback == null) {
      if (kDebugMode) {
        debugPrint('[InteractiveCoordinator] 倒计时结束但无默认项，保持等待');
      }
      return;
    }
    unawaited(selectChoice(fallback));
  }

  void _stopCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _countdownHeld = false;
  }

  /// 新的一段视频开始：重置「本段播放完成」状态。
  void _resetSegment() {
    _segmentCompleted = false;
    _completionHandled = false;
    _earlyShown = false;
  }

  /// 打开/切换剧情面板（底栏「剧情」按钮调用）。
  void openPanel(SteinPanel target) {
    if (panel.value == target) {
      closePanel();
      return;
    }
    _resumeOnClose = isPlaying?.call() ?? false;
    panel.value = target;
    _lastPanel = target;
    holdCountdown();
    onPausePlayer?.call();
    onHideControls?.call();
  }

  /// 面板 Tab 切换（进度回溯 / 分支图），并记忆上次 Tab。
  void selectPanel(SteinPanel target) {
    if (panel.value == target) {
      return;
    }
    panel.value = target;
    _lastPanel = target;
  }

  void toggleBacktrackPanel() => togglePanel();

  /// 底栏「进度回溯」按钮：开/关回溯面板。
  void togglePanel() {
    if (panel.value != null) {
      closePanel();
    } else {
      openPanel(SteinPanel.history);
    }
  }

  void closePanel({bool resumePlay = true}) {
    if (panel.value == null) {
      return;
    }
    panel.value = null;
    final bool resume = resumePlay && _resumeOnClose;
    _resumeOnClose = false;
    resumeCountdown();
    if (resume) {
      onResumePlayer?.call();
    }
  }

  /// 暂挂倒计时（回溯面板打开等 UI 操作期间调用）。
  void holdCountdown() {
    _countdownHeld = true;
  }

  /// 恢复倒计时。
  void resumeCountdown() {
    _countdownHeld = false;
  }

  /// 计分板 HUD 数据：仅 is_show == 1 的变量。
  List<({String label, String value, double raw})> get visibleVars {
    final List<({String label, String value, double raw})> list =
        <({String label, String value, double raw})>[];
    for (final meta in session.varMeta.values) {
      if (!meta.isShow) {
        continue;
      }
      final String key = meta.key;
      final double raw = session.vars[key] ?? 0;
      final String? name = meta.name?.trim();
      list.add((
        label: name != null && name.isNotEmpty ? name : key,
        value: _formatVar(raw),
        raw: raw,
      ));
    }
    return list;
  }

  /// 是否存在创作者隐藏的变量。
  bool get hasHiddenVars => session.hasHiddenVars;

  /// 切换「显示隐藏变量」开关。
  void toggleShowHiddenVars() => showHiddenVars.value = !showHiddenVars.value;

  static String _formatVar(double v) {
    if (!v.isFinite) {
      return '--';
    }
    if (v == v.roundToDouble()) {
      return v.round().toString();
    }
    return v
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'.$'), '');
  }

  /// 变量签名（有序），用于环图检测。
  static String _sigVars(Map<String, double> vars) {
    final List<String> keys = vars.keys.toList()..sort();
    return keys.map((String k) => '$k=${vars[k]}').join('&');
  }
}

/// 回溯检查点。
class InteractiveCheckpoint {
  final int? edgeId;
  final int? cid;
  final String? title;

  /// 节点封面（进度回溯缩略图，可能为 null）。
  final String? cover;
  final Map<String, double> vars;

  /// 该节点是否声明禁止回溯（no_backtracking）。
  final bool noBacktracking;

  const InteractiveCheckpoint({
    this.edgeId,
    this.cid,
    this.title,
    this.cover,
    required this.vars,
    this.noBacktracking = false,
  });

  InteractiveCheckpoint copyWith({String? cover, Map<String, double>? vars}) =>
      InteractiveCheckpoint(
        edgeId: edgeId,
        cid: cid,
        title: title,
        cover: cover ?? this.cover,
        vars: vars ?? this.vars,
        noBacktracking: noBacktracking,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'edge_id': edgeId,
    'cid': cid,
    'title': title,
    'cover': cover,
    'vars': vars,
    'no_backtracking': noBacktracking,
  };

  factory InteractiveCheckpoint.fromJson(dynamic json) {
    final Map<String, dynamic> m = json is Map
        ? <String, dynamic>{
            for (final MapEntry e in json.entries) e.key.toString(): e.value,
          }
        : <String, dynamic>{};
    final Map<String, double> vars = <String, double>{};
    final dynamic rawVars = m['vars'];
    if (rawVars is Map) {
      for (final MapEntry e in rawVars.entries) {
        final dynamic v = e.value;
        if (v is num) {
          vars[e.key.toString()] = v.toDouble();
        } else if (v is String) {
          final double? d = double.tryParse(v);
          if (d != null) vars[e.key.toString()] = d;
        }
      }
    }
    return InteractiveCheckpoint(
      edgeId: _asInt(m['edge_id']),
      cid: _asInt(m['cid']),
      title: m['title'] is String ? m['title'] as String : null,
      cover: m['cover'] is String ? m['cover'] as String : null,
      vars: vars,
      noBacktracking: m['no_backtracking'] == true,
    );
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }
}

/// 互动层的 UI 状态。
sealed class SteinUiState {
  const SteinUiState();

  const factory SteinUiState.idle() = SteinIdle;

  const factory SteinUiState.loading() = SteinLoading;

  /// 用户选择节点（已就绪，等分 P 播完展示）。
  const factory SteinUiState.question({
    required EdgeInfoData node,
    required NodePlan plan,
  }) = SteinQuestion;

  /// 自动节点（已就绪，等分 P 播完推进）。
  const factory SteinUiState.autoWaiting({
    required EdgeInfoData node,
    required NodePlan plan,
  }) = SteinAutoWaiting;

  /// 叶子/结局节点。
  const factory SteinUiState.leaf() = SteinLeaf;

  const factory SteinUiState.error(String message) = SteinError;

  bool get isQuestion => this is SteinQuestion;
}

class SteinIdle extends SteinUiState {
  const SteinIdle();
}

class SteinLoading extends SteinUiState {
  const SteinLoading();
}

class SteinQuestion extends SteinUiState {
  final EdgeInfoData node;
  final NodePlan plan;

  const SteinQuestion({required this.node, required this.plan});
}

class SteinAutoWaiting extends SteinUiState {
  final EdgeInfoData node;
  final NodePlan plan;

  const SteinAutoWaiting({required this.node, required this.plan});
}

class SteinLeaf extends SteinUiState {
  const SteinLeaf();
}

class SteinError extends SteinUiState {
  final String message;

  const SteinError(this.message);
}
