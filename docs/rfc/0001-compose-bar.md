# RFC 0001: Compose bar

Status: Draft · Platform: Android (iOS works with the same code, not a target)

## Problem

Typing on the remote PC from the phone is the worst part of the mobile client.

`flutter/lib/mobile/pages/remote_page.dart` opens a hidden, zero-height `TextFormField` (around lines 728–757, `autocorrect: false`). On every change, `_handleNonIOSSoftKeyboardInput` (373–416) compares the new text with the old **by length only** and sends what's new straight away:

- one new char → `inputModel.inputKey`
- several new chars → `bind.sessionInputString`
- text got shorter → one `VK_BACK`

Results:
- You can't see what you type.
- Autocorrect, suggestions and swipe typing are off, or break things when they replace a word.
- Editing in the middle of the text sends the wrong characters (the code comment at 383–386 admits it).
- Every keystroke goes to the PC at once, so typos land on the PC.

## Proposal

A visible text box above the phone's keyboard. You type with your normal keyboard and its full features; nothing goes to the PC until you send.

### UI (`flutter/lib/mobile/widgets/compose_bar.dart`, new)

```
┌──────────────────────────────────────────────┐
│ [⌨ Direct] [↺]  text you are typing…   [Send]│
└──────────────────────────────────────────────┘
           (phone keyboard below)
```

- Multi-line text field, up to 4 visible lines, then it scrolls.
- `autocorrect: true`, `enableSuggestions: true`, normal `TextInputType.multiline`. Check the Flutter issue noted at line 737 (`enableSuggestions` showing a secure keyboard) on the pinned Flutter version first; if it still happens, leave `enableSuggestions` at its default.
- **Send** button: sends the text, clears the field, keeps the keyboard open.
- **Enter key** on the phone keyboard: setting `compose_enter` per peer:
  - `newline` (default): inserts a line break in the box.
  - `send`: sends the text.
  - `send_enter`: sends the text, then presses Enter on the PC (chat apps, terminals).
- **↺ History**: the last 20 sent texts, newest first. Tap one to put it back in the box. Stored locally per peer, never synced.
- **⌨ Direct**: switches to the old behaviour (RFC 0002's key bar plus the hidden field) for shortcuts, games and terminals that need keys as you press them. The choice is remembered per peer.

### Sending

`sendComposed(String text)`:

1. If `!inputModel.keyboardInputAllowed`, do nothing. This is the same guard as today, and keeps the Wayland prompt in `openKeyboard()` working.
2. Normalize line breaks to `\n`.
3. If `text.length <= kComposeTypeLimit` (200): `bind.sessionInputString(sessionId, value: text)`. The host types it as Unicode (`KeyEvent.seq` → enigo; `KEYEVENTF_UNICODE` on Windows), so it works with any keyboard layout and with emoji.
4. Otherwise, **paste**: put the text on the remote clipboard through the existing clipboard sync, then send Ctrl+V (Cmd+V for a macOS peer) using the same helper as the key bar's Ctrl+V (around line 1573). Typing thousands of characters one by one is slow and some apps drop characters.
5. If paste is not possible (clipboard sync turned off for this session), fall back to typing in chunks of 200 characters and show a short notice: "Long text is typed slowly because clipboard sharing is off."

### Live mode

A toggle on the bar for chats and terminals where you want text to appear as you type:

- Send only **committed** text: text before `TextEditingValue.composing.start`, or everything when `composing` is empty. Text still being composed (an autocorrect candidate, a swipe word, Indonesian/Chinese/Japanese IME input) is never sent.
- When a word is committed (space, punctuation or the composing range closes), send the new committed text and remove it from the box.
- Backspace in an empty box sends `VK_BACK` to the PC (catch it with `onKeyEvent` on the field's `Focus`, since some keyboards send no text change when the box is empty, as the comment at 747–754 explains).

Live mode is still better than today's mode: you see the word before it's sent, and autocorrect works.

### Integration in `remote_page.dart`

- `openKeyboard()` / `_openKeyboardUnlocked()`: when compose mode is on, show and focus the compose bar instead of the hidden field. Keep the Wayland check as it is.
- `_bottomWidget()`: show the compose bar above the key bar when the keyboard is visible.
- `onSoftKeyboardChanged(false)`: hide the bar, keep the unsent text in the box (don't lose a draft when the keyboard closes).
- The hidden field and `_handleNonIOSSoftKeyboardInput` stay, for Direct mode only.

## Not changed

- Protocol, host, clipboard sync code.
- Desktop and web clients.

## Edge cases

| Case | Behaviour |
|---|---|
| Empty or whitespace-only text, Send pressed | Nothing sent |
| Send while disconnected or reconnecting | Text stays in the box, Send is disabled |
| Host is in "view only" or keyboard permission is off | Bar shows "Typing is turned off on the remote device", Send disabled |
| Emoji / non-Latin text | Sent as Unicode; fine on Windows/macOS. On Linux X11 it depends on enigo's Unicode support; test it |
| Paste path: user's PC clipboard had something | It is overwritten. Accepted for now; restoring the old clipboard is a possible later improvement |
| Rotation / split screen | Draft kept (controller lives in page state) |

## Tests

- Unit (Dart): committed vs composing split for live mode; chunking; the choice between typing and pasting at the 200-char limit.
- Manual on a phone, against a Windows host with Notepad open:
  1. Swipe-type a sentence with autocorrect, fix a word in the middle, Send → Notepad shows exactly the box's text.
  2. Indonesian text with Gboard suggestions → correct.
  3. Emoji → correct.
  4. 2,000-character text → arrives through paste, under 1 s.
  5. Live mode in a chat app: words appear as committed; a corrected word is sent in its corrected form only.
  6. Direct mode still behaves exactly like upstream.

## Done when

All manual checks pass on one Android phone with Gboard and one with SwiftKey (or the Samsung keyboard).
