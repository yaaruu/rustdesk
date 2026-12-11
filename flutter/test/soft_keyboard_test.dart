import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/soft_keyboard/key_sender.dart';
import 'package:flutter_hbb/mobile/widgets/soft_keyboard/soft_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';

// Landscape phone: 800x400 logical px. Row height = 400 * 0.09 = 36; a bar
// above (Esc ... Fn, ⌨, ▾: 8 keys) and below (Ctrl Alt Win ← ↑ ↓ →: 7 keys),
// each 0.8 rows tall, with five letter rows between. Every letter-page row is
// 10 key units wide (80 px per unit).
const _w = 800.0;
const _h = 400.0;
const _rowH = 36.0;
const _barH = _rowH * 0.8;
const _kbH = _rowH * 6.6;
const _unit = _w / 10;

class _Harness {
  final events = <String>[];
  late final sender = SoftKeySender(
    allowed: () => true,
    mapMode: true,
    onKey: (hid, down) =>
        events.add('${down ? '+' : '-'}${hid.toRadixString(16)}'),
    onText: (text) => events.add('text:$text'),
  );
  var hidden = false;
  var phone = false;

  /// null: no lock key, as when the mouse lock isn't available.
  bool? locked;
  var lockToggles = 0;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(_w, _h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const Expanded(child: SizedBox()),
          StatefulBuilder(
            builder: (context, setState) => SoftKeyboard(
              sender: sender,
              onHide: () => hidden = true,
              onPhoneKeyboard: () => phone = true,
              mouseLocked: locked,
              onToggleMouseLock: () => setState(() {
                lockToggles++;
                locked = !locked!;
              }),
            ),
          ),
        ]),
      ),
    ));
  }
}

/// Centre of the key starting at [units] (in key units) on letter row [row]
/// (1 = number row ... 5 = space row), [width] units wide.
Offset _key(int row, double units, {double width = 1}) => Offset(
    (units + width / 2) * _unit,
    _h - _kbH + _barH + (row - 0.5) * _rowH);

Offset _top(int index) => Offset((index + 0.5) * _w / 8, _h - _kbH + _barH / 2);

Offset _bottom(int index) => Offset((index + 0.5) * _w / 7, _h - _barH / 2);

const _qwerty = 'qwertyuiop';
Offset _letter(String c) {
  var i = _qwerty.indexOf(c);
  if (i >= 0) return _key(2, i.toDouble());
  i = 'asdfghjkl'.indexOf(c);
  if (i >= 0) return _key(3, 0.5 + i);
  i = 'zxcvbnm'.indexOf(c);
  return _key(4, 1.5 + i);
}

final _shift = _key(4, 0, width: 1.5);
final _backspace = _key(4, 8.5, width: 1.5);
final _symbols = _key(5, 0, width: 1.5);
final _ctrl = _bottom(0);
final _left = _bottom(3);

Future<void> _tap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump();
}

