# RFC 0002: Key bar with sticky modifiers

Status: Draft · Platform: Android

## Problem

`KeyHelpTools` in `flutter/lib/mobile/pages/remote_page.dart` (around lines 983–1200) shows Ctrl/Alt/Shift toggles and a few shortcuts (Ctrl+C/V/S). It is cramped, the modifiers have only an on/off state, and the set of keys can't be changed.

## Proposal

A single horizontally scrolling row of keys, directly above the phone keyboard (and above the compose bar from RFC 0001 when it's shown).

### Default keys

`Esc` `Tab` `Ctrl` `Alt` `Shift` `Win/Cmd` `←` `↑` `↓` `→` `Home` `End` `PgUp` `PgDn` `Del` `F1`…`F12` `Ctrl+Alt+Del`

`Win/Cmd` shows the label that matches the peer's OS (`isMac`-style check against the peer's platform, like the existing Ctrl+C button does).

### Sticky modifiers

Each modifier (Ctrl, Alt, Shift, Win) has three states:

| Gesture | State | Effect |
|---|---|---|
| Tap | Once | Applies to the next key, then turns off |
| Double tap | Locked | Stays on until tapped again |
| Tap while on | Off | |

- "Once" and "Locked" look clearly different (filled vs filled + underline).
- Modifiers apply to keys from the key bar, the compose bar's Direct mode, RFC 0003's full keyboard and mouse clicks (Ctrl+click, Shift+click). They reuse `inputModel.ctrl/alt/shift/command`, which the input code already reads.
- In compose mode, Send ignores modifiers (it sends text, not keys), and the modifiers stay as they are.

### Customizing

Extend `flutter/lib/mobile/pages/mobile_keyboard_shortcuts_page.dart`:
- Show and hide each key, change order by dragging.
- Add custom combinations (e.g. `Ctrl+Shift+T`, `Alt+F4`) with a key picker.
- Stored as one local setting for all peers (key bar layout is a personal habit, not per PC).

### Code

- New `flutter/lib/mobile/widgets/key_bar.dart` with the bar and `StickyModifier` state.
- `KeyHelpTools` is replaced by `KeyBar` at its call site in `remote_page.dart`. Remove `KeyHelpTools` once `KeyBar` covers everything it did (including the touch-modifier logic around line 1045).
- Keys are sent with `inputModel.inputKey(name, down:, press:)` using existing `VK_*` names from `KEY_MAP`. `Ctrl+Alt+Del` uses the existing `bind.sessionCtrlAltDel`.

## Not changed

Protocol, host.

## Tests

- Unit: modifier state machine (tap, double tap, tap-off, auto-off after one key, auto-off doesn't affect a locked modifier).
- Manual against a Windows host:
  1. Ctrl once + `C` from the full keyboard → copy; Ctrl turns off.
  2. Shift locked + arrows → selects text; stays on.
  3. Ctrl once + mouse click in Explorer → multi-select.
  4. Ctrl+Alt+Del on the lock screen → the Windows secure screen appears.
  5. A custom `Alt+F4` key closes the focused window.

## Done when

Everything `KeyHelpTools` did is reachable from `KeyBar`, the manual checks pass, and `KeyHelpTools` is removed.
