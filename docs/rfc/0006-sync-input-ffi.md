# RFC 0006: Synchronous FFI for key and mouse events

Status: Implemented · Platform: all Flutter clients (Android is the target)

## Problem

Key and mouse events went from Dart to Rust through async flutter_rust_bridge calls, which run on the bridge's thread pool:
- every event pays a thread hop;
- two calls made in the same frame can reach the session in either order (Shift up before the key it modifies), so the soft keyboard had to chain its events on a future;
- measured on the phone: a key's up arrived about 100 ms after its down when the pool was busy.

## Change

`src/flutter_ffi.rs` adds `session_send_mouse_sync`, `session_handle_flutter_key_event_sync`, `session_input_key_sync` and `session_input_string_sync`. They call the existing functions and return `SyncReturn<()>`, so they run on the calling Dart thread. The work is small: build the message and hand it to the session's sender; no network I/O on the caller.

Dart callers that fire and forget use the sync calls: `InputModel` (mouse, wheel, key events, chords), `RelativeMouseModel`, the soft keyboard (no queue any more). Calls whose `Future` is awaited for a result keep the async versions. `flutter/lib/web/bridge.dart` has matching stubs.

Risk: the sync calls take the session's config read lock (`lc.read()`) on the Dart UI thread. Threads that write that config (peer info, saving options) hold the write lock across a small TOML file write, so an input event arriving at that moment waits for it (milliseconds, rare). If it ever shows up as a hitch, cache the input flags the hot path reads.

## Building

The Android library (`liblibrustdesk.so`) is built in the fork's CI, `.github/workflows/fork-android-lib.yml` (bridge generation + arm64 library; runs on pushes to `fork/android-client` that touch Rust). The APK is built locally against its artifacts: `librustdesk.so.aarch64-linux-android` → `flutter/android/app/src/main/jniLibs/arm64-v8a/librustdesk.so`, `bridge-artifact` → generated bridge files.

## Not changed

Protocol, host.
