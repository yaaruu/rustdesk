/// USB HID keyboard usage IDs (page 0x07, low 16 bits) as used by RustDesk map mode.
abstract final class Hid {
  static const a = 0x04;
  static const b = 0x05;
  static const c = 0x06;
  static const d = 0x07;
  static const e = 0x08;
  static const f = 0x09;
  static const g = 0x0a;
  static const h = 0x0b;
  static const i = 0x0c;
  static const j = 0x0d;
  static const k = 0x0e;
  static const l = 0x0f;
  static const m = 0x10;
  static const n = 0x11;
  static const o = 0x12;
  static const p = 0x13;
  static const q = 0x14;
  static const r = 0x15;
  static const s = 0x16;
  static const t = 0x17;
  static const u = 0x18;
  static const v = 0x19;
  static const w = 0x1a;
  static const x = 0x1b;
  static const y = 0x1c;
  static const z = 0x1d;

  static const digit1 = 0x1e;
  static const digit2 = 0x1f;
  static const digit3 = 0x20;
  static const digit4 = 0x21;
  static const digit5 = 0x22;
  static const digit6 = 0x23;
  static const digit7 = 0x24;
  static const digit8 = 0x25;
  static const digit9 = 0x26;
  static const digit0 = 0x27;

  static const enter = 0x28;
  static const escape = 0x29;
  static const backspace = 0x2a;
  static const tab = 0x2b;
  static const space = 0x2c;
  static const minus = 0x2d;
  static const equal = 0x2e;
  static const bracketLeft = 0x2f;
  static const bracketRight = 0x30;
  static const backslash = 0x31;
  static const semicolon = 0x33;
  static const quote = 0x34;
  static const backquote = 0x35;
  static const comma = 0x36;
  static const period = 0x37;
  static const slash = 0x38;
  static const capsLock = 0x39;

  static const f1 = 0x3a;
  static const f2 = 0x3b;
  static const f3 = 0x3c;
  static const f4 = 0x3d;
  static const f5 = 0x3e;
  static const f6 = 0x3f;
  static const f7 = 0x40;
  static const f8 = 0x41;
  static const f9 = 0x42;
  static const f10 = 0x43;
  static const f11 = 0x44;
  static const f12 = 0x45;

  static const printScreen = 0x46;
  static const insert = 0x49;
  static const home = 0x4a;
  static const pageUp = 0x4b;
  static const delete = 0x4c;
  static const end = 0x4d;
  static const pageDown = 0x4e;
  static const arrowRight = 0x4f;
  static const arrowLeft = 0x50;
  static const arrowDown = 0x51;
  static const arrowUp = 0x52;

  static const controlLeft = 0xe0;
  static const shiftLeft = 0xe1;
  static const altLeft = 0xe2;
  static const metaLeft = 0xe3;

  /// Returns the HID usage ID for an ASCII letter (`a`–`z` or `A`–`Z`), or `0` otherwise.
  static int letter(String c) {
    if (c.length != 1) {
      return 0;
    }
    final code = c.codeUnitAt(0);
    if (code >= 0x61 && code <= 0x7a) {
      return a + (code - 0x61);
    }
    if (code >= 0x41 && code <= 0x5a) {
      return a + (code - 0x41);
    }
    return 0;
  }
}

enum KeyKind {
  /// Types a character. Has [KeySpec.text]. Sent on finger-up as one press.
  char,

  /// Ctrl / Alt / Win: held while the finger is down; tap = applies to next key (widget handles).
  modifier,

  /// The on-screen Shift key (letters page only).
  shift,

  /// Non-character key held live (Esc, Tab, arrows, Home, End, Del, PgUp, PgDn, F-keys, Enter, Backspace, Space).
  action,

  /// Switches page: [KeySpec.page] is the target.
  page,
}

enum KeyPage { letters, symbols, symbols2, fn }

/// What to send for a character on a US-layout host.
class KeyStroke {
  final int hid;
  final bool shift;

