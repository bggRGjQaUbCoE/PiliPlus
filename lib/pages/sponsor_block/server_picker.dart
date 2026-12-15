import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/flash_drop_servers.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

class FlashDropServerPicker extends StatefulWidget {
  const FlashDropServerPicker({super.key, required this.onChanged});
  final VoidCallback onChanged;

  @override
  State<FlashDropServerPicker> createState() => _FlashDropServerPickerState();
}

class _FlashDropServerPickerState extends State<FlashDropServerPicker>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _probes = FlashDropProbes();
  final _input = TextEditingController(text: Pref.blockServer);
  final _results = <String, NodeLatency>{};
  final _pending = <String>{};
  final _network = <String, int?>{};
  List<FlashDropNode> _nodes = [];
  String _active = Pref.blockServer;
  String _filter = '全部';
  String? _error;
  bool _offline = false;
  bool _loading = false;
  bool _detecting = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _probes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (_nodes.isEmpty) {
      try {
        final local = await rootBundle.loadString(
          'assets/flash_drop_servers.json',
        );
        if (!mounted) return;
        setState(() => _nodes = FlashDropNode.parse(local));
      } on Exception {
        // Still try the live list if the local snapshot could not be read.
      }
    }
    try {
      final nodes = await _probes.load();
      if (mounted) {
        setState(() {
          _nodes = nodes;
          _offline = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(String raw) async {
    final url = FlashDropNode.normalize(raw);
    if (url == null) {
      setState(() => _error = '请输入完整的 HTTP 或 HTTPS 地址，不含账号、参数或锚点');
      return;
    }
    try {
      await GStorage.setting.put(SettingBoxKey.blockServer, url);
    } catch (_) {
      if (mounted) setState(() => _error = '无法保存地址，请重试');
      return;
    }
    if (!mounted) return;
    setState(() {
      _input.text = _active = url;
      _error = null;
    });
    widget.onChanged();
  }

  Future<void> _detect() async {
    setState(() {
      _detecting = true;
      _network.clear();
    });
    await Future.wait(
      ['IPv4', 'IPv6'].map((family) async {
        final result = await _probes.network(ipv6: family == 'IPv6');
        if (mounted) setState(() => _network[family] = result);
      }),
    );
    if (mounted) setState(() => _detecting = false);
  }

  Future<void> _test(Iterable<String> urls) async {
    final queue = urls.toSet().difference(_pending).toList();
    setState(() => _pending.addAll(queue));
    Future<void> worker() async {
      while (mounted && queue.isNotEmpty) {
        final url = queue.removeLast();
        final result = await _probes.test(url);
        if (!mounted) return;
        setState(() {
          _results[url] = result;
          _pending.remove(url);
        });
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
  }

  String _status(String url) {
    if (_pending.contains(url)) return '检测中…';
    final result = _results[url];
    if (result == null) return '未测速';
    if (result.ready == null) return '无法连接';
    if (result.segments == null) return '片段接口异常';
    return '片段 ${result.segments} ms · 就绪 ${result.ready} ms';
  }

  Widget _networkLabel(String family) {
    final ms = _network[family];
    final status = ms != null
        ? '$ms ms'
        : _network.containsKey(family)
        ? '未连通'
        : _detecting
        ? '检测中…'
        : '未检测';
    return Text('$family  $status');
  }

  Widget _node(FlashDropNode node) {
    final selected = node.url == _active;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: Icon(
        selected ? Icons.check_circle : Icons.radio_button_unchecked,
      ),
      title: Text(node.url.replaceFirst('https://', '')),
      subtitle: Text(
        '${node.stack} · ${node.description}\n${_status(node.url)}',
      ),
      isThreeLine: true,
      trailing: IconButton(
        tooltip: '测试此节点',
        onPressed: _pending.contains(node.url) ? null : () => _test([node.url]),
        icon: const Icon(Icons.speed),
      ),
      onTap: () => _save(node.url),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final visible = _nodes
        .where((n) => _filter == '全部' || n.stack == _filter)
        .toList();
    final tested =
        visible.where((n) => _results[n.url]?.segments != null).toList()..sort(
          (a, b) =>
              _results[a.url]!.segments!.compareTo(_results[b.url]!.segments!),
        );
    final best = tested.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text('BiliFlashDrop', style: theme.textTheme.titleMedium),
        Text(
          '当前节点  $_active\n${_status(_active)}',
          style: theme.textTheme.bodySmall,
        ),
        TextField(
          controller: _input,
          keyboardType: TextInputType.url,
          onSubmitted: _save,
          decoration: InputDecoration(
            labelText: '服务器地址',
            hintText: HttpString.sponsorBlockBaseUrl,
            errorText: _error,
            border: const OutlineInputBorder(),
            suffixIcon: TextButton(
              onPressed: () => _save(_input.text),
              child: const Text('保存'),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(_expanded ? '收起节点' : '选择节点 (${_nodes.length})'),
            ),
            TextButton(
              onPressed: _pending.contains(_active)
                  ? null
                  : () => _test([_active]),
              child: const Text('测试当前节点'),
            ),
            TextButton(
              onPressed: () => _save(HttpString.sponsorBlockBaseUrl),
              child: const Text('恢复默认'),
            ),
          ],
        ),
        const Divider(height: 1),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _networkLabel('IPv4'),
            _networkLabel('IPv6'),
            TextButton.icon(
              onPressed: _detecting ? null : _detect,
              icon: const Icon(Icons.network_check),
              label: Text(_network.isEmpty ? '检测网络' : '重新检测网络'),
            ),
          ],
        ),
        if (_expanded) ...[
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final stack in ['全部', 'IPv4', 'IPv6', 'All'])
                ChoiceChip(
                  label: Text(stack),
                  selected: _filter == stack,
                  onSelected: (_) => setState(() => _filter = stack),
                ),
              IconButton(
                tooltip: '更新节点列表',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.speed),
                onPressed: _pending.isNotEmpty || _nodes.isEmpty
                    ? null
                    : () {
                        if (!_detecting) _detect();
                        _test(_nodes.map((n) => n.url));
                      },
                label: Text(
                  _pending.isEmpty ? '测试全部节点' : '剩余 ${_pending.length} 个',
                ),
              ),
              TextButton(
                onPressed: () => PageUtils.launchURL(
                  'https://nkbe.top/bilisponsorblock/speedtest.html',
                ),
                child: Text(
                  _offline
                      ? '更新失败 · 使用本地列表'
                      : _loading
                      ? '正在更新…'
                      : '查看测速网站',
                ),
              ),
            ],
          ),
          if (best != null && _pending.isEmpty)
            TextButton(
              onPressed: () => _save(best.url),
              child: Text(
                '使用最快节点  ${best.url} · ${_results[best.url]!.segments} ms',
              ),
            ),
          for (final n in visible) _node(n),
          if (visible.isEmpty && !_loading) const Text('没有符合条件的节点'),
        ],
      ],
    );
  }
}
