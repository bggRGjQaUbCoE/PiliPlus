import 'package:PiliPlus/pages/rcmd/claw/service.dart';
import 'package:material_ui/material_ui.dart';

class ClawSettings extends StatefulWidget {
  const ClawSettings({super.key});
  @override
  State<ClawSettings> createState() => _ClawSettingsState();
}

class _ClawSettingsState extends State<ClawSettings> {
  final claw = Claw.instance;
  late final server = TextEditingController(text: claw.address);
  final password = TextEditingController();
  late int ratio = claw.percent;
  late bool refill = claw.refill;
  late bool enabled = claw.address.isEmpty || claw.enabled;
  late bool badge = claw.badge, clicks = claw.clicks, progress = claw.progress;
  late String status = claw.status;
  bool busy = false;

  @override
  void dispose() {
    server.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save({bool forget = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = '正在检查连接…';
    });
    try {
      if (forget) {
        await claw.forget();
        if (mounted) Navigator.pop(context);
        return;
      }
      await claw.save(
        server.text,
        password.text,
        ratio,
        enabled,
        badge,
        clicks,
        progress,
        refill,
      );
      if (mounted) password.clear();
      status = '${claw.status}。已保存，下拉刷新首页生效。';
    } on ClawFailure catch (e) {
      status = e.message;
    } on FormatException {
      status = '请检查服务地址或响应格式';
    } catch (_) {
      status = '无法连接或保存，请检查网络、证书与服务器版本';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OpenBiliClaw 推荐')),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('混入首页推荐'),
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              TextField(
                controller: server,
                autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '服务器地址',
                  hintText: 'https://claw.example.org',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'OpenBiliClaw 应用密码',
                  helperText: '只保存登录会话。同一地址留空可沿用已有会话。',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text('推荐使用 HTTPS。仅在可信内网使用 HTTP，密码和会话会明文传输。旧版服务读取候选时可能补货。'),
              const SizedBox(height: 22),
              Text(
                '混入比例  $ratio%    ·    每 20 条约 ${ratio ~/ 5} 条',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Slider(
                min: 5,
                max: 20,
                divisions: 3,
                value: ratio.toDouble(),
                label: '$ratio%',
                onChanged: (v) => setState(() => ratio = v.round()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('显示 Claw 标记'),
                subtitle: const Text('长按卡片查看推荐理由'),
                value: badge,
                onChanged: (v) => setState(() => badge = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('候选不足时请求下一批'),
                subtitle: const Text('仅在手动刷新时请求，最多每分钟一批，会消耗服务端推荐库存'),
                value: refill,
                onChanged: (v) => setState(() => refill = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('回传推荐点击'),
                subtitle: const Text('仅向此服务器发送 Claw 卡片的推荐编号和 BV 号'),
                value: clicks,
                onChanged: (v) => setState(() => clicks = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('附带观看时长'),
                subtitle: const Text('退出视频时合并发送一次，不上传普通推荐记录'),
                value: clicks && progress,
                onChanged: clicks ? (v) => setState(() => progress = v) : null,
              ),
              const SizedBox(height: 10),
              Text(
                status,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy ? null : save,
                child: Text(enabled ? '测试连接并保存' : '保存并停用'),
              ),
              if (claw.address.isNotEmpty)
                TextButton(
                  onPressed: () => save(forget: true),
                  child: const Text('移除本机连接'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
