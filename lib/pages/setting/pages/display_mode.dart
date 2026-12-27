import 'dart:async';

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/utils/android/video_refresh.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart' show EventChannel;
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:material_ui/material_ui.dart';

class SetDisplayMode extends StatefulWidget {
  const SetDisplayMode({super.key});

  @override
  State<SetDisplayMode> createState() => _SetDisplayModeState();
}

class _SetDisplayModeState extends State<SetDisplayMode> {
  List<DisplayMode> modes = <DisplayMode>[];
  DisplayMode? active;
  DisplayMode? preferred;

  static const _events = EventChannel('piliplus/display-mode');
  late final StreamSubscription<dynamic> _subscription;
  bool _busy = true;
  bool _match = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subscription = _events.receiveBroadcastStream().listen((event) {
      if (mounted && event is Map) {
        final next = DisplayMode.fromJson(event.cast<String, dynamic>());
        if (next != active) setState(() => active = next);
      }
    }, onError: (Object _) {});
    unawaited(_readModes());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Future<void> _readModes() async {
    try {
      modes = await FlutterDisplayMode.supported;
      final saved = GStorage.setting.get(SettingBoxKey.displayMode) as String?;
      preferred = saved == null
          ? await FlutterDisplayMode.preferred
          : modes.firstWhere(
              (mode) => mode.toString() == saved,
              orElse: () => DisplayMode.auto,
            );
      final initial = await FlutterDisplayMode.active;
      active ??= initial;
      _match = GStorage.setting.get(
        SettingBoxKey.matchVideoRefreshRate,
        defaultValue: false,
      );
    } catch (_) {
      _error = '无法读取系统刷新率';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select(DisplayMode? mode) async {
    if (mode == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await VideoRefresh.update(null);
      await FlutterDisplayMode.setPreferredMode(mode);
      await GStorage.setting.put(SettingBoxKey.displayMode, mode.toString());
      VideoRefresh.onChange?.call();
      preferred = mode;
      final previous = active;
      final current = await FlutterDisplayMode.active;
      if (identical(active, previous)) active = current;
    } catch (_) {
      _error = '无法更新或读取刷新率，请稍后重试';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(title: const Text('屏幕刷新率')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ViewSafeArea.horizontal(
            minTop: 10,
            minLeft: 25,
            minBottom: 5,
            child: Text(
              _error ??
                  (active == null
                      ? '正在读取系统显示模式…'
                      : '当前：${active!.refreshRate.toStringAsFixed(0)} Hz\n\n以下为应用偏好，实际刷新率由系统决定。'),
              style: TextStyle(
                color: _error == null
                    ? ColorScheme.of(context).onSurfaceVariant
                    : ColorScheme.of(context).error,
              ),
            ),
          ),
          Expanded(
            child: RadioGroup(
              onChanged: _select,
              groupValue: preferred,
              child: ListView.builder(
                itemCount: modes.length + 1,
                padding: .only(
                  bottom: MediaQuery.viewPaddingOf(context).bottom,
                ),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return SwitchListTile(
                      title: const Text('全屏匹配视频帧率'),
                      subtitle: Text(
                        preferred == DisplayMode.auto
                            ? '实验功能 · 同分辨率下尝试匹配，省电或高温时停用'
                            : '选择「由系统决定」后可用',
                      ),
                      value: _match && preferred == DisplayMode.auto,
                      onChanged: _busy || preferred != DisplayMode.auto
                          ? null
                          : (value) async {
                              await GStorage.setting.put(
                                SettingBoxKey.matchVideoRefreshRate,
                                value,
                              );
                              VideoRefresh.onChange?.call();
                              if (mounted) setState(() => _match = value);
                            },
                    );
                  }
                  final DisplayMode mode = modes[index - 1];
                  return RadioListTile<DisplayMode>(
                    value: mode,
                    enabled: !_busy,
                    title: mode == DisplayMode.auto
                        ? const Text('由系统决定')
                        : Text('${mode.refreshRate.toStringAsFixed(0)} Hz'),
                    subtitle: mode == DisplayMode.auto
                        ? null
                        : Text(
                            '${mode.width} × ${mode.height}${mode == active ? ' · 当前生效' : ''}',
                          ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