  const KeyStroke(this.hid, {this.shift = false});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyStroke && hid == other.hid && shift == other.shift;

  @override
  int get hashCode => Object.hash(hid, shift);

  @override
  String toString() => 'KeyStroke(0x${hid.toRadixString(16)}, shift: $shift)';
}

class KeySpec {
  final KeyKind kind;
  final String label;
  final String? text;
  final int hid;
  final bool shift;
  final double flex;
  final bool repeat;
  final String? hint;
  final KeyPage? page;

  const KeySpec({
    required this.kind,
    required this.label,
    this.text,
    this.hid = 0,
    this.shift = false,
    this.flex = 1.0,
    this.repeat = false,
    this.hint,
    this.page,
  });

  factory KeySpec.char(
    String ch, {
    String? label,
    double flex = 1.0,
    String? hint,
  }) {
    final stroke = strokeFor(ch);
    return KeySpec(
      kind: KeyKind.char,
      label: label ?? ch,
      text: ch,
      hid: stroke.hid,
      shift: stroke.shift,
      flex: flex,
      hint: hint,
    );
  }

  const KeySpec.action(
    this.label,
    this.hid, {
    this.flex = 1.0,
    this.repeat = false,
  })  : kind = KeyKind.action,
        text = null,
        shift = false,
        hint = null,
        page = null;

  const KeySpec.modifier(
    this.label,
    this.hid, {
    this.flex = 1.0,
  })  : kind = KeyKind.modifier,
        text = null,
        shift = false,
        repeat = false,
        hint = null,
        page = null;

  const KeySpec.shiftKey({
    this.label = '⇧',
    this.flex = 1.5,
  })  : kind = KeyKind.shift,
        text = null,
        hid = Hid.shiftLeft,
        shift = false,
        repeat = false,
        hint = null,
        page = null;

  const KeySpec.page(
    this.label,
    KeyPage target, {
    this.flex = 1.0,
  })  : kind = KeyKind.page,
        text = null,
        hid = 0,
        shift = false,
        repeat = false,
        hint = null,
        page = target;
}

class KeyRow {
  final List<KeySpec> keys;
  final double padLeft, padRight;

  const KeyRow(this.keys, {this.padLeft = 0, this.padRight = 0});
}

const Map<String, KeyStroke> _symbolStrokes = {
  ' ': KeyStroke(Hid.space),
  '`': KeyStroke(Hid.backquote),
  '~': KeyStroke(Hid.backquote, shift: true),
  '!': KeyStroke(Hid.digit1, shift: true),
  '@': KeyStroke(Hid.digit2, shift: true),
  '#': KeyStroke(Hid.digit3, shift: true),
  r'$': KeyStroke(Hid.digit4, shift: true),
  '%': KeyStroke(Hid.digit5, shift: true),
  '^': KeyStroke(Hid.digit6, shift: true),
  '&': KeyStroke(Hid.digit7, shift: true),
  '*': KeyStroke(Hid.digit8, shift: true),
  '(': KeyStroke(Hid.digit9, shift: true),
  ')': KeyStroke(Hid.digit0, shift: true),
  '-': KeyStroke(Hid.minus),
  '_': KeyStroke(Hid.minus, shift: true),
  '=': KeyStroke(Hid.equal),
  '+': KeyStroke(Hid.equal, shift: true),
  '[': KeyStroke(Hid.bracketLeft),
  '{': KeyStroke(Hid.bracketLeft, shift: true),
  ']': KeyStroke(Hid.bracketRight),
  '}': KeyStroke(Hid.bracketRight, shift: true),
  r'\': KeyStroke(Hid.backslash),
  '|': KeyStroke(Hid.backslash, shift: true),
  ';': KeyStroke(Hid.semicolon),
  ':': KeyStroke(Hid.semicolon, shift: true),
  "'": KeyStroke(Hid.quote),
  '"': KeyStroke(Hid.quote, shift: true),
  ',': KeyStroke(Hid.comma),
  '<': KeyStroke(Hid.comma, shift: true),
  '.': KeyStroke(Hid.period),
  '>': KeyStroke(Hid.period, shift: true),
  '/': KeyStroke(Hid.slash),
  '?': KeyStroke(Hid.slash, shift: true),
};

