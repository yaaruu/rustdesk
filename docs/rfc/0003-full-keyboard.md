# RFC 0003: App-drawn keyboard that sends real key presses

Status: Implemented (Dart only) · Platform: Android (iOS works with the same code, not a target)

## Problem

The phone's input method can only send **text**: RustDesk's hidden text field diffs it by length, and the compose bar (RFC 0001) sends it when ready. Neither can hold a key, chord Ctrl/Alt/Win with the next key, or repeat Backspace and arrows. The old Ctrl/Alt/arrow strip (`KeyHelpTools`) is too small to use.

The legacy key call (`inputModel.inputKey` → `sessionInputKey`) can't fix this: on a Windows host a character in legacy mode is typed as one Unicode press on key-down and the key-up is dropped (`src/server/input_service.rs`, `legacy_keyboard_mode`), so letters can't be held and Shift doesn't apply.

## Design

A keyboard drawn by the app, laid out like the LineageOS AOSP keyboard, opened from the keyboard button. The phone's input method never opens while it is shown. The remote screen is fitted above it and pinned to the top, like a laptop display.

```
Esc Tab Home End Del Fn ⌨ ▾
1 2 3 4 5 6 7 8 9 0
q w e r t y u i o p
 a s d f g h j k l
⇧ z x c v b n m ⌫
?123 ,     space     . ⏎
Ctrl Alt Win ← ↑ ↓ →
```

Pages: letters, `?123` and `=\<` (AOSP symbol pages), `Fn` (F1–F12, Insert, PrtSc, PgUp, PgDn, Caps Lock). `⌨` switches to the phone keyboard with the compose bar; the compose bar's keyboard button switches back. The choice is stored per peer (`phone-keyboard`). `▾` hides the keyboard.

### Sending

Every key is a USB HID usage sent with `bind.sessionHandleFlutterKeyEvent(usbHid, downOrUp)`, the call a physical keyboard uses. With a Windows host ≥ 1.2 the session is in map mode, so the host presses the matching scancode down and up. No Rust or host change.

| Key | When | Notes |
|---|---|---|
| Characters | Down on touch, up on lift | Like a physical key: holding W walks in a game (games poll key state each frame and miss a press and release sent together). No long-press symbols or sliding; symbols are on the `?123` pages |
| Esc, Tab, arrows, Home/End, Del, Space, Enter, Backspace, F-keys | Down on touch, up on release | Backspace, Del and arrows repeat from the phone (400 ms, then every 50 ms): Windows doesn't auto-repeat keys sent this way |
| Ctrl, Alt, Win, Shift | Hold = chord with the keys pressed meanwhile; tap = next key only; double tap = locked until tapped again | A bare tap sends nothing, so a lone Alt or Win never opens a menu on the PC. A locked modifier stays down on the PC, so Ctrl+click works |
| Symbols with a US key (`! @ ? _ …`) | Shift + key | Sent per character; Shift is added or removed around it as needed |
| Characters with no US key (`€ £ é π …`) | `sessionInputString` | Typed as Unicode by the host, any layout |

- Lock bits are always 0: the host keeps Caps Lock off and the on-screen Shift decides case.
- Events are chained on one future: the FFI calls run on a Rust thread pool and could otherwise arrive out of order (Shift up before the key).
- Every key still down is released when the app leaves the foreground, the keyboard closes, or the page is left.
- Android peers can't simulate scancodes: they get characters as text and named keys (`VK_*`) for the special keys.

### Code

- `flutter/lib/mobile/widgets/soft_keyboard/layout.dart`: pages, rows, HID codes, US key for each character. Pure data.
- `flutter/lib/mobile/widgets/soft_keyboard/key_sender.dart`: `SoftKeySender`, keys down/up, Shift handling, release-all, session transport.
- `flutter/lib/mobile/widgets/soft_keyboard/soft_keyboard.dart`: the widget. One `Listener` for the whole keyboard (no gesture arena delay, several fingers at once), drawn by one `CustomPainter` in a `RepaintBoundary` so key presses never repaint the remote screen.
- `remote_page.dart`: the keyboard sits below the remote view, outside its gesture region, and replaces the hidden text field (removed).

Size: row height is 9.5% of the screen height in landscape and 5.8% in portrait (36–58 dp), so the keyboard height never changes between pages.

## Not changed

Protocol, host, Rust.

## Tests

- `flutter/test/soft_keyboard_layout_test.dart`: every character key's HID and Shift match the US layout, page targets exist, bars.
- `flutter/test/soft_keyboard_test.dart`: exact event sequences for held letters, two letters held together, Shift once, caps lock, Shift held under a symbol, Ctrl once and held, repeat, two fingers on one key, release on background, Unicode fallback.
- Manual against a Windows host:
  1. Notepad: a sentence with capitals, digits and `@#?` comes out exactly.
  2. Shift held + arrows select text; Ctrl once + `c` copies.
  3. Hold Backspace: deletes repeatedly; lift: stops.
  4. Send the app to the background while holding a key: the key is released on the PC.

## Later

- A synchronous FFI entry for keys (removes the async hop per event; needs a Rust build).
- Adjustable height.
