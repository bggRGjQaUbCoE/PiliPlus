import 'dart:async' show Timer;
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

enum _StepId { select, crypto, confirm, running, blocked }

sealed class _WizardFlow {
  List<_StepId> get steps;
  Set<ArchiveModule> get available;
  Set<ArchiveModule> get selected;

  void dispose() {}
}

final class _ExportFlow extends _WizardFlow {
  _ExportFlow(this.available)
    : selected = Set<ArchiveModule>.of(available),
      _desiredEncrypted = Set<ArchiveModule>.of(_defaultEncrypted);

  static const Set<ArchiveModule> _defaultEncrypted = {
    ArchiveModule.setting,
    ArchiveModule.account,
  };

  @override
  final Set<ArchiveModule> available;

  @override
  final Set<ArchiveModule> selected;

  final Set<ArchiveModule> _desiredEncrypted;
  Set<ArchiveModule> _lastEncrypted = const {};

  String password = '';
  String confirmPassword = '';

  Set<ArchiveModule> get encryptableSelected => {
    for (final module in selected)
      if (module.encryptable) module,
  };

  Set<ArchiveModule> get encryptedModules =>
      _desiredEncrypted.intersection(encryptableSelected);

  bool get needsCryptoStep => encryptableSelected.isNotEmpty;

  bool get encryptEnabled => encryptedModules.isNotEmpty;

  bool get isPasswordValid =>
      password.length >= 8 && password == confirmPassword;

  bool get canExportFromCrypto => !encryptEnabled || isPasswordValid;

  String? get effectivePassword => encryptEnabled ? password : null;

  void setModuleSelected(ArchiveModule module, bool checked) {
    if (checked) {
      selected.add(module);
    } else {
      selected.remove(module);
    }
  }

  void setEncryptEnabled(bool enabled) {
    final valid = encryptableSelected;
    if (!enabled) {
      final current = encryptedModules;
      if (current.isNotEmpty) {
        _lastEncrypted = current;
      }
      _desiredEncrypted.removeAll(valid);
      return;
    }
    final restored = _lastEncrypted.intersection(valid);
    if (restored.isNotEmpty) {
      _desiredEncrypted.addAll(restored);
      return;
    }
    final defaults = _defaultEncrypted.intersection(valid);
    _desiredEncrypted.addAll(defaults.isNotEmpty ? defaults : valid);
  }

  void setModuleEncrypted(ArchiveModule module, bool checked) {
    if (!module.encryptable || !selected.contains(module)) return;
    if (checked) {
      _desiredEncrypted.add(module);
    } else {
      _desiredEncrypted.remove(module);
    }
  }

  @override
  List<_StepId> get steps => [
    _StepId.select,
    if (needsCryptoStep) _StepId.crypto,
    _StepId.running,
  ];
}

final class _ImportFlow extends _WizardFlow {
  _ImportFlow({
    required this.archive,
    required this.fileName,
  }) : selected = Set<ArchiveModule>.of(archive.available);

  final ParsedArchive archive;
  final String fileName;

  @override
  Set<ArchiveModule> get available => archive.available;

  @override
  final Set<ArchiveModule> selected;

  bool acknowledged = false;
  String password = '';
  String? passwordError;

  List<ArchiveModule> get encryptedSelected => [
    for (final module in ArchiveModule.values)
      if (selected.contains(module) &&
          archive.encryptedModules.contains(module))
        module,
  ];

  bool get needsPassword => encryptedSelected.isNotEmpty;

  bool get canConfirm {
    if (selected.isEmpty) return false;
    if (archive.warnings.isNotEmpty && !acknowledged) return false;
    if (needsPassword && password.isEmpty) return false;
    return true;
  }

  @override
  List<_StepId> get steps => const [
    _StepId.select,
    _StepId.confirm,
    _StepId.running,
  ];

  @override
  void dispose() => archive.close();
}

