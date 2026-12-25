import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/pages/creator_center/controller.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 创作中心：按 PiliPlus 现有卡片风格分组展示，稿件 / 合集 / 数据 / 写操作分 Tab 管理。
class CreatorCenterPage extends StatefulWidget {
  const CreatorCenterPage({super.key});

  @override
  State<CreatorCenterPage> createState() => _CreatorCenterPageState();
}

class _CreatorCenterPageState extends State<CreatorCenterPage> {
  final CreatorCenterController controller = Get.putOrFind(
    CreatorCenterController.new,
  );

  static const _metrics = <(String, String, String?, IconData)>[
    ('播放', 'total_click', 'incr_click', Icons.play_arrow_rounded),
    ('新增粉丝', 'total_fans', 'incr_fans', Icons.person_add_alt_1),
    ('获赞', 'total_like', 'inc_like', Icons.thumb_up_alt_outlined),
    ('收藏', 'total_fav', 'inc_fav', Icons.star_border_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Localizations(
      locale: const Locale('zh', 'CN'),
      delegates: GlobalMaterialLocalizations.delegates,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('创作中心'),
          actions: [
            IconButton(
              tooltip: '刷新',
              onPressed: controller.queryAll,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Obx(() {
          if (controller.loading.value) {
            return const Center(child: CircularProgressIndicator());
          }
          if (controller.errorMsg.value.isNotEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(controller.errorMsg.value),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: controller.queryAll,
                    child: const Text('重试'),
                  ),
                ],
              ),
            );
          }
          return DefaultTabController(
            length: 5,
            child: Column(
              children: [
                TabBar(
                  labelColor: Theme.of(context).colorScheme.primary,
                  tabs: const [
                    Tab(text: '概览'),
                    Tab(text: '稿件'),
                    Tab(text: '合集'),
                    Tab(text: '数据'),
                    Tab(text: '管理'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _overviewTab(),
                      _archivesTab(),
                      _seasonsTab(),
                      _analyticsTab(),
                      _manageTab(),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  // ------------------------------------------------------------- 概览

  Widget _overviewTab() {
    final data = controller.overview.value ?? const <String, dynamic>{};
    return RefreshIndicator(
      onRefresh: controller.queryAll,
      child: ListView(
        padding: const EdgeInsets.all(Style.safeSpace),
        children: [_metricsCard(data), _trendCard()],
      ),
    );
  }

  Widget _metricsCard(Map<String, dynamic> data) {
    return _card(
      title: '核心数据',
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.9,
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        children: _metrics.map((m) {
          final total = _fmt(data[m.$2]);
          final inc = m.$3 == null ? null : _fmt(data[m.$3]);
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.onInverseSurface.withValues(alpha: 0.08),
              borderRadius: Style.mdRadius,
            ),
            child: Row(
              spacing: 10,
              children: [
                Icon(m.$4, color: Theme.of(context).colorScheme.secondary),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        total,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        m.$1,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                      if (inc != null && inc != '—')
                        Text(
                          '较昨日 +$inc',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.secondary,
                              ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _trendCard() {
    final list = controller.trendList.value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    final rows = list.reversed.take(14).toList().reversed;
    final values = list
        .map((e) => (e is Map ? e['total_inc'] : null))
        .map((e) => e is num ? e.toDouble() : 0.0)
        .toList();
    final max = values.fold<double>(0, (a, b) => a > b ? a : b);
    return _card(
      title: '近 30 天播放趋势',
      child: SizedBox(
        height: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: rows.map((e) {
            final inc = e is Map
                ? (e['total_inc'] as num?)?.toDouble() ?? 0
                : 0.0;
            final h = max <= 0 ? 4.0 : 4.0 + 108 * inc / max;
            return Expanded(
              child: Tooltip(
                message:
                    '${e is Map ? e['date_key'] ?? '' : ''}：${_fmt(e is Map ? e['total_inc'] : null)}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Container(
                    height: h,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- 稿件

  Widget _archivesTab() {
    final audits = _list(controller.archives.value?['arc_audits']);
    if (audits.isEmpty) return _emptyPage('暂无稿件');
    return ListView(
      padding: const EdgeInsets.all(Style.safeSpace),
      children: [
        _card(
          title: '稿件（${audits.length}）',
          child: Column(
            children: audits.map(_archiveRow).toList(),
          ),
        ),
      ],
    );
  }

  Widget _archiveRow(dynamic item) {
    final arc = _map(item is Map ? item['Archive'] : null);
    final stat = _map(item is Map ? item['stat'] : null);
    final bvid = arc['bvid']?.toString();
    final cover =
        arc['cover']?.toString() ??
        arc['pic']?.toString() ??
        controller.archiveCovers.value?[bvid];
    final status =
        arc['state_desc']?.toString().trim() ??
        (item is Map ? item['typename']?.toString() : null) ??
        '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          NetworkImgLayer(src: cover, width: 120, height: 72),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  arc['title']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _statChip(Icons.play_arrow_rounded, stat['view']),
                    _statChip(Icons.subtitles_outlined, stat['danmaku']),
                    _statChip(Icons.comment_outlined, stat['reply']),
                    _statChip(Icons.star_border_rounded, stat['favorite']),
                  ],
                ),
                if (status.isNotEmpty || arc['duration'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      [
                        if (status.isNotEmpty) status,
                        if (arc['duration'] != null)
                          DurationUtils.formatDuration(arc['duration']),
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statChip(IconData icon, dynamic value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Icon(
          icon,
          size: 13,
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.8),
        ),
        Text(
          _fmt(value),
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- 合集

  Widget _seasonsTab() {
    final seasons = _list(controller.seasons.value?['seasons']);
    if (seasons.isEmpty) return _emptyPage('暂无合集');
    return ListView(
      padding: const EdgeInsets.all(Style.safeSpace),
      children: [
        _card(
          title: '合集（${seasons.length}）',
          child: Column(children: seasons.map(_seasonRow).toList()),
        ),
      ],
    );
  }

  Widget _seasonRow(dynamic item) {
    final raw = _map(item);
    final season = _map(item is Map ? item['season'] : null);
    final stat = _map(item is Map ? item['seasonStat'] : null);
    final sectionsRaw = _map(item is Map ? item['sections'] : null);
    final sections = _list(sectionsRaw['sections'] ?? sectionsRaw);
    final epCount =
        stat['vt'] ??
        sections.fold<int>(
          0,
          (sum, e) => sum + ((_map(e)['episodes'] as num?)?.toInt() ?? 0),
        );
    final title =
        season['title']?.toString() ?? raw['title']?.toString() ?? '未命名合集';
    final desc = season['desc']?.toString() ?? raw['desc']?.toString() ?? '';
    final cover = season['cover']?.toString() ?? raw['cover']?.toString();
    final id = int.tryParse(
      '${season['id'] ?? season['season_id'] ?? raw['season_id'] ?? ''}',
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          NetworkImgLayer(
            src: cover,
            width: 120,
            height: 72,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  children: [
                    _statChip(Icons.playlist_play_rounded, epCount),
                    _statChip(Icons.play_arrow_rounded, stat['view']),
                  ],
                ),
                if (desc.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (id != null && id > 0)
            IconButton(
              tooltip: '删除合集',
              onPressed: () => _confirmDeleteSeason(id),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- 数据

  Widget _analyticsTab() {
    final hasData = [
      controller.dist.value,
      controller.portrayal.value,
      controller.rating.value,
      controller.earnings.value,
    ].any((e) => e != null && (e as Map).isNotEmpty);
    if (!hasData) return _emptyPage('暂无创作数据');
    return ListView(
      padding: const EdgeInsets.all(Style.safeSpace),
      children: [
        _audienceCard(),
        _portrayalCard(),
        _ratingCard(),
        _earningsCard(),
      ],
    );
  }

  Widget _audienceCard() {
    final dist = controller.dist.value;
    if (dist == null || dist.isEmpty) return const SizedBox.shrink();
    final base = _map(dist['viewer_base']);
    final fan = _map(base['fan']);
    final guest = _map(base['not_fan']);
    final area = _map(dist['viewer_area']);
    final regionFan = _firstRegion(area['fan']);
    final regionGuest = _firstRegion(area['not_fan']);
    final platform = _topPlatform(fan) ?? _topPlatform(guest);
    final rows = <Widget>[
      _infoRow('粉丝观众', _genderText(fan)),
      _infoRow('路人观众', _genderText(guest)),
      if (regionFan != null) _infoRow('粉丝主要地域', regionFan),
      if (regionGuest != null) _infoRow('路人主要地域', regionGuest),
      if (platform != null) _infoRow('主要播放端', platform),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return _card(
      title: '观众分布',
      child: Column(children: rows),
    );
  }

  Widget _portrayalCard() {
    final p = controller.portrayal.value;
    if (p == null || p.isEmpty) return const SizedBox.shrink();
    final gender = _map(p['fans_gender']);
    final age = _map(p['fans_age']);
    final activity = _list(p['fans_activity']);
    const ageLabels = ['18 岁以下', '18-24 岁', '25-34 岁', '35 岁以上'];
    const ageKeys = ['age_one', 'age_two', 'age_three', 'age_four'];
    final ageParts = [
      for (var i = 0; i < ageLabels.length; i++)
        if (_fmt(age[ageKeys[i]]) != '—')
          '${ageLabels[i]} ${_fmt(age[ageKeys[i]])}',
    ];
    final peak = _peakHour(activity);
    final rows = <Widget>[
      _infoRow('性别比例', _genderText(gender)),
      if (ageParts.isNotEmpty) _infoRow('年龄段', ageParts.join(' · ')),
      if (peak != null) _infoRow('活跃高峰', '$peak:00'),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return _card(
      title: '粉丝画像',
      child: Column(children: rows),
    );
  }

  Widget _ratingCard() {
    final r = controller.rating.value;
    if (r == null || r.isEmpty) return const SizedBox.shrink();
    final level = _fmt(r['level']);
    final score = _fmt(r['score']);
    final credit = _fmt(r['credit']);
    if (level == '—' && score == '—' && credit == '—') {
      return _card(
        title: '电磁力',
        child: Text(
          '当前账号暂未开通电磁力',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final update = _formatDate(r['update_date']);
    return _card(
      title: '电磁力',
      child: Column(
        children: [
          Row(
            children: [
              _miniStat('等级', level),
              _miniStat('电磁力', score),
              _miniStat('信用分', credit),
            ],
          ),
          if (update != '—')
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '更新时间：$update',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _earningsCard() {
    final e = controller.earnings.value;
    if (e == null || e.isEmpty) return const SizedBox.shrink();
    const labels = {
      'today': '今日收益',
      'today_income': '今日收益',
      'thirty_days': '近 30 天',
      'thirty_days_income': '近 30 天',
      'month': '本月收益',
      'month_income': '本月收益',
      'balance': '可用余额',
      'available': '可用余额',
      'withdrawable': '可提现金额',
      'estimate': '预估收益',
      'income': '收益',
    };
    final entries = e.entries
        .where(
          (en) =>
              en.value != null &&
              en.value is! Map &&
              en.value is! List &&
              '${en.value}'.isNotEmpty &&
              labels.containsKey(en.key),
        )
        .map((en) => MapEntry(labels[en.key]!, _fmt(en.value)))
        .toList();
    if (entries.isEmpty) {
      return _card(
        title: '创作收益',
        child: Text(
          '暂无已结算收益数据',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return _card(
      title: '创作收益',
      child: Column(
        children: entries.map((en) => _infoRow(en.key, en.value)).toList(),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- 管理

  Widget _manageTab() {
    return ListView(
      padding: const EdgeInsets.all(Style.safeSpace),
      children: [
        _card(
          title: '写操作',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '以下操作会修改账号内容。点击后仍需在弹窗中二次确认；未确认不会发起请求。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _showCreateSeason,
                    icon: const Icon(Icons.add_box_outlined),
                    label: const Text('新建合集'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showDeleteDynamic,
                    icon: const Icon(Icons.motion_photos_off_outlined),
                    label: const Text('删除动态'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showDeleteArticle,
                    icon: const Icon(Icons.article_outlined),
                    label: const Text('删除专栏'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showUploadVideo,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('上传视频'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- 基础组件

  Widget _card({required String title, required Widget child}) {
    return Card(
      margin: const EdgeInsets.only(bottom: Style.cardSpace),
      shape: const RoundedRectangleBorder(borderRadius: Style.mdRadius),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }

  Widget _emptyPage(String text) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 42,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }

  Map<String, dynamic> _map(Object? o) =>
      o is Map ? Map<String, dynamic>.from(o) : const {};

  List<dynamic> _list(Object? o) => o is List ? List.from(o) : const [];

  String _fmt(Object? v) {
    if (v == null || '$v' == 'null') return '—';
    return NumUtils.numFormat(v);
  }

  String _genderText(Map<String, dynamic> m) {
    final male = _fmt(m['male']);
    final female = _fmt(m['female']);
    if (male == '—' && female == '—') return '—';
    return '男 $male · 女 $female';
  }

  String? _firstRegion(Object? o) {
    final list = _list(o);
    if (list.isEmpty) return null;
    final m = _map(list.first);
    final name = m['name'] ?? m['province'] ?? m['area'];
    if (name == null) return null;
    return '$name · ${_fmt(m['count'] ?? m['num'] ?? m['value'])}';
  }

  String? _topPlatform(Map<String, dynamic> m) {
    const platforms = {
      'android': 'Android',
      'ios': 'iOS',
      'pc': 'PC',
      'h5': 'H5',
      'out': '网页',
      'other_app': '其他 App',
    };
    String? best;
    String? bestKey;
    num bestValue = 0;
    m.forEach((key, value) {
      final n = value is num ? value : num.tryParse('$value') ?? 0;
      if (n > bestValue) {
        best = key.replaceFirst('plat_', '');
        bestKey = key;
        bestValue = n;
      }
    });
    if (best == null || bestValue <= 0) return null;
    return '${platforms[best] ?? bestKey} ${_fmt(bestValue)}';
  }

  int? _peakHour(List<dynamic> activity) {
    int? bestHour;
    num bestValue = 0;
    for (var i = 0; i < activity.length; i++) {
      final v = activity[i];
      final inc = v is Map ? v['total_inc'] : v;
      final n = inc is num ? inc : num.tryParse('$inc') ?? 0;
      if (n > bestValue) {
        bestValue = n;
        bestHour = i;
      }
    }
    return bestHour;
  }

  String _formatDate(Object? v) {
    if (v == null || '$v' == 'null') return '—';
    if (v is int) return DateFormatUtils.format(v);
    return '$v';
  }

  // ------------------------------------------------------------- 写操作

  Future<void> _showCreateSeason() async {
    final title = await _prompt('新建合集', '合集标题');
    if (title == null || title.isEmpty) return;
    final desc = await _prompt('合集简介（可留空）', '简介');
    await _runGuarded(
      () => controller.createSeason(title, desc: desc),
      '合集「$title」',
    );
  }

  Future<void> _confirmDeleteSeason(int id) async {
    await _runGuarded(
      () => controller.deleteSeason(id),
      '合集 ID $id',
    );
  }

  Future<void> _showDeleteDynamic() async {
    final dynId = await _prompt('删除动态', '动态 ID（dyn_id_str）');
    if (dynId == null || dynId.isEmpty) return;
    await _runGuarded(
      () => controller.deleteDynamic(dynId),
      '动态 $dynId',
    );
  }

  Future<void> _showDeleteArticle() async {
    final cvid = await _prompt('删除专栏', '专栏 cvid');
    if (cvid == null || cvid.isEmpty) return;
    await _runGuarded(
      () => controller.deleteArticle(int.tryParse(cvid) ?? 0),
      '专栏 $cvid',
    );
  }

  Future<void> _showUploadVideo() async {
    final files = await FilePicker.pickFiles(type: FileType.video);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    final title = await _prompt('视频标题', '标题');
    if (title == null || title.isEmpty) return;
    final tidRaw = await _prompt('分区 tid（数字，默认 122）', 'tid', initial: '122');
    final tag = await _prompt('标签（逗号分隔）', '标签', initial: '综合');
    if (tag == null || tag.isEmpty) return;
    final tid = int.tryParse(tidRaw ?? '') ?? 122;
    await _runGuarded(
      () => controller.uploadArchive(
        filePath: path,
        title: title,
        tid: tid,
        tag: tag,
      ),
      '视频《$title》',
    );
  }

  Future<void> _runGuarded(Future<bool> Function() action, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认执行写操作'),
        content: Text('即将对账号执行：$label。\n该操作不可撤销，确认继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (ok != true) {
      SmartDialog.showToast('已取消');
      return;
    }
    await action();
  }

  Future<String?> _prompt(
    String title,
    String label, {
    String? initial,
  }) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(labelText: label),
          maxLines: label.contains('简介') ? 3 : 1,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ctrl.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}
