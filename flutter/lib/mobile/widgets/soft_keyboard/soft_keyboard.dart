import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'key_sender.dart';
import 'layout.dart';

/// App-drawn keyboard laid out like the AOSP keyboard. Keys go to the remote
/// device as real key presses; the phone's input method is never used.
///
/// Character keys are sent when the finger lifts (long-press picks the
/// symbol hint, sliding moves to the next key, as on the phone keyboard).
/// Action keys (arrows, Backspace, Enter, Esc...) go down on touch and up on
/// release; Backspace, Delete and arrows repeat while held. Ctrl, Alt, Win and
/// Shift: hold for a chord, tap = next key only, double tap = locked.
class SoftKeyboard extends StatefulWidget {
  const SoftKeyboard({
    super.key,
    required this.sender,
    required this.onHide,
    required this.onPhoneKeyboard,
  });

  final SoftKeySender sender;
  final VoidCallback onHide;

  /// Switches to the phone's own keyboard with the compose bar.
  final VoidCallback onPhoneKeyboard;

  @override
  State<SoftKeyboard> createState() => _SoftKeyboardState();
}

enum _ModState { off, once, locked }

class _Mod {
  _Mod(this.hid);
  final int hid;
  _ModState state = _ModState.off;
  int holders = 0;
  bool usedWhileHeld = false;
  DateTime lastTap = DateTime.fromMillisecondsSinceEpoch(0);
  bool get active => state != _ModState.off || holders > 0;
}

enum _Extra { phoneKeyboard, hide }

class _Box {
  _Box(this.rect, {required this.bar, this.spec, this.extra});
  final Rect rect;

  /// In the top or bottom bar rather than a letter-page row.
  final bool bar;
  final KeySpec? spec;
  final _Extra? extra;
}

class _Touch {
  _Touch(this.box);
  _Box box;
  bool alternate = false;
  Timer? timer;
}

const _kLongPress = Duration(milliseconds: 350);
const _kRepeatDelay = Duration(milliseconds: 400);
const _kRepeatEvery = Duration(milliseconds: 50);
const _kDoubleTap = Duration(milliseconds: 350);
/// Height of each bar relative to a letter row.
const _kBarScale = 0.8;
const _kMaxRows = 5;
const _kHeightUnits = _kBarScale * 2 + _kMaxRows;

