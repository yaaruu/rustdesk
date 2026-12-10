import 'package:flutter_hbb/mobile/widgets/soft_keyboard/layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Hid.letter', () {
    test('maps ASCII letters to USB HID usage IDs', () {
      expect(Hid.letter('a'), 0x04);
      expect(Hid.letter('z'), 0x1d);
      expect(Hid.letter('A'), 0x04);
      expect(Hid.letter('Z'), 0x1d);
      expect(Hid.letter('1'), 0);
      expect(Hid.letter(''), 0);
      expect(Hid.letter('ab'), 0);
    });
  });

  group('strokeFor', () {
    test('maps representative characters on US layout', () {
      void expectStroke(String ch, int hid, bool shift) {
        final stroke = strokeFor(ch);
        expect(stroke.hid, hid, reason: 'hid for "$ch"');
        expect(stroke.shift, shift, reason: 'shift for "$ch"');
      }

      expectStroke('a', 0x04, false);
      expectStroke('A', 0x04, true);
      expectStroke('!', Hid.digit1, true);
      expectStroke('@', Hid.digit2, true);
      expectStroke('?', Hid.slash, true);
      expectStroke('_', Hid.minus, true);
      expectStroke('"', Hid.quote, true);
      expectStroke('~', Hid.backquote, true);
      expectStroke(' ', Hid.space, false);
      expectStroke('€', 0, false);
      expectStroke('£', 0, false);
      expectStroke('é', 0, false);
      expectStroke('•', 0, false);
      expectStroke('', 0, false);
    });

    test('gives every printable ASCII char 0x20..0x7e a non-zero hid', () {
      for (var code = 0x20; code <= 0x7e; code++) {
        final ch = String.fromCharCode(code);
        final stroke = strokeFor(ch);
        expect(
          stroke.hid,
          isNot(0),
          reason: 'ASCII 0x${code.toRadixString(16)} ($ch) must have non-zero hid',
        );
      }
    });
  });

  group('longPressFor', () {
    test('covers every letter a-z with unique symbols', () {
      final seen = <String>{};
      for (var code = 0x61; code <= 0x7a; code++) {
        final letter = String.fromCharCode(code);
        final alt = longPressFor(letter);
        expect(alt, isNotNull, reason: 'missing long-press for "$letter"');
        expect(
          seen.add(alt!),
          isTrue,
          reason: 'duplicate long-press "$alt" on "$letter"',
        );
      }
      expect(seen.length, 26);
      expect(longPressFor('1'), isNull);
    });

    test('matches hint on every letter key', () {
      final letterKeys = rowsFor(KeyPage.letters)
          .expand((row) => row.keys)
          .where((k) =>
              k.kind == KeyKind.char &&
              k.text != null &&
              k.text!.length == 1 &&
              k.text!.codeUnitAt(0) >= 0x61 &&
              k.text!.codeUnitAt(0) <= 0x7a);

      expect(letterKeys.length, 26);
      for (final key in letterKeys) {
        expect(key.hint, longPressFor(key.text!));
      }
    });
  });

  group('pages and keys', () {
    test('every char key on every page matches strokeFor(text)', () {
      for (final page in KeyPage.values) {
        for (final row in rowsFor(page)) {
          for (final key in row.keys) {
            if (key.kind != KeyKind.char) {
              continue;
            }
            expect(key.text, isNotNull, reason: 'char key on $page missing text');
            final expected = strokeFor(key.text!);
            expect(
              key.hid,
              expected.hid,
              reason: 'hid mismatch for "${key.text}" on $page',
            );
            expect(
              key.shift,
              expected.shift,
              reason: 'shift mismatch for "${key.text}" on $page',
            );
          }
        }
      }
    });

    test('every page except fn has exactly one Backspace and one Enter', () {
      for (final page in KeyPage.values) {
        if (page == KeyPage.fn) {
          continue;
        }
        final keys = rowsFor(page).expand((row) => row.keys).toList();
        final backspaces = keys.where(
          (k) => k.kind == KeyKind.action && k.hid == Hid.backspace,
        );
        final enters = keys.where(
          (k) => k.kind == KeyKind.action && k.hid == Hid.enter,
        );
        expect(backspaces.length, 1, reason: 'Backspace count on $page');
        expect(backspaces.single.repeat, isTrue, reason: 'Backspace repeat on $page');
        expect(enters.length, 1, reason: 'Enter count on $page');
        expect(enters.single.label, '⏎', reason: 'Enter label on $page');
      }
    });

    test('every page key target exists', () {
      final allKeys = <KeySpec>[
        ...topBar,
        ...bottomBar,
        for (final page in KeyPage.values)
          ...rowsFor(page).expand((row) => row.keys),
      ];
      for (final key in allKeys) {
        if (key.kind != KeyKind.page) {
          continue;
        }
        expect(key.page, isNotNull, reason: 'page key "${key.label}" missing target');
        expect(
          rowsFor(key.page!),
          isNotEmpty,
          reason: 'target ${key.page} for "${key.label}" has no rows',
        );
      }
    });

    test('letters home row has 0.5 padding on each side', () {
      final homeRow = rowsFor(KeyPage.letters)[2];
      expect(homeRow.padLeft, 0.5);
      expect(homeRow.padRight, 0.5);
      expect(homeRow.keys.map((k) => k.text).join(), 'asdfghjkl');
    });
  });

  group('bars', () {
    test('top bar: Esc, Tab, Home, End, Del, Fn', () {
      expect(topBar.map((k) => k.label).toList(),
          const ['Esc', 'Tab', 'Home', 'End', 'Del', 'Fn']);
      final del = topBar.singleWhere((k) => k.hid == Hid.delete);
      expect(del.kind, KeyKind.action);
      expect(del.repeat, isTrue);
      expect(topBar.last.kind, KeyKind.page);
      expect(topBar.last.page, KeyPage.fn);
    });

    test('bottom bar: modifiers then repeating arrows', () {
      expect(bottomBar.map((k) => k.label).toList(),
          const ['Ctrl', 'Alt', 'Win', '←', '↑', '↓', '→']);
      final modifiers = bottomBar.where((k) => k.kind == KeyKind.modifier);
      expect(modifiers.map((k) => k.hid).toList(),
          const [Hid.controlLeft, Hid.altLeft, Hid.metaLeft]);
      final arrows = bottomBar.where((k) => k.kind == KeyKind.action);
      expect(arrows.map((k) => k.hid).toSet(),
          {Hid.arrowLeft, Hid.arrowUp, Hid.arrowDown, Hid.arrowRight});
      expect(arrows.every((k) => k.repeat), isTrue);
    });
  });
}
