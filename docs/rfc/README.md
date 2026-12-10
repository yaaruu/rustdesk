# Fork RFCs: Android client

Changes this fork makes to the RustDesk Android client. Goal: typing and mouse control on a phone that beat Chrome Remote Desktop, without locking the remote PC.

Based on upstream `51f94394` (2026-11-23).

| RFC | Title | Touches | Host change |
|---|---|---|---|
| [0001](0001-compose-bar.md) | Compose bar: type with the phone keyboard, send when ready | Dart | No |
| [0002](0002-key-bar.md) | Key bar with sticky modifiers | Dart | No |
| [0003](0003-full-keyboard.md) | App-drawn AOSP-style keyboard that sends real key presses (its tool row covers most of 0002) | Dart | No |
| [0004](0004-mouse-lock-trackpad.md) | Physical mouse lock and trackpad gestures | Dart + Kotlin | No |
| [0005](0005-video-latency.md) | Video latency and frame rate | Rust | Yes |
| [0006](0006-sync-input-ffi.md) | Synchronous FFI for key and mouse events; Android library built in fork CI | Rust + Dart | No |

Order: 0001 → 0002 → 0003 → 0004 → 0005. 0001–0003 work against the official RustDesk host, so they can ship before any host is rebuilt.

Rules for all RFCs:
- Keep changes in new files where possible; edit upstream files only at their hook points, to keep upstream merges small.
- No protocol changes unless an RFC says so.
- Every setting is stored per peer through the existing peer options (`bind.sessionGetOption`/`sessionPeerOption`).
