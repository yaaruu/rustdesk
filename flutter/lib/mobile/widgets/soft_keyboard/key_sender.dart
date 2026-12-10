import 'package:flutter/foundation.dart';

import '../../../models/model.dart';
import '../../../models/platform_model.dart';
import 'layout.dart';

/// Sends the app-drawn keyboard's keys to the remote device as real key
/// presses (map mode: USB HID usage → host scancode, separate down/up).
///
/// Tracks which keys are down so [releaseAll] can lift them and Shift can be
/// added or removed around a character.
class SoftKeySender {
  SoftKeySender({
    required this.allowed,
    required this.mapMode,
    required this.onKey,
    required this.onText,
  });

  /// Sends to the session of [ffi].
  ///
  /// FFI calls are async and run on a Rust thread pool, so two calls made in
  /// the same frame can arrive out of order. Every event is chained on one
  /// future so Shift down → key → Shift up reach the host in that order.
  factory SoftKeySender.forSession(FFI ffi) {
    Future<void> queue = Future.value();
    // A failed call must not stop every later key from being sent.
    void enqueue(Future<void> Function() call) => queue = queue
        .then((_) => call())
        .catchError((Object e) => debugPrint('soft keyboard: send failed: $e'));
    final input = ffi.inputModel;
    return SoftKeySender(
      allowed: () =>
          input.keyboardPerm &&
          input.keyboardInputAllowed &&
          !input.isViewOnly &&
          !input.isViewCamera,
      // An Android peer cannot simulate scancodes; it gets text and the few
      // named keys it understands instead.
      mapMode: !ffi.ffiModel.isPeerAndroid,
      onKey: (hid, down) {
        final sessionId = ffi.sessionId;
        if (!ffi.ffiModel.isPeerAndroid) {
          enqueue(() => bind.sessionHandleFlutterKeyEvent(
              sessionId: sessionId,
              character: '',
              usbHid: hid,
              // No lock bits: the host turns Caps Lock off and the on-screen
              // Shift decides the case.
              lockModes: 0,
              downOrUp: down));
          return;
        }
        final name = _legacyNames[hid];
        if (name == null) return;
        enqueue(() => bind.sessionInputKey(
            sessionId: sessionId,
            name: name,
            down: down,
            press: false,
            alt: false,
            ctrl: false,
            shift: false,
            command: false));
      },
      onText: (text) {
        final sessionId = ffi.sessionId;
        enqueue(
            () => bind.sessionInputString(sessionId: sessionId, value: text));
      },
    );
  }

  final bool Function() allowed;
  final bool mapMode;
  final void Function(int hid, bool down) onKey;
  final void Function(String text) onText;
  final Set<int> _down = {};

  bool isDown(int hid) => _down.contains(hid);

  /// Presses [hid]. Pressing a key that is already down sends another
  /// key-down, which the host treats as auto-repeat.
  void down(int hid) {
    if (!allowed()) return;
    _down.add(hid);
    onKey(hid, true);
  }

  void up(int hid) {
    if (!_down.remove(hid)) return;
    onKey(hid, false);
  }

  void tap(int hid) {
    down(hid);
    up(hid);
  }

  /// Types one character. [upper] asks for the shifted letter.
  void typeChar(String ch, {bool upper = false}) {
    if (!allowed()) return;
    final stroke = strokeFor(ch);
    if (stroke.hid == 0 || !mapMode) {
      onText(upper ? ch.toUpperCase() : ch);
      return;
    }
    final wantShift = stroke.shift || upper;
    final shiftHeld = _down.contains(Hid.shiftLeft);
    if (wantShift == shiftHeld) {
      tap(stroke.hid);
    } else if (wantShift) {
      down(Hid.shiftLeft);
      tap(stroke.hid);
      up(Hid.shiftLeft);
    } else {
      up(Hid.shiftLeft);
      tap(stroke.hid);
      down(Hid.shiftLeft);
    }
  }

  /// Releases every key still down on the remote device.
  void releaseAll() {
    for (final hid in _down.toList()) {
      up(hid);
    }
  }

  static const _legacyNames = {
    Hid.enter: 'VK_RETURN',
    Hid.escape: 'VK_ESCAPE',
    Hid.backspace: 'VK_BACK',
    Hid.tab: 'VK_TAB',
    Hid.space: 'VK_SPACE',
    Hid.home: 'VK_HOME',
    Hid.end: 'VK_END',
    Hid.pageUp: 'VK_PRIOR',
    Hid.pageDown: 'VK_NEXT',
    Hid.delete: 'VK_DELETE',
    Hid.insert: 'VK_INSERT',
    Hid.arrowLeft: 'VK_LEFT',
    Hid.arrowUp: 'VK_UP',
    Hid.arrowRight: 'VK_RIGHT',
    Hid.arrowDown: 'VK_DOWN',
  };
}
