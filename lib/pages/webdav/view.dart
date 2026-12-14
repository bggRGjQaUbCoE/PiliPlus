import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class WebDavSettingPage extends StatefulWidget {
  const WebDavSettingPage({
    super.key,
    this.showAppBar = true,
  });

  final bool showAppBar;

  @override
  State<WebDavSettingPage> createState() => _WebDavSettingPageState();
}

class _WebDavSettingPageState extends State<WebDavSettingPage> {
  final _uriCtr = TextEditingController(text: Pref.webdavUri);
  final _usernameCtr = TextEditingController(text: Pref.webdavUsername);
  final _passwordCtr = TextEditingController(text: Pref.webdavPassword);
  final _directoryCtr = TextEditingController(text: Pref.webdavDirectory);
  bool _obscureText = true;
  bool _autoSync = Pref.webdavAutoSync;
  bool _syncChanging = false;

  @override
  void dispose() {
    _uriCtr.dispose();
    _usernameCtr.dispose();
    _passwordCtr.dispose();
    _directoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showAppBar = widget.showAppBar;
    return SimpleScaffold(
      appBar: showAppBar ? AppBar(title: const Text('WebDAV 设置')) : null,
      body: ViewInsetsSafeArea(
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea.bottom(
              minTop: 20,
              minLeft: 20,
              minRight: 20,
              left: showAppBar,
              right: showAppBar,
              sliver: SliverList.list(
                children: [
                  TextField(
                    controller: _uriCtr,
                    decoration: const InputDecoration(
                      labelText: '地址',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _usernameCtr,
                    decoration: const InputDecoration(
                      labelText: '用户',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _passwordCtr,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: '密码',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscureText = !_obscureText),
                        icon: _obscureText
                            ? const Icon(Icons.visibility)
                            : const Icon(Icons.visibility_off),
                      ),
                    ),
                    obscureText: _obscureText,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _directoryCtr,
                    decoration: const InputDecoration(
                      labelText: '路径',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('自动同步设置'),
                    subtitle: const Text(
                      '启用时及启动时拉取并覆盖本地设置，退出或进入后台时推送。'
                      '使用已保存的配置，部分设置及保存配置后需重启应用。'
                      '首次拉取失败时不会自动推送；移动端后台同步可能被系统中断。',
                    ),
                    value: _autoSync,
                    onChanged: _syncChanging
                        ? null
                        : (value) async {
                            setState(() => _syncChanging = true);
                            WebDav().disableAutoSync();
                            try {
                              await GStorage.setting.put(
                                SettingBoxKey.webdavAutoSync,
                                value,
                              );
                              if (mounted) setState(() => _autoSync = value);
                              if (value) {
                                final error = await WebDav().initAutoSync();
                                SmartDialog.showToast(error ?? '自动同步已启用');
                              }
                            } catch (e) {
                              SmartDialog.showToast('设置自动同步失败: $e');
                            } finally {
                              if (mounted) {
                                setState(() => _syncChanging = false);
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            shape: const RoundedRectangleBorder(
                              borderRadius: Style.mdRadius,
                            ),
                          ),
                          onPressed: WebDav().backup,
                          child: const Text('备份设置'),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            shape: const RoundedRectangleBorder(
                              borderRadius: Style.mdRadius,
                            ),
                          ),
                          onPressed: WebDav().restore,
                          child: const Text('恢复设置'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      fab: ViewSafeArea.bottom(
        right: showAppBar,
        minRight: kFloatingActionButtonMargin,
        minBottom: kFloatingActionButtonMargin,
        child: ViewInsetsSafeArea(
          child: FloatingActionButton(
            child: const Icon(Icons.save),
            onPressed: _syncChanging
                ? null
                : () async {
                    WebDav().disableAutoSync();
                    await GStorage.setting.putAll({
                      SettingBoxKey.webdavUri: _uriCtr.text,
                      SettingBoxKey.webdavUsername: _usernameCtr.text,
                      SettingBoxKey.webdavPassword: _passwordCtr.text,
                      SettingBoxKey.webdavDirectory: _directoryCtr.text,
                    });
                    if (_uriCtr.text.isEmpty) {
                      return;
                    }
                    try {
                      final res = await WebDav().init();
                      if (res.first) {
                        SmartDialog.showToast('配置成功');
                      } else {
                        SmartDialog.showToast('配置失败: ${res.second}');
                      }
                    } catch (e) {
                      SmartDialog.showToast('配置失败: ${e.toString()}');
                      return;
                    }
                  },
          ),
        ),
      ),
    );
  }
}