final class _BlockedImportFlow extends _WizardFlow {
  _BlockedImportFlow({
    required this.fileName,
    required this.details,
  });

  final String fileName;
  final List<ArchiveWarning> details;

  @override
  Set<ArchiveModule> get available => const {};

  @override
  Set<ArchiveModule> get selected => const {};

  @override
  List<_StepId> get steps => const [_StepId.blocked];
}

const _kCompactBreakpoint = 600.0;

Future<void> showDataArchiveWizard(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    useSafeArea: false,
    builder: (_) => const _DataArchiveWizard(),
  );
}

class _DataArchiveWizard extends StatefulWidget {
  const _DataArchiveWizard();

  @override
  State<_DataArchiveWizard> createState() => _DataArchiveWizardState();
}

class _DataArchiveWizardState extends State<_DataArchiveWizard> {
  _WizardFlow? _flow;
  int _stepIndex = 0;
  bool _forward = true;
  bool _busy = false;
  bool _unlocking = false;
  Timer? _cooldownTimer;
  int _confirmCooldown = 0;
  ArchiveModule? _progressModule;
  int _progressDone = 0;
  int _progressTotal = 0;

  @override
  void dispose() {
    _cancelCooldown();
    _flow?.dispose();
    super.dispose();
  }

  void _cancelCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _confirmCooldown = 0;
  }

  void _startConfirmCooldownIfNeeded() {
    _cancelCooldown();
    final flow = _flow;
    if (flow is _ImportFlow &&
        _currentStep == _StepId.confirm &&
        flow.archive.warnings.isNotEmpty) {
      _confirmCooldown = 3;
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _confirmCooldown -= 1;
          if (_confirmCooldown <= 0) {
            _confirmCooldown = 0;
            timer.cancel();
            _cooldownTimer = null;
          }
        });
      });
    }
  }

  _StepId? get _currentStep {
    final flow = _flow;
    if (flow == null) return null;
    final steps = flow.steps;
    return steps[_stepIndex.clamp(0, steps.length - 1)];
  }

  String get _stepLabel => switch (_currentStep) {
    null => '导入/导出所有数据',
    _StepId.select => '选择内容',
    _StepId.crypto => '数据加密',
    _StepId.confirm => '确认',
    _StepId.running => '执行',
    _StepId.blocked => '无法导入',
  };

  void _enterExport() {
    final available = ConfigArchive.exportableModules();
    if (available.isEmpty) {
      SmartDialog.showToast('当前没有可导出的数据');
      return;
    }
    _flow?.dispose();
    setState(() {
      _flow = _ExportFlow(available);
      _stepIndex = 0;
      _forward = true;
    });
  }

  Future<void> _pickAndEnterImport() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (result == null || !mounted) return;
      final bytes = await result.readAsBytes();
      final ParsedArchive parsed;
      try {
        parsed = ConfigArchive.inspect(bytes);
      } on IncompatibleArchiveException catch (e) {
        if (!mounted) return;
        _flow?.dispose();
        setState(() {
          _flow = _BlockedImportFlow(
            fileName: result.name,
            details: e.details,
          );
          _stepIndex = 0;
          _forward = true;
        });
        return;
      }
      if (!mounted) {
        parsed.close();
        return;
      }
      _flow?.dispose();
      setState(() {
        _flow = _ImportFlow(archive: parsed, fileName: result.name);
        _stepIndex = 0;
        _forward = true;
      });
    } catch (e) {
      if (mounted) SmartDialog.showToast('读取失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _goBack() {
    if (_busy) return;
    _cancelCooldown();
    if (_stepIndex > 0) {
      setState(() {
        _forward = false;
        _stepIndex -= 1;
      });
      return;
    }
    _flow?.dispose();
    setState(() {
      _flow = null;
      _stepIndex = 0;
      _forward = false;
    });
  }

  void _goNext() {
    final flow = _flow;
    if (flow == null || _busy) return;
    final next = _stepIndex + 1;
    if (next >= flow.steps.length) return;
    setState(() {
      _forward = true;
      _stepIndex = next;
      _startConfirmCooldownIfNeeded();
    });
  }

  void _enterRunningStep() {
    final flow = _flow;
    if (flow == null) return;
    _cancelCooldown();
    final runningIndex = flow.steps.indexOf(_StepId.running);
    setState(() {
      _forward = true;
      _stepIndex = runningIndex;
      _progressModule = null;
      _progressDone = 0;
      _progressTotal = 0;
    });
  }

  void _returnFromRunning() {
    final flow = _flow;
    if (flow == null || !mounted) return;
    final runningIndex = flow.steps.indexOf(_StepId.running);
    if (runningIndex <= 0) return;
    setState(() {
      _forward = false;
      _stepIndex = runningIndex - 1;
    });
  }

  void _onProgress(ArchiveModule module, int done, int total) {
    if (!mounted) return;
    setState(() {
      _progressModule = module;
      _progressDone = done;
      _progressTotal = total;
    });
  }

  Future<void> _startExport() async {
    final flow = _flow;
    if (flow is! _ExportFlow || _busy) return;

    final fileName =
        'piliplus_data_'
        '${DateFormatUtils.only0_9.format(DateTime.now())}.zip';
    final encrypted = Set<ArchiveModule>.of(flow.encryptedModules);
    final password = flow.effectivePassword;

    setState(() => _busy = true);
    try {
      if (PlatformUtils.isDesktop) {
        // 桌面端先选择保存路径，避免选路径时进度页空转
        final path = await FilePicker.saveFile(
          fileName: fileName,
          bytes: Uint8List(0),
        );
        if (path == null) {
          SmartDialog.showToast('取消保存');
          return;
        }
        if (!mounted) return;
        _enterRunningStep();

        OutputFileStream? out;
        try {
          out = OutputFileStream(path.toFilePath());
          await ConfigArchive.export(
            out,
            selected: flow.selected,
            encrypted: encrypted,
            onProgress: _onProgress,
            password: password,
          );
          await out.close();
          out = null;
          SmartDialog.showToast('已保存');
          if (mounted) Navigator.of(context).pop();
        } catch (e) {
          try {
            await out?.close();
          } catch (_) {}
          out = null;
          File.fromUri(path).tryDel();
          SmartDialog.showToast('导出失败：$e');
          _returnFromRunning();
        } finally {
          try {
            await out?.close();
          } catch (_) {}
        }
        return;
      }

      // 移动端先在内存打包再交给系统保存
      _enterRunningStep();
      final out = OutputMemoryStream();
      try {
        await ConfigArchive.export(
          out,
          selected: flow.selected,
          encrypted: encrypted,
          onProgress: _onProgress,
          password: password,
        );
        final path = await FilePicker.saveFile(
          fileName: fileName,
          bytes: out.getBytes(),
        );
        if (path == null) {
          SmartDialog.showToast('取消保存');
          _returnFromRunning();
          return;
        }
        SmartDialog.showToast('已保存');
        if (mounted) Navigator.of(context).pop();
      } catch (e) {
        SmartDialog.showToast('导出失败：$e');
        _returnFromRunning();
      } finally {
        out.closeSync();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndRunImport() async {
    final flow = _flow;
    if (flow is! _ImportFlow || _busy) return;

    setState(() {
      _busy = true;
      _unlocking = flow.needsPassword;
      flow.passwordError = null;
    });

    try {
      if (flow.needsPassword) {
        try {
          await flow.archive.unlockModules(
            flow.encryptedSelected.toSet(),
            flow.password,
          );
        } catch (e) {
          if (mounted) {
            setState(() => flow.passwordError = '$e');
          }
          return;
        }
      }
      if (!mounted) return;
      setState(() => _unlocking = false);
      _enterRunningStep();

      final partialErrors = await ConfigArchive.import(
        flow.archive,
        selected: flow.selected,
        onProgress: _onProgress,
      );
      SmartDialog.showToast(
        partialErrors.isEmpty ? '导入成功' : '导入完成，但部分项目失败：\n$partialErrors',
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      SmartDialog.showToast('导入失败：$e');
      _returnFromRunning();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _unlocking = false;
        });
      }
    }
  }

  Widget _buildHeader({required bool isFullScreen}) {
    final colors = ColorScheme.of(context);
    final flow = _flow;

    // 入口页和阻断页不显示进度条
    if (flow == null || flow is _BlockedImportFlow) {
      if (isFullScreen && flow == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                flow == null ? '导入/导出所有数据' : '无法导入',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: flow is _BlockedImportFlow ? colors.error : null,
                ),
              ),
            ),
            if (!isFullScreen)
              IconButton(
                tooltip: '关闭',
                visualDensity: VisualDensity.compact,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
          ],
        ),
      );
    }

    final steps = flow.steps;
    final currentIndex = _stepIndex.clamp(0, steps.length - 1);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _stepLabel,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text('${currentIndex + 1} / ${steps.length}'),
              if (!isFullScreen)
                IconButton(
                  tooltip: '关闭',
                  visualDensity: VisualDensity.compact,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 250),
                    curve: Curves.easeInOutCubicEmphasized,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= currentIndex
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepBody() {
    final flow = _flow;
    final step = _currentStep;
    if (flow == null || step == null) {
      return _DirectionStep(
        busy: _busy,
        onExport: _enterExport,
        onImport: _pickAndEnterImport,
      );
    }

    return switch ((flow, step)) {
      (final _ExportFlow f, _StepId.select) => _ModuleSelectStep(
        available: f.available,
        selected: f.selected,
        onToggle: (module, checked) =>
            setState(() => f.setModuleSelected(module, checked)),
      ),
      (final _ExportFlow f, _StepId.crypto) => _ExportCryptoStep(
        encryptableModules: [
          for (final module in ArchiveModule.values)
            if (f.selected.contains(module) && module.encryptable) module,
        ],
        encryptedModules: f.encryptedModules,
        initialPassword: f.password,
        initialConfirm: f.confirmPassword,
        onEncryptChanged: (value) => setState(() => f.setEncryptEnabled(value)),
        onModuleEncryptChanged: (module, value) =>
            setState(() => f.setModuleEncrypted(module, value)),
        onPasswordChanged: (password, confirm) => setState(() {
          f
            ..password = password
            ..confirmPassword = confirm;
        }),
      ),
      (final _ImportFlow f, _StepId.select) => _ModuleSelectStep(
        available: f.available,
        selected: f.selected,
        encryptedModules: f.archive.encryptedModules,
        fileName: f.fileName,
        onToggle: (module, checked) => setState(() {
          if (checked) {
            f.selected.add(module);
          } else {
            f.selected.remove(module);
          }
        }),
      ),
      (final _ImportFlow f, _StepId.confirm) => _ImportConfirmStep(
        warnings: f.archive.warnings,
        acknowledged: f.acknowledged,
        encryptedSelected: f.encryptedSelected,
        initialPassword: f.password,
        passwordError: f.passwordError,
        onAcknowledgedChanged: (value) =>
            setState(() => f.acknowledged = value),
        onPasswordChanged: (value) => setState(() {
          f
            ..password = value
            ..passwordError = null;
        }),
      ),
      (final _BlockedImportFlow f, _StepId.blocked) => _ImportBlockedStep(
        fileName: f.fileName,
        details: f.details,
      ),
      (_, _StepId.running) => _ProgressStep(
        isExport: flow is _ExportFlow,
        module: _progressModule,
        done: _progressDone,
        total: _progressTotal,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildBottomBar() {
    final flow = _flow;
    final step = _currentStep;
    if (flow == null || step == null || step == _StepId.running) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 14),
      child: Row(
        children: [
          TextButton(
            onPressed: _busy ? null : _goBack,
            child: const Text('上一步'),
          ),
          const Spacer(),
          switch ((flow, step)) {
            (final _ExportFlow f, _StepId.select) => FilledButton(
              onPressed: _busy || f.selected.isEmpty
                  ? null
                  : () {
                      if (f.needsCryptoStep) {
                        _goNext();
                      } else {
                        _startExport();
                      }
                    },
              child: Text(f.needsCryptoStep ? '继续' : '导出'),
            ),
            (final _ExportFlow f, _StepId.crypto) => FilledButton(
              onPressed: _busy || !f.canExportFromCrypto ? null : _startExport,
              child: const Text('导出'),
            ),
            (final _ImportFlow f, _StepId.select) => FilledButton(
              onPressed: _busy || f.selected.isEmpty ? null : _goNext,
              child: const Text('继续'),
            ),
            (final _ImportFlow f, _StepId.confirm) => FilledButton(
              onPressed: _busy || _confirmCooldown > 0 || !f.canConfirm
                  ? null
                  : _confirmAndRunImport,
              child: _unlocking
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _confirmCooldown > 0 ? '确认 ($_confirmCooldown)' : '确认',
                    ),
            ),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }

  Widget _transition(Widget child, Animation<double> animation) {
    final offset = _forward ? const Offset(0.25, 0) : const Offset(-0.25, 0);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: offset, end: Offset.zero).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubicEmphasized,
          ),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFullScreen = MediaQuery.sizeOf(context).width < _kCompactBreakpoint;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final stepKey = ValueKey((_flow?.runtimeType, _currentStep));
    final switcher = ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.easeInOutCubicEmphasized,
        switchOutCurve: Curves.easeInOutCubicEmphasized,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        ),
        transitionBuilder: _transition,
        child: KeyedSubtree(
          key: stepKey,
          child: _buildStepBody(),
        ),
      ),
    );

    final content = Column(
      mainAxisSize: isFullScreen ? MainAxisSize.max : MainAxisSize.min,
      children: [
        _buildHeader(isFullScreen: isFullScreen),
        if (isFullScreen)
          Expanded(child: switcher)
        else
          Flexible(
            child: AnimatedSize(
              duration: duration,
              curve: Curves.easeInOutCubicEmphasized,
              alignment: Alignment.topCenter,
              child: switcher,
            ),
          ),
        _buildBottomBar(),
      ],
    );

    return PopScope(
      canPop: !_busy,
      child: isFullScreen
          ? Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(title: const Text('导入/导出所有数据')),
                body: SafeArea(child: content),
              ),
            )
          : SafeArea(
              child: Dialog(
                clipBehavior: Clip.hardEdge,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 420,
                    maxWidth: 560,
                    maxHeight: 640,
                  ),
                  child: content,
                ),
              ),
            ),
    );
  }
}

