import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/pages/setting/widgets/normal_item.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

class DafeiyuFilterPage extends StatefulWidget {
  const DafeiyuFilterPage({super.key});

  @override
  State<DafeiyuFilterPage> createState() => _DafeiyuFilterPageState();
}

class _DafeiyuFilterPageState extends State<DafeiyuFilterPage> {
  late bool _promoEnabled = Pref.dafeiyuPromoEnabled;
  late List<String> _whitelist = dafeiyuWhitelist();

  NormalItem _thresholdItem({
    required String title,
    required IconData icon,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String suffix,
    required ValueChanged<double> onChanged,
  }) => NormalItem(
    title: title,
    leading: Icon(icon),
    getTrailing: (theme) => Text(
      '${value.round()}$suffix',
      style: theme.textTheme.titleSmall,
    ),
    onTap: (context, _) async {
      final selected = await showDialog<double>(
        context: context,
        builder: (context) => SliderDialog(
          title: Text(title),
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          suffix: suffix,
          precise: 0,
        ),
      );
      if (!mounted || selected == null) return;
      onChanged(selected);
      setState(() {});
    },
  );

  Future<void> _addUid() async {
    final formKey = GlobalKey<FormState>();
    var input = '';
    final uid = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('添加白名单 UID'),
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(hintText: '输入用户 UID'),
            onChanged: (value) => input = value,
            validator: (value) =>
                (int.tryParse(value ?? '') ?? 0) > 0 ? null : '请输入有效的 UID',
          ),
        ),
        actions: [
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, int.parse(input));
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (!mounted || uid == null) return;
    await dafeiyuWhitelistAdd(uid.toString());
    if (mounted) setState(() => _whitelist = dafeiyuWhitelist());
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('大肥鱼识别')),
      body: ListView(
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        children: [
          const SetSwitchItem(
            title: '启用识别',
            subtitle: '按本地规则折叠疑似 AI 机器人评论',
            leading: Icon(Icons.smart_toy_outlined),
            setKey: SettingBoxKey.dafeiyuEnabled,
            defaultVal: false,
          ),
          _thresholdItem(
            title: '识别阈值',
            icon: Icons.tune,
            value: Pref.dafeiyuThreshold,
            min: 40,
            max: 80,
            divisions: 8,
            suffix: ' 分',
            onChanged: (value) => Pref.dafeiyuThreshold = value,
          ),
          const SetSwitchItem(
            title: '显示折叠提示',
            subtitle: '保留提示行，点击即可展开原评论',
            leading: Icon(Icons.compress),
            setKey: SettingBoxKey.dafeiyuShowPlaceholder,
            defaultVal: true,
          ),
          const SetSwitchItem(
            title: '头像辅助识别',
            subtitle: '为接近阈值的账号联网读取头像',
            leading: Icon(Icons.account_circle_outlined),
            setKey: SettingBoxKey.dafeiyuShowAvatar,
          ),
          const Divider(),
          SetSwitchItem(
            title: '推广评论识别',
            subtitle: '启用大肥鱼识别后，按关键词折叠疑似推广评论',
            leading: const Icon(Icons.campaign_outlined),
            setKey: SettingBoxKey.dafeiyuPromoEnabled,
            onChanged: (value) {
              if (mounted) setState(() => _promoEnabled = value);
            },
          ),
          if (_promoEnabled)
            _thresholdItem(
              title: '推广关键词阈值',
              icon: Icons.tune,
              value: Pref.dafeiyuPromoMinMatches.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              suffix: ' 个',
              onChanged: (value) => Pref.dafeiyuPromoMinMatches = value.round(),
            ),
          const Divider(),
          NormalItem(
            title: '白名单',
            subtitle: '点击添加 UID，名单中的账号不会被折叠',
            leading: const Icon(Icons.person_add_outlined),
            getTrailing: (_) => const Icon(Icons.add),
            onTap: (_, _) => _addUid(),
          ),
          for (final uid in _whitelist)
            NormalItem(
              key: ValueKey(uid),
              title: uid,
              leading: const Icon(Icons.person_outline),
              getTrailing: (_) => iconButton(
                iconSize: 20,
                tooltip: '移除 UID $uid',
                icon: const Icon(Icons.delete_outlined),
                onPressed: () async {
                  await dafeiyuWhitelistRemove(uid);
                  if (mounted) setState(() => _whitelist = dafeiyuWhitelist());
                },
              ),
            ),
          const Divider(),
          const NormalItem(
            title: '识别规则来源',
            subtitle: 'dafeiyu-cleaner（MIT）和 BiliFlashDrop（GPL-3.0）',
            leading: Icon(Icons.info_outline),
          ),
        ],
      ),
    );
  }
}
