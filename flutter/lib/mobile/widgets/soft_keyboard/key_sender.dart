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

  /// Sends to the session of [ffi]. The calls are synchronous: each event is
  /// handed to the session before the next one, so Shift down → key → Shift up
  /// reach the host in that order without a queue.
  factory SoftKeySender.forSession(FFI ffi) {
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
        if (!ffi.ffiModel.isPeerAndroid) {
          bind.sessionHandleFlutterKeyEventSync(
              sessionId: ffi.sessionId,
              character: '',
              usbHid: hid,
              // No lock bits: the host turns Caps Lock off and the on-screen
              // Shift decides the case.
              lockModes: 0,
              downOrUp: down);
          return;
        }
        final name = _legacyNames[hid];
        if (name == null) return;
        bind.sessionInputKeySync(
            sessionId: ffi.sessionId,
            name: name,
            down: down,
            press: false,
            alt: false,
            ctrl: false,
            shift: false,
            command: false);
      },
      onText: (text) =>
          bind.sessionInputStringSync(sessionId: ffi.sessionId, value: text),
    );
  }

  final bool Function() allowed;
  final bool mapMode;
  final void Function(int hid, bool down) onKey;
  final void Function(String text) onText;
  final Set<int> _down = {};

  /// Held characters whose Shift was added by [charDown].
  int _shiftAdds = 0;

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

  /// Presses one character; the key stays down until [charUp], so games that
  /// poll key state see it and holding a letter holds the key. [upper] asks
  /// for the shifted letter. Returns null when nothing stays down (characters
  /// with no US key are typed as text at once).
  CharPress? charDown(String ch, {bool upper = false}) {
    if (!allowed()) return null;
    final stroke = strokeFor(ch);
    if (stroke.hid == 0 || !mapMode) {
      onText(upper ? ch.toUpperCase() : ch);
      return null;
    }
    final wantShift = stroke.shift || upper;
    final shiftHeld = _down.contains(Hid.shiftLeft);
    var shift = _ShiftChange.none;
    if (wantShift && !shiftHeld) {
      down(Hid.shiftLeft);
      shift = _ShiftChange.added;
      _shiftAdds++;
    } else if (wantShift && _shiftAdds > 0) {
      // Another held character added Shift; share it.
      shift = _ShiftChange.added;
      _shiftAdds++;
    } else if (!wantShift && shiftHeld) {
      up(Hid.shiftLeft);
      shift = _ShiftChange.removed;
    }
    down(stroke.hid);
    return CharPress._(stroke.hid, shift);
  }

  /// Releases a character from [charDown] and undoes its Shift change.
  /// [keyUp] false leaves the key down (another finger still holds it).
  void charUp(CharPress p, {bool keyUp = true}) {
    if (keyUp) up(p.hid);
    switch (p._shift) {
      case _ShiftChange.added:
        if (--_shiftAdds == 0) up(Hid.shiftLeft);
      case _ShiftChange.removed:
        down(Hid.shiftLeft);
      case _ShiftChange.none:
        break;
    }
  }

  /// Releases every key still down on the remote device.
  void releaseAll() {
    _shiftAdds = 0;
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

enum _ShiftChange { none, added, removed }

/// A character key held down by [SoftKeySender.charDown].
class CharPress {
  CharPress._(this.hid, this._shift);
  final int hid;
  final _ShiftChange _shift;
}