class _SoftKeyboardState extends State<SoftKeyboard>
    with WidgetsBindingObserver {
  SoftKeySender get _sender => widget.sender;
  /// Bumped to repaint the keyboard without rebuilding widgets.
  final _repaint = ValueNotifier<int>(0);
  void _redraw() => _repaint.value++;
  final Map<int, _Mod> _mods = {
    for (final hid in [
      Hid.controlLeft,
      Hid.altLeft,
      Hid.metaLeft,
      Hid.shiftLeft
    ])
      hid: _Mod(hid)
  };
  final Map<int, _Touch> _touches = {};
  KeyPage _page = KeyPage.letters;
  List<_Box> _boxes = const [];
  Size _laidOut = Size.zero;
  double _rowHeight = 0;

  bool get _shiftActive => _mods[Hid.shiftLeft]!.active;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releaseEverything();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _releaseEverything();
      _redraw();
    }
  }

  void _releaseEverything() {
    for (final t in _touches.values) {
      t.timer?.cancel();
    }
    _touches.clear();
    for (final m in _mods.values) {
      m.state = _ModState.off;
      m.holders = 0;
    }
    _sender.releaseAll();
  }

  // ---- layout ----

  void _layout(Size size) {
    if (size == _laidOut && _boxes.isNotEmpty) return;
    _laidOut = size;
    final rows = <({List<Object> keys, double padL, double padR, bool bar})>[
      (
        keys: <Object>[...topBar, _Extra.phoneKeyboard, _Extra.hide],
        padL: 0,
        padR: 0,
        bar: true
      ),
      for (final r in rowsFor(_page))
        (keys: r.keys, padL: r.padLeft, padR: r.padRight, bar: false),
      (keys: bottomBar, padL: 0, padR: 0, bar: true),
    ];
    final letterRows = rows.length - 2;
    final barH = size.height / _kHeightUnits * _kBarScale;
    // Pages with fewer rows than the letters page get taller keys, so the
    // keyboard height (and the remote view above it) never changes.
    final rowH = (size.height - barH * 2) / letterRows;
    _rowHeight = size.height / _kHeightUnits;
    final boxes = <_Box>[];
    var y = 0.0;
    for (final row in rows) {
      final h = row.bar ? barH : rowH;
      final units = row.keys.fold<double>(
              0, (s, k) => s + (k is KeySpec ? k.flex : 1.0)) +
          row.padL +
          row.padR;
      final unit = size.width / units;
      var x = row.padL * unit;
      for (final k in row.keys) {
        final w = (k is KeySpec ? k.flex : 1.0) * unit;
        final rect = Rect.fromLTWH(x, y, w, h);
        boxes.add(k is KeySpec
            ? _Box(rect, bar: row.bar, spec: k)
            : _Box(rect, bar: row.bar, extra: k as _Extra));
        x += w;
      }
      y += h;
    }
    _boxes = boxes;
  }

  void _setPage(KeyPage page) {
    if (page == _page) return;
    if (page != KeyPage.letters) {
      final shift = _mods[Hid.shiftLeft]!;
      shift.state = _ModState.off;
      _syncMod(shift);
    }
    _page = page;
    // Rebuild so LayoutBuilder lays the new page out at the current size.
    setState(() => _laidOut = Size.zero);
  }

  /// Key under [p]. Gaps and row padding belong to the nearest key in the
  /// row, so there are no dead spots.
  _Box? _hit(Offset p) {
    if (_boxes.isEmpty) return null;
    final y = p.dy.clamp(0.0, _laidOut.height - 0.01);
    _Box? best;
    var bestDx = double.infinity;
    for (final b in _boxes) {
      if (y < b.rect.top || y >= b.rect.bottom) continue;
      if (b.rect.left <= p.dx && p.dx < b.rect.right) return b;
      final dx = p.dx < b.rect.left ? b.rect.left - p.dx : p.dx - b.rect.right;
      if (dx < bestDx) {
        bestDx = dx;
        best = b;
      }
    }
    return best;
  }

  // ---- modifiers ----

  /// The remote key is down while the modifier is locked, or held by a
  /// finger once another key was pressed with it. Nothing is sent for a bare
  /// tap: a lone Alt or Win press opens menus on the remote device.
  void _syncMod(_Mod m) {
    final shouldBeDown = m.state == _ModState.locked ||
        (m.holders > 0 && m.usedWhileHeld);
    if (shouldBeDown && !_sender.isDown(m.hid)) {
      _sender.down(m.hid);
    } else if (!shouldBeDown && _sender.isDown(m.hid)) {
      _sender.up(m.hid);
    }
  }

  /// Presses the active modifiers before a key. For a character, Shift is
  /// left to [SoftKeySender.typeChar], which adds or removes it per character;
  /// pressing it here as well would send bare Shift taps for '1' or ','.
  void _beforeKey({bool char = false}) {
    for (final m in _mods.values) {
      if (m.holders > 0) m.usedWhileHeld = true;
      if (char && m.hid == Hid.shiftLeft) continue;
      if ((m.holders > 0 || m.state == _ModState.once) &&
          !_sender.isDown(m.hid)) {
        _sender.down(m.hid);
      }
    }
  }

  void _afterKey() {
    for (final m in _mods.values) {
      if (m.state == _ModState.once) {
        m.state = _ModState.off;
        _syncMod(m);
      }
    }
  }

  void _modDown(_Mod m) {
    if (m.holders++ == 0) m.usedWhileHeld = false;
    _syncMod(m);
  }

  void _modUp(_Mod m, {required bool cancelled}) {
    if (m.holders == 0) return;
    // With two fingers on one modifier, only the last lift counts as a tap.
    if (--m.holders == 0 && !m.usedWhileHeld && !cancelled) {
      final now = DateTime.now();
      switch (m.state) {
        case _ModState.off:
          m.state = _ModState.once;
        case _ModState.once:
          m.state = now.difference(m.lastTap) < _kDoubleTap
              ? _ModState.locked
              : _ModState.off;
        case _ModState.locked:
          m.state = _ModState.off;
      }
      m.lastTap = now;
    }
    _syncMod(m);
  }

  // ---- pointer handling ----

  void _onDown(PointerDownEvent e) {
    final box = _hit(e.localPosition);
    if (box == null) return;
    HapticFeedback.lightImpact();
    final t = _Touch(box);
    _touches[e.pointer] = t;
    final spec = box.spec;
    if (spec != null) {
      switch (spec.kind) {
        case KeyKind.char:
          _startLongPress(t);
        case KeyKind.action:
          // A second finger on a key that is already held does nothing.
          if (_heldElsewhere(t, spec.hid)) break;
          _beforeKey();
          _sender.down(spec.hid);
          if (spec.repeat) {
            t.timer = Timer(_kRepeatDelay, () {
              t.timer = Timer.periodic(
                  _kRepeatEvery, (_) => _sender.down(spec.hid));
            });
          }
        case KeyKind.modifier:
        case KeyKind.shift:
          _modDown(_mods[_modHid(spec)]!);
        case KeyKind.page:
          break;
      }
    }
    _redraw();
  }

  bool _heldElsewhere(_Touch t, int hid) => _touches.values.any((o) =>
      o != t && o.box.spec?.kind == KeyKind.action && o.box.spec!.hid == hid);

  void _startLongPress(_Touch t) {
    t.timer?.cancel();
    t.timer = null;
    if (t.box.spec?.hint == null) return;
    t.timer = Timer(_kLongPress, () {
      t.alternate = true;
      HapticFeedback.lightImpact();
      _redraw();
    });
  }

  void _onMove(PointerMoveEvent e) {
    final t = _touches[e.pointer];
    if (t == null || t.alternate || t.box.spec?.kind != KeyKind.char) return;
    final box = _hit(e.localPosition);
    if (box == null || box == t.box || box.spec?.kind != KeyKind.char) return;
    t.box = box;
    _startLongPress(t);
    _redraw();
  }

  void _onUp(PointerEvent e, {bool cancelled = false}) {
    final t = _touches.remove(e.pointer);
    if (t == null) return;
    t.timer?.cancel();
    final spec = t.box.spec;
    if (spec == null) {
      if (!cancelled) {
        _releaseEverything();
        t.box.extra == _Extra.hide ? widget.onHide() : widget.onPhoneKeyboard();
      }
      return;
    }
    switch (spec.kind) {
      case KeyKind.char:
        if (!cancelled) {
          final ch = t.alternate ? spec.hint! : spec.text!;
          final isLetter = !t.alternate && _page == KeyPage.letters &&
              ch.toUpperCase() != ch.toLowerCase();
          _beforeKey(char: true);
          _sender.typeChar(ch, upper: isLetter && _shiftActive);
          _afterKey();
        }
      case KeyKind.action:
        if (_heldElsewhere(t, spec.hid)) break;
        _sender.up(spec.hid);
        _afterKey();
      case KeyKind.modifier:
      case KeyKind.shift:
        _modUp(_mods[_modHid(spec)]!, cancelled: cancelled);
      case KeyKind.page:
        if (!cancelled) {
          _setPage(spec.page == _page ? KeyPage.letters : spec.page!);
        }
    }
    _redraw();
  }

  static int _modHid(KeySpec spec) =>
      spec.kind == KeyKind.shift ? Hid.shiftLeft : spec.hid;

  _Mod? _modFor(KeySpec? spec) => spec != null &&
          (spec.kind == KeyKind.modifier || spec.kind == KeyKind.shift)
      ? _mods[_modHid(spec)]
      : null;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final landscape = mq.size.width > mq.size.height;
    final rowH = (mq.size.height * (landscape ? 0.09 : 0.055))
        .clamp(32.0, 56.0);
    return SafeArea(
      top: false,
      child: SizedBox(
        height: rowH * _kHeightUnits,
        child: LayoutBuilder(builder: (context, c) {
          _layout(c.biggest);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: (e) => _onUp(e, cancelled: true),
            child: RepaintBoundary(
              child: CustomPaint(
                size: c.biggest,
                painter: _KeyboardPainter(this),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _KeyboardPainter extends CustomPainter {
  _KeyboardPainter(this.s) : super(repaint: s._repaint);
  final _SoftKeyboardState s;

  static const _bg = Color(0xFF1F2023);
  static const _key = Color(0xFF3C3D41);
  static const _special = Color(0xFF2B2C30);
  static const _pressed = Color(0xFF65676D);
  static const _accent = Color(0xFF8AB4F8);
  static const _text = Color(0xFFF1F3F4);
  static const _hint = Color(0xFF9AA0A6);
  static final Map<String, TextPainter> _texts = {};

  TextPainter _label(String text, double size, Color color) =>
      _texts.putIfAbsent('$text|$size|$color', () {
        return TextPainter(
          text: TextSpan(
              text: text, style: TextStyle(fontSize: size, color: color)),
          textDirection: TextDirection.ltr,
        )..layout();
      });

  String _shown(KeySpec spec) {
    if (spec.kind == KeyKind.shift) {
      return s._mods[Hid.shiftLeft]!.state == _ModState.locked ? '⇪' : '⇧';
    }
    if (spec.kind == KeyKind.char && s._page == KeyPage.letters &&
        s._shiftActive) {
      return spec.label.toUpperCase();
    }
    return spec.label;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _bg);
    final pressed = {for (final t in s._touches.values) t.box};
    final rowH = s._rowHeight;
    final fill = Paint();
    for (final b in s._boxes) {
      final r = RRect.fromRectAndRadius(
          b.rect.deflate(2.5), const Radius.circular(6));
      final spec = b.spec;
      final mod = s._modFor(spec);
      final isChar = spec?.kind == KeyKind.char;
      fill.color = pressed.contains(b)
          ? _pressed
          : mod != null && mod.active
              ? const Color(0x598AB4F8)
              : isChar && !b.bar
                  ? _key
                  : _special;
      canvas.drawRRect(r, fill);
      if (mod != null && mod.state == _ModState.locked) {
        canvas.drawRect(
            Rect.fromLTWH(r.left + 8, r.bottom - 4, r.width - 16, 2),
            Paint()..color = _accent);
      }
      final text = spec != null
          ? _shown(spec)
          : (b.extra == _Extra.hide ? '▾' : '⌨');
      final fontSize = (isChar && !b.bar) || text.length == 1
          ? rowH * 0.42
          : rowH * 0.3;
      var tp = _label(text, fontSize, _text);
      // Shrink labels that don't fit their key ("Home" in a narrow key).
      final room = b.rect.width - 8;
      if (tp.width > room) {
        tp = _label(text, (fontSize * room / tp.width).floorToDouble(), _text);
      }
      tp.paint(canvas, b.rect.center - Offset(tp.width / 2, tp.height / 2));
      final hint = spec?.hint;
      if (hint != null) {
        final hp = _label(hint, rowH * 0.22, _hint);
        hp.paint(canvas,
            Offset(r.right - hp.width - 4, r.top + 2));
      }
    }
    // Key preview above each held character key.
    for (final t in s._touches.values) {
      final spec = t.box.spec;
      if (spec == null || spec.kind != KeyKind.char) continue;
      final text = t.alternate ? spec.hint! : _shown(spec);
      final w = t.box.rect.width.clamp(rowH * 1.1, rowH * 1.6);
      final rect = Rect.fromCenter(
        center: Offset(
            t.box.rect.center.dx.clamp(w / 2, size.width - w / 2),
            (t.box.rect.top - rowH * 0.7).clamp(rowH * 0.7, size.height)),
        width: w,
        height: rowH * 1.3,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          Paint()..color = t.alternate ? _accent : _pressed);
      final tp = _label(text, rowH * 0.6, t.alternate ? _bg : _text);
      tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_KeyboardPainter old) => old.s != s;
}
