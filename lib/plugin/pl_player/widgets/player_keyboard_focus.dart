import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart'
    show
        MethodChannel,
        MissingPluginException,
        PlatformException,
        TextInputClient;
import 'package:flutter/widgets.dart';

class PlayerKeyboardFocus extends StatefulWidget {
  const PlayerKeyboardFocus({
    super.key,
    required this.onKeyEvent,
    required this.child,
  });

  final FocusOnKeyEventCallback onKeyEvent;
  final Widget child;

  static const _channel = MethodChannel('piliplus/player_keyboard');

  static Future<void> restoreWindowsIme() => _setImeDetached(false);

  static Future<void> _setImeDetached(bool detached) async {
    try {
      await _channel.invokeMethod<void>('setActive', detached);
    } on MissingPluginException {
      debugPrint('Player IME channel is unavailable.');
    } on PlatformException catch (error) {
      debugPrint('Failed to update the player IME context: $error');
    }
  }

  @override
  State<PlayerKeyboardFocus> createState() => _PlayerKeyboardFocusState();
}

class _PlayerKeyboardFocusState extends State<PlayerKeyboardFocus> {
  static final _windowsPlayerNodes = <FocusNode>{};

  final _windowsNode = Platform.isWindows ? FocusNode() : null;

  @override
  void initState() {
    super.initState();
    if (_windowsNode case final node?) {
      if (_windowsPlayerNodes.isEmpty) {
        FocusManager.instance.addListener(_syncWindowsPlayerFocus);
      }
      _windowsPlayerNodes.add(node);
    }
  }

  @override
  void dispose() {
    if (_windowsNode case final node?) {
      _windowsPlayerNodes.remove(node);
      node.dispose();
      if (_windowsPlayerNodes.isEmpty) {
        FocusManager.instance.removeListener(_syncWindowsPlayerFocus);
        unawaited(PlayerKeyboardFocus.restoreWindowsIme());
      }
    }
    super.dispose();
  }

  static bool _hasTextInputClient(FocusNode? focus) {
    var hasClient = false;
    focus?.context?.visitAncestorElements((element) {
      hasClient =
          element is StatefulElement && element.state is TextInputClient;
      return !hasClient;
    });
    return hasClient;
  }

  static void _syncWindowsPlayerFocus() {
    final focus = FocusManager.instance.primaryFocus;
    final detachIme =
        focus != null &&
        (_windowsPlayerNodes.contains(focus) ||
            focus.ancestors.any(_windowsPlayerNodes.contains)) &&
        !_hasTextInputClient(focus);
    unawaited(PlayerKeyboardFocus._setImeDetached(detachIme));
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      focusNode: _windowsNode,
      onKeyEvent: (node, event) {
        if (_windowsNode != null &&
            _hasTextInputClient(FocusManager.instance.primaryFocus)) {
          return KeyEventResult.ignored;
        }
        return widget.onKeyEvent(node, event);
      },
      child: widget.child,
    );
  }
}