/// US-layout key for a single character, or `KeyStroke(0)` if it has no key on a US keyboard.
/// Covers `a`–`z`, `A`–`Z` (shift), `0`–`9`, space, and every printable ASCII symbol.
KeyStroke strokeFor(String ch) {
  if (ch.length != 1) {
    return const KeyStroke(0);
  }
  final code = ch.codeUnitAt(0);
  if (code >= 0x61 && code <= 0x7a) {
    return KeyStroke(Hid.a + (code - 0x61));
  }
  if (code >= 0x41 && code <= 0x5a) {
    return KeyStroke(Hid.a + (code - 0x41), shift: true);
  }
  if (code >= 0x31 && code <= 0x39) {
    return KeyStroke(Hid.digit1 + (code - 0x31));
  }
  if (code == 0x30) {
    return const KeyStroke(Hid.digit0);
  }
  return _symbolStrokes[ch] ?? const KeyStroke(0);
}

/// Long-press characters of the owner's LineageOS AOSP keyboard.
const Map<String, String> _longPress = {
  'q': '1',
  'w': '2',
  'e': '3',
  'r': '4',
  't': '5',
  'y': '6',
  'u': '7',
  'i': '8',
  'o': '9',
  'p': '0',
  'a': '@',
  's': '#',
  'd': r'$',
  'f': '%',
  'g': '&',
  'h': '-',
  'j': '+',
  'k': '(',
  'l': ')',
  'z': '*',
  'x': '"',
  'c': "'",
  'v': ':',
  'b': ';',
  'n': '!',
  'm': '?',
};

/// Long-press alternate for a letter key (Gboard-style), null if none.
String? longPressFor(String letter) => _longPress[letter.toLowerCase()];

KeySpec _letter(String ch) => KeySpec.char(ch, hint: longPressFor(ch));

List<KeySpec> _chars(List<String> chars) =>
    List<KeySpec>.unmodifiable(chars.map(KeySpec.char));

List<KeySpec> _letters(List<String> letters) =>
    List<KeySpec>.unmodifiable(letters.map(_letter));

const KeySpec _backspaceKey =
    KeySpec.action('⌫', Hid.backspace, flex: 1.5, repeat: true);
const KeySpec _enterKey = KeySpec.action('⏎', Hid.enter, flex: 1.5);

final List<KeySpec> _numberRowKeys =
    _chars(const ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0']);

final List<KeyRow> _lettersRows = List<KeyRow>.unmodifiable([
  KeyRow(_numberRowKeys),
  KeyRow(_letters(const ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'])),
  KeyRow(
    _letters(const ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l']),
    padLeft: 0.5,
    padRight: 0.5,
  ),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.shiftKey(flex: 1.5),
      ..._letters(const ['z', 'x', 'c', 'v', 'b', 'n', 'm']),
      _backspaceKey,
    ]),
  ),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.page('?123', KeyPage.symbols, flex: 1.5),
      KeySpec.char(','),
      const KeySpec.action(' ', Hid.space, flex: 5.0),
      KeySpec.char('.'),
      _enterKey,
    ]),
  ),
]);

final List<KeyRow> _symbolsRows = List<KeyRow>.unmodifiable([
  KeyRow(_numberRowKeys),
  KeyRow(_chars(const ['@', '#', r'$', '%', '&', '-', '+', '(', ')'])),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.page(r'=\<', KeyPage.symbols2, flex: 1.5),
      ..._chars(const ['*', '"', "'", ':', ';', '!', '?']),
      _backspaceKey,
    ]),
  ),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.page('ABC', KeyPage.letters, flex: 1.5),
      KeySpec.char(','),
      KeySpec.char('_'),
      const KeySpec.action(' ', Hid.space, flex: 4.0),
      KeySpec.char('/'),
      KeySpec.char('.'),
      _enterKey,
    ]),
  ),
]);