class _DirectionStep extends StatelessWidget {
  const _DirectionStep({
    required this.busy,
    required this.onExport,
    required this.onImport,
  });

  final bool busy;
  final VoidCallback onExport;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: const Text('导出到压缩包'),
            enabled: !busy,
            onTap: onExport,
          ),
          ListTile(
            leading: const Icon(Icons.unarchive_outlined),
            title: const Text('从压缩包导入'),
            enabled: !busy,
            onTap: onImport,
          ),
        ],
      ),
    );
  }
}

class _ModuleSelectStep extends StatelessWidget {
  const _ModuleSelectStep({
    required this.available,
    required this.selected,
    required this.onToggle,
    this.encryptedModules = const {},
    this.fileName,
  });

  final Set<ArchiveModule> available;
  final Set<ArchiveModule> selected;
  final Set<ArchiveModule> encryptedModules;
  final void Function(ArchiveModule module, bool checked) onToggle;
  final String? fileName;

  @override
  Widget build(BuildContext context) {
    final lockColor = ColorScheme.of(context).onSurfaceVariant;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(12),
      children: [
        if (fileName != null)
          ListTile(
            dense: true,
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(
              fileName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        for (final module in ArchiveModule.values)
          if (available.contains(module))
            CheckboxListTile(
              value: selected.contains(module),
              onChanged: (value) => onToggle(module, value == true),
              title: Text(module.label),
              secondary: encryptedModules.contains(module)
                  ? Icon(Icons.lock_outline, size: 18, color: lockColor)
                  : null,
              controlAffinity: ListTileControlAffinity.leading,
            ),
      ],
    );
  }
}

class _ExportCryptoStep extends StatefulWidget {
  const _ExportCryptoStep({
    required this.encryptableModules,
    required this.encryptedModules,
    required this.initialPassword,
    required this.initialConfirm,
    required this.onEncryptChanged,
    required this.onModuleEncryptChanged,
    required this.onPasswordChanged,
  });

