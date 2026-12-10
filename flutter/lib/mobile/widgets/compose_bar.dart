import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';
import '../pages/remote_page.dart' show sendPrompt;
import 'compose_text.dart';

const _kOptionComposeEnter = 'compose-enter';
const _kOptionComposeLive = 'compose-live';
const _kOptionComposeHistory = 'compose-history';

/// A visible text box above the phone keyboard. Text is typed with the
/// phone's own keyboard (autocorrect, swipe, voice) and sent when ready.
class ComposeBar extends StatefulWidget {
  const ComposeBar({
    super.key,
    required this.ffi,
    required this.peerId,
    required this.controller,
    required this.focusNode,
    required this.onDirectKeys,
  });

  final FFI ffi;
  final String peerId;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onDirectKeys;

  @override
  State<ComposeBar> createState() => _ComposeBarState();
}

class _ComposeBarState extends State<ComposeBar> {
  late ComposeEnter _enter;
  late bool _live;
  late List<String> _history;
  bool _sending = false;

  FFI get ffi => widget.ffi;
  bool get _isMac => ffi.ffiModel.pi.platform == kPeerPlatformMacOS;

  String _option(String key) =>
      bind.mainGetPeerOptionSync(id: widget.peerId, key: key);
  void _setOption(String key, String value) =>
      bind.mainSetPeerOption(id: widget.peerId, key: key, value: value);

  @override
  void initState() {
    super.initState();
    _enter = ComposeEnter.fromOption(_option(_kOptionComposeEnter));
    _live = _option(_kOptionComposeLive) == 'Y';
    _history = decodeHistory(_option(_kOptionComposeHistory));
  }

  bool get _canType =>
      ffi.inputModel.keyboardInputAllowed &&
      ffi.ffiModel.keyboard &&
      !ffi.ffiModel.viewOnly;

  bool get _canPaste =>
      isAndroid &&
      ffi.ffiModel.permissions['clipboard'] != false &&
      !bind.sessionGetToggleOptionSync(
          sessionId: ffi.sessionId, arg: 'disable-clipboard');

  void _runOps(List<ComposeOp> ops) {
    for (final op in ops) {
      switch (op) {
        case ComposeType(:final text):
          // Sync, like inputKey below: Enter must not overtake the text.
          bind.sessionInputStringSync(sessionId: ffi.sessionId, value: text);
        case ComposeEnterKey():
          ffi.inputModel.inputKey('VK_RETURN');
      }
    }
  }

  Future<void> _paste(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    await ffi.invokeMethod('try_sync_clipboard');
    // The clipboard and the key press travel separately; give the remote
    // device time to receive the clipboard before pasting.
    await Future.delayed(const Duration(milliseconds: 300));
    sendPrompt(_isMac, 'VK_V');
  }

  Future<void> _send({required bool pressEnterAfter}) async {
    final text = widget.controller.text;
    if (!_canType || _sending) return;
    if (text.trim().isEmpty) {
      if (pressEnterAfter) ffi.inputModel.inputKey('VK_RETURN');
      return;
    }
    setState(() => _sending = true);
    try {
      if (text.length > kComposeTypeLimit && _canPaste) {
        await _paste(text);
        if (pressEnterAfter) ffi.inputModel.inputKey('VK_RETURN');
      } else {
        if (text.length > kComposeTypeLimit) {
          showToast(translate(
              'Long text is typed slowly because clipboard sharing is off.'));
        }
        _runOps(planTyping(text, pressEnterAfter: pressEnterAfter));
      }
      _history = pushHistory(_history, text);
      _setOption(_kOptionComposeHistory, jsonEncode(_history));
      widget.controller.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _onChanged(String _) {
    if (!_live || !_canType) return;
    final commit = takeLiveCommit(widget.controller.value);
    if (commit == null) return;
    _runOps(planTyping(commit));
    widget.controller.clear();
  }

  void _onSubmitted(String _) {
    if (_live) {
      _send(pressEnterAfter: true);
    } else {
      _send(pressEnterAfter: _enter == ComposeEnter.sendEnter);
    }
    widget.focusNode.requestFocus();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    // Backspace in an empty box deletes on the remote device. Some keyboards
    // only report it as a key event when the box is empty.
    if (_canType &&
        event is! KeyUpEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        widget.controller.text.isEmpty) {
      ffi.inputModel.inputKey('VK_BACK');
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _showHistory() {
    if (_history.isEmpty) {
      showToast(translate('Nothing sent yet'));
      return;
    }
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: _history
              .map((text) => ListTile(
                    title: Text(text,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      Navigator.pop(context);
                      widget.controller.value = TextEditingValue(
                          text: text,
                          selection:
                              TextSelection.collapsed(offset: text.length));
                      widget.focusNode.requestFocus();
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _menu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.tune, color: Colors.white),
      tooltip: translate('Typing options'),
      onSelected: (value) {
        setState(() {
          if (value == _kOptionComposeLive) {
            _live = !_live;
            _setOption(_kOptionComposeLive, _live ? 'Y' : '');
          } else {
            _enter = ComposeEnter.fromOption(value);
            _setOption(_kOptionComposeEnter, _enter.option);
          }
        });
        widget.focusNode.requestFocus();
      },
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          value: _kOptionComposeLive,
          checked: _live,
          child: Text(translate('Send words as I type')),
        ),
        const PopupMenuDivider(),
        for (final (mode, label) in [
          (ComposeEnter.newline, 'Enter adds a new line'),
          (ComposeEnter.send, 'Enter sends'),
          (ComposeEnter.sendEnter, 'Enter sends and presses Enter'),
        ])
          CheckedPopupMenuItem(
            value: mode.option,
            checked: !_live && _enter == mode,
            enabled: !_live,
            child: Text(translate(label)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final canType = _canType;
    final newlineOnEnter = !_live && _enter == ComposeEnter.newline;
    return Material(
      color: const Color(0xEE000000),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              icon: const Icon(Icons.keyboard_alt_outlined, color: Colors.white),
              tooltip: translate('Type keys directly'),
              onPressed: widget.onDirectKeys,
            ),
            IconButton(
              icon: const Icon(Icons.history, color: Colors.white),
              tooltip: translate('Recently sent'),
              onPressed: _showHistory,
            ),
            Expanded(
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onKeyEvent,
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  enabled: canType,
                  autofocus: true,
                  autocorrect: true,
                  minLines: 1,
                  maxLines: 4,
                  keyboardType: newlineOnEnter
                      ? TextInputType.multiline
                      : TextInputType.text,
                  textInputAction: newlineOnEnter
                      ? TextInputAction.newline
                      : TextInputAction.send,
                  onChanged: _onChanged,
                  onSubmitted: newlineOnEnter ? null : _onSubmitted,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Colors.white,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: translate(canType
                        ? (_live ? 'Words are sent as you type' : 'Type here, then send')
                        : 'Typing is turned off on the remote device'),
                    hintStyle: const TextStyle(color: Colors.white54),
                  ),
                ),
              ),
            ),
            _menu(),
            IconButton(
              icon: Icon(Icons.send,
                  color: canType && !_sending ? MyTheme.accent : Colors.white24),
              tooltip: translate('Send'),
              onPressed: canType && !_sending
                  ? () {
                      _send(pressEnterAfter: _enter == ComposeEnter.sendEnter);
                      widget.focusNode.requestFocus();
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