void main() {
  testWidgets('character goes down on touch and up on lift', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final g = await tester.startGesture(_letter('a'));
    await tester.pump(const Duration(milliseconds: 500));
    // Held, not repeated or released: games see the key as held.
    expect(h.events, ['+4']);
    await g.up();
    expect(h.events, ['+4', '-4']);
  });

  testWidgets('two letters held together (W+A) stay down together',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final w = await tester.startGesture(_letter('w'), pointer: 1);
    final a = await tester.startGesture(_letter('a'), pointer: 2);
    await tester.pump();
    expect(h.events, ['+1a', '+4']);
    await w.up();
    await a.up();
    expect(h.events, ['+1a', '+4', '-1a', '-4']);
  });

  testWidgets('shift once wraps the next letter only', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _shift);
    expect(h.events, isEmpty);
    await _tap(tester, _letter('a'));
    await _tap(tester, _letter('b'));
    expect(h.events, ['+e1', '+4', '-4', '-e1', '+5', '-5']);
  });

  testWidgets('double-tap shift locks caps; digits stay unshifted',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _shift);
    await _tap(tester, _shift);
    await _tap(tester, _letter('a'));
    await _tap(tester, _key(1, 0)); // '1'
    expect(h.events, ['+e1', '+4', '-4', '-e1', '+1e', '-1e', '+e1']);
    await _tap(tester, _shift);
    expect(h.events.last, '-e1');
  });

  testWidgets('symbol needing Shift holds Shift while held', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _symbols);
    // Symbols page: 4 rows share the 5-row height; '!' is 6.5 units in.
    final g = await tester.startGesture(
        Offset(7 * _unit, _h - _kbH + _barH + 2.5 * _rowH * 5 / 4));
    await tester.pump();
    expect(h.events, ['+e1', '+1e']);
    await g.up();
    expect(h.events, ['+e1', '+1e', '-1e', '-e1']);
  });

  testWidgets('ctrl once applies to the next key only', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _ctrl);
    expect(h.events, isEmpty);
    await _tap(tester, _letter('c'));
    await _tap(tester, _letter('c'));
    expect(h.events, ['+e0', '+6', '-6', '-e0', '+6', '-6']);
  });

  testWidgets('held ctrl is a chord and does not latch', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final ctrl = await tester.startGesture(_ctrl, pointer: 1);
    await tester.pump();
    // A bare Ctrl press sends nothing until another key joins it.
    expect(h.events, isEmpty);
    final c = await tester.startGesture(_letter('c'), pointer: 2);
    await c.up();
    await ctrl.up();
    await tester.pump();
    await _tap(tester, _letter('c'));
    expect(h.events, ['+e0', '+6', '-6', '-e0', '+6', '-6']);
  });

  testWidgets('backspace repeats while held', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final g = await tester.startGesture(_backspace);
    await tester.pump(const Duration(milliseconds: 399));
    expect(h.events, ['+2a']);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 150));
    await g.up();
    expect(h.events, ['+2a', '+2a', '+2a', '+2a', '-2a']);
  });

  testWidgets('shift once + digit sends no bare Shift taps', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _shift);
    await _tap(tester, _key(1, 0)); // '1'
    expect(h.events, ['+1e', '-1e']);
  });

  testWidgets('two fingers on one key press it once', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final a = await tester.startGesture(_left, pointer: 1);
    final b = await tester.startGesture(_left, pointer: 2);
    await a.up();
    expect(h.events, ['+50']);
    await b.up();
    expect(h.events, ['+50', '-50']);
  });

  testWidgets('keys held when the app goes to background are released',
      (tester) async {
    final h = _Harness();
    await h.pump(tester);
    final ctrl = await tester.startGesture(_ctrl, pointer: 1);
    await tester.startGesture(_left, pointer: 2);
    await tester.pump();
    expect(h.events, ['+e0', '+50']);
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(h.events.skip(2).toSet(), {'-50', '-e0'});
    await ctrl.up();
    expect(h.events.length, 4);
  });

  testWidgets('character with no US key is sent as text', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _symbols);
    await _tap(tester, _key(3, 0, width: 1.5)); // =\<
    await _tap(tester, _key(2, 2)); // €
    expect(h.events, ['text:€']);
  });

  testWidgets('hide and phone keyboard buttons', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await _tap(tester, _top(6));
    expect(h.phone, isTrue);
    await _tap(tester, _top(7));
    expect(h.hidden, isTrue);
    expect(h.events, isEmpty);
  });

  testWidgets('lock key in the top bar toggles the mouse lock', (tester) async {
    final h = _Harness()..locked = false;
    await h.pump(tester);
    // Top bar with the lock key: Esc Tab Home End Del Fn 🔒 ⌨ ▾ (9 keys).
    Offset top9(int i) =>
        Offset((i + 0.5) * _w / 9, _h - _kbH + _barH / 2);
    // Held W stays down across the lock toggle (lock while walking).
    final w = await tester.startGesture(_letter('w'), pointer: 1);
    await tester.pump();
    await _tap(tester, top9(6));
    expect(h.lockToggles, 1);
    expect(h.locked, isTrue);
    expect(h.events, ['+1a']);
    await w.up();
    await _tap(tester, top9(6));
    expect(h.locked, isFalse);
    // Phone-keyboard key moved one place right and still works.
    await _tap(tester, top9(7));
    expect(h.phone, isTrue);
  });
}