  final List<ArchiveModule> encryptableModules;
  final Set<ArchiveModule> encryptedModules;
  final String initialPassword;
  final String initialConfirm;
  final ValueChanged<bool> onEncryptChanged;
  final void Function(ArchiveModule module, bool checked)
  onModuleEncryptChanged;
  final void Function(String password, String confirm) onPasswordChanged;

  @override
  State<_ExportCryptoStep> createState() => _ExportCryptoStepState();
}

class _ExportCryptoStepState extends State<_ExportCryptoStep> {
  late final TextEditingController _password;
  late final TextEditingController _confirm;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _advancedExpanded = false;

  @override
  void initState() {
    super.initState();
    _password = TextEditingController(text: widget.initialPassword);
    _confirm = TextEditingController(text: widget.initialConfirm);
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _onPasswordInput(String value) {
    // 清空首行时顺带清空确认密码，避免重新输入时残留旧内容
    if (value.isEmpty && _confirm.text.isNotEmpty) {
      _confirm.clear();
    }
    widget.onPasswordChanged(value, _confirm.text);
  }

  void _onConfirmInput(String value) {
    widget.onPasswordChanged(_password.text, value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final encryptEnabled = widget.encryptedModules.isNotEmpty;
    final pwd = _password.text;
    final confirm = _confirm.text;
    final showConfirm = encryptEnabled && pwd.isNotEmpty;
    final error = !showConfirm
        ? null
        : pwd.length < 8
        ? '密码至少 8 位'
        : confirm.isNotEmpty && pwd != confirm
        ? '两次输入的密码不一致'
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CompactCheckboxRow(
            value: encryptEnabled,
            label: '加密导出',
            onChanged: widget.onEncryptChanged,
          ),
          const SizedBox(height: 12),
          _PasswordField(
            controller: _password,
            label: '密码',
            enabled: encryptEnabled,
            obscure: _obscurePassword,
            textInputAction: TextInputAction.next,
            onToggle: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            onChanged: _onPasswordInput,
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            child: showConfirm
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      _PasswordField(
                        controller: _confirm,
                        label: '确认密码',
                        obscure: _obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onToggle: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                        onChanged: _onConfirmInput,
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        _ErrorRow(text: error),
                      ],
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            child: !encryptEnabled
                ? const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: _WarningCard(
                      text: '明文导出的数据可能包含登录凭证、WebDAV 密码等敏感信息，请妥善保管，切勿上传或分享给他人。',
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _advancedExpanded = !_advancedExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _advancedExpanded ? 0.25 : 0,
                    duration: duration,
                    curve: Curves.easeInOutCubicEmphasized,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '高级',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            child: _advancedExpanded
                ? Padding(
                    padding: const EdgeInsets.only(left: 12, top: 2),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final module in widget.encryptableModules)
                          _CompactCheckboxRow(
                            value: widget.encryptedModules.contains(module),
                            label: module.label,
                            onChanged: (value) =>
                                widget.onModuleEncryptChanged(module, value),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ImportConfirmStep extends StatefulWidget {
  const _ImportConfirmStep({
    required this.warnings,
    required this.acknowledged,
    required this.encryptedSelected,
    required this.initialPassword,
    required this.passwordError,
    required this.onAcknowledgedChanged,
    required this.onPasswordChanged,
  });

  final List<ArchiveWarning> warnings;
  final bool acknowledged;
  final List<ArchiveModule> encryptedSelected;
  final String initialPassword;
  final String? passwordError;
  final ValueChanged<bool> onAcknowledgedChanged;
  final ValueChanged<String> onPasswordChanged;

  @override
  State<_ImportConfirmStep> createState() => _ImportConfirmStepState();
}

class _ImportConfirmStepState extends State<_ImportConfirmStep> {
  late final TextEditingController _password;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _password = TextEditingController(text: widget.initialPassword);
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final encryptedNames = widget.encryptedSelected
        .map((m) => m.label)
        .join('、');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ImportWarningCard(warnings: widget.warnings),
          if (widget.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            _CompactCheckboxRow(
              value: widget.acknowledged,
              onChanged: widget.onAcknowledgedChanged,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: '我已了解风险，这可能会导致'),
                    TextSpan(
                      text: '数据丢失',
                      style: TextStyle(
                        color: colors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(text: '或'),
                    TextSpan(
                      text: '软件损坏',
                      style: TextStyle(
                        color: colors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(text: '，仍要继续'),
                  ],
                ),
              ),
            ),
          ],
          if (widget.encryptedSelected.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '数据解密',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '$encryptedNames已加密，需要解密',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 10),
            _PasswordField(
              controller: _password,
              label: '密码',
              hintText: '至少 8 个字符',
              obscure: _obscure,
              onToggle: () => setState(() => _obscure = !_obscure),
              onChanged: widget.onPasswordChanged,
            ),
            if (widget.passwordError case final error?) ...[
              const SizedBox(height: 10),
              _ErrorRow(text: error),
            ],
          ],
        ],
      ),
    );
  }
}

class _ImportBlockedStep extends StatelessWidget {
  const _ImportBlockedStep({
    required this.fileName,
    required this.details,
  });

  final String fileName;
  final List<ArchiveWarning> details;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final baseStyle = TextStyle(
      color: colors.onErrorContainer,
      fontSize: 13,
      height: 1.4,
    );
    final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.w600);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(
              fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 8),
          Card.filled(
            color: colors.errorContainer,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text.rich(
                    TextSpan(
                      style: baseStyle,
                      children: [
                        const TextSpan(text: '此数据包格式主版本过高，当前应用'),
                        TextSpan(text: '无法导入', style: boldStyle),
                        const TextSpan(text: '\n请升级应用后再尝试导入'),
                      ],
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    Divider(
                      height: 20,
                      color: colors.onErrorContainer.withValues(alpha: 0.2),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: Center(
                            child: Icon(
                              Icons.arrow_drop_down,
                              size: 18,
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('版本不兼容', style: boldStyle),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ArchiveDiffBullets(
                      warnings: details,
                      textColor: colors.onErrorContainer,
                      accentColor: colors.onErrorContainer,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportWarningCard extends StatelessWidget {
  const _ImportWarningCard({required this.warnings});

  final List<ArchiveWarning> warnings;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final baseStyle = TextStyle(
      color: colors.onTertiaryContainer,
      fontSize: 13,
      height: 1.4,
    );
    final warnAccent = baseStyle.copyWith(
      fontWeight: FontWeight.w600,
      color: colors.error,
    );

    return Card.filled(
      color: colors.tertiaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              TextSpan(
                style: baseStyle,
                children: [
                  const TextSpan(text: '将覆盖或合并当前本地数据，原有配置将被替换且'),
                  TextSpan(text: '无法撤销', style: warnAccent),
                  const TextSpan(text: '\n建议先导出当前数据'),
                ],
              ),
            ),
            if (warnings.isNotEmpty) ...[
              Divider(
                height: 20,
                color: colors.onTertiaryContainer.withValues(alpha: 0.2),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: Center(
                      child: Icon(
                        Icons.arrow_drop_down,
                        size: 18,
                        color: colors.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: baseStyle,
                        children: [
                          TextSpan(text: '兼容性差异', style: warnAccent),
                          const TextSpan(text: '，部分数据可能无法识别或还原'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _ArchiveDiffBullets(
                warnings: warnings,
                textColor: colors.onTertiaryContainer,
                accentColor: colors.error,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArchiveDiffBullets extends StatelessWidget {
  const _ArchiveDiffBullets({
    required this.warnings,
    required this.textColor,
    required this.accentColor,
  });

  final List<ArchiveWarning> warnings;
  final Color textColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(color: textColor, fontSize: 13, height: 1.4);
    final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.w600);
    final accentStyle = boldStyle.copyWith(color: accentColor);

    Widget buildBullet(String label, String diff) {
      return Padding(
        padding: const EdgeInsets.only(left: 22),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 14,
              height: 18,
              child: Center(
                child: Icon(Icons.square, size: 6, color: textColor),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: baseStyle,
                  children: [
                    TextSpan(text: '$label  ', style: boldStyle),
                    TextSpan(text: diff, style: accentStyle),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < warnings.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          switch (warnings[i]) {
            FormatVersionWarning(:final version) => buildBullet(
              '归档格式',
              '$version → ${ConfigArchive.formatVersionString}',
            ),
            SourceAppWarning(:final sourceApp) => buildBullet(
              '应用来源',
              '$sourceApp → ${Constants.appName}',
            ),
            AppVersionWarning(:final versionName, :final versionCode) =>
              buildBullet(
                '应用版本',
                '${versionName != null ? 'v$versionName ($versionCode)' : '#$versionCode'}'
                    ' → v${BuildConfig.versionName} (${BuildConfig.versionCode})',
              ),
          },
        ],
      ],
    );
  }
}

class _CompactCheckboxRow extends StatelessWidget {
  const _CompactCheckboxRow({
    required this.value,
    required this.onChanged,
    this.label,
    this.child,
  }) : assert(label != null || child != null);

  final bool value;
  final String? label;
  final Widget? child;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Checkbox(
              value: value,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => onChanged(v == true),
            ),
            const SizedBox(width: 8),
            Expanded(child: child ?? Text(label!)),
          ],
        ),
      ),
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context).error;
    return Row(
      children: [
        Icon(Icons.warning_amber_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(color: color, fontSize: 13)),
        ),
      ],
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Card.filled(
      color: colors.tertiaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: colors.onTertiaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: colors.onTertiaryContainer,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.isExport,
    required this.module,
    required this.done,
    required this.total,
  });

  final bool isExport;
  final ArchiveModule? module;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final action = isExport ? '导出' : '导入';
    final progress = total == 0 ? null : done / total;
    final current = module;
    final displayIndex = total == 0 ? 0 : (done + 1).clamp(1, total);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 56,
              child: CircularProgressIndicator(value: progress),
            ),
            const SizedBox(height: 16),
            Text(
              current == null
                  ? '正在$action…'
                  : '正在$action「${current.label}」 $displayIndex / $total',
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.obscure,
    required this.onToggle,
    required this.onChanged,
    this.hintText,
    this.enabled = true,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String label;
  final String? hintText;
  final bool obscure;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: textInputAction,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          onPressed: enabled ? onToggle : null,
          icon: Icon(
            obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
        ),
      ),
    );
  }
}