final List<KeyRow> _symbols2Rows = List<KeyRow>.unmodifiable([
  KeyRow(_chars(const ['~', '`', '|', '•', '√', 'π', '÷', '×', '¶', '∆'])),
  KeyRow(_chars(const ['£', '¢', '€', '¥', '^', '°', '=', '{', '}'])),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.page('?123', KeyPage.symbols, flex: 1.5),
      ..._chars(const [r'\', '©', '®', '™', '℅', '[', ']']),
      _backspaceKey,
    ]),
  ),
  KeyRow(
    List<KeySpec>.unmodifiable([
      const KeySpec.page('ABC', KeyPage.letters, flex: 1.5),
      KeySpec.char('<'),
      const KeySpec.action(' ', Hid.space, flex: 5.0),
      KeySpec.char('>'),
      _enterKey,
    ]),
  ),
]);

const List<KeyRow> _fnRows = [
  KeyRow([
    KeySpec.action('F1', Hid.f1),
    KeySpec.action('F2', Hid.f2),
    KeySpec.action('F3', Hid.f3),
    KeySpec.action('F4', Hid.f4),
    KeySpec.action('F5', Hid.f5),
    KeySpec.action('F6', Hid.f6),
  ]),
  KeyRow([
    KeySpec.action('F7', Hid.f7),
    KeySpec.action('F8', Hid.f8),
    KeySpec.action('F9', Hid.f9),
    KeySpec.action('F10', Hid.f10),
    KeySpec.action('F11', Hid.f11),
    KeySpec.action('F12', Hid.f12),
  ]),
  KeyRow([
    KeySpec.action('Insert', Hid.insert),
    KeySpec.action('PrtSc', Hid.printScreen),
    KeySpec.action('PgUp', Hid.pageUp),
    KeySpec.action('PgDn', Hid.pageDown),
    KeySpec.action('CapsLock', Hid.capsLock),
  ]),
  KeyRow([
    KeySpec.page('ABC', KeyPage.letters, flex: 1.5),
    KeySpec.action(' ', Hid.space, flex: 5.0),
    _backspaceKey,
    _enterKey,
  ]),
];

/// Rows for a page. Top of keyboard first.
List<KeyRow> rowsFor(KeyPage page) {
  switch (page) {
    case KeyPage.letters:
      return _lettersRows;
    case KeyPage.symbols:
      return _symbolsRows;
    case KeyPage.symbols2:
      return _symbols2Rows;
    case KeyPage.fn:
      return _fnRows;
  }
}

const List<KeySpec> _topBar = [
  KeySpec.action('Esc', Hid.escape),
  KeySpec.action('Tab', Hid.tab),
  KeySpec.action('Home', Hid.home),
  KeySpec.action('End', Hid.end),
  KeySpec.action('Del', Hid.delete, repeat: true),
  KeySpec.page('Fn', KeyPage.fn),
];

const List<KeySpec> _bottomBar = [
  KeySpec.modifier('Ctrl', Hid.controlLeft),
  KeySpec.modifier('Alt', Hid.altLeft),
  KeySpec.modifier('Win', Hid.metaLeft),
  KeySpec.action('←', Hid.arrowLeft, repeat: true),
  KeySpec.action('↑', Hid.arrowUp, repeat: true),
  KeySpec.action('↓', Hid.arrowDown, repeat: true),
  KeySpec.action('→', Hid.arrowRight, repeat: true),
];

/// Bar above every page: Esc, Tab, Home, End, Del and 'Fn' (to KeyPage.fn).
List<KeySpec> get topBar => _topBar;

/// Bar below every page, under the thumbs: Ctrl, Alt, Win and the arrows.
List<KeySpec> get bottomBar => _bottomBar;
