# RFC 0004: Physical mouse lock and trackpad gestures

Status: Draft · Platform: Android (API 26+ for mouse lock)

## Problem

1. **No mouse lock on Android.** With a Bluetooth/USB mouse connected to the phone, the Android cursor stops at the screen edges and moves in absolute positions. Games and 3D apps on the PC need raw relative movement (mouse-look). The client already has a relative mouse mode, but `RelativeMouseModel.isSupported` is desktop-only (`flutter/lib/models/relative_mouse_model.dart`, around line 239: `if (!isDesktop || ...) return false`).
2. **Trackpad mode is basic.** `touchMode` + `flutter/lib/mobile/widgets/floating_mouse.dart` already move the cursor relatively, but movement has no acceleration curve and few gestures.

## Proposal

### Part A: mouse lock with Android pointer capture

Android lets an app take the mouse: `View.requestPointerCapture()`. While captured, the system cursor is hidden and the app receives raw relative movement in `View.onCapturedPointerEvent` (`MotionEvent.AXIS_RELATIVE_X/Y`), with no screen edges.

Kotlin (`flutter/android/app/src/main/kotlin/.../MainActivity.kt`, or a new `PointerCapture.kt` next to it):
- Method channel `pointer_capture` with `enable` / `disable`.
- `enable`: `flutterView.requestPointerCapture()`; set an `OnCapturedPointerListener` on the Flutter view.
- Captured events go to Dart through an event channel as batches: `{dx, dy, buttons, scroll}`. Sum movement per frame (16 ms) to avoid one message per mouse report at 1000 Hz.
- Report `onPointerCaptureChange(false)` to Dart (Android releases capture when the app loses focus).

Dart:
- `RelativeMouseModel.isSupported`: also true on Android API 26+ when a physical mouse is connected (check `InputDevice` sources through the same channel).
- On Android, relative mode uses the event channel's deltas and sends them through the same relative move message the desktop path sends. No protocol change.
- Buttons and wheel from captured events go through the existing mouse button/scroll calls.
- Toggle: a button in the session toolbar, and a key on the key bar. Exit with the same shortcut desktop uses (check `relative_mouse_model.dart` for the current combo), and also with the phone's Back button, which can't be captured.
- When capture is lost (app switch, notification shade), turn relative mode off and show "Mouse released".

### Part B: trackpad gestures and acceleration

In `floating_mouse.dart` / the touch-mode gesture handling:

| Gesture | Action |
|---|---|
| One finger move | Move cursor (relative) |
| Tap | Left click |
| Two-finger tap | Right click |
| Three-finger tap | Middle click |
| Tap then drag | Drag (left button held) |
| Two-finger move | Scroll; horizontal too |
| Three-finger swipe left/right | Alt+Tab / Alt+Shift+Tab |
| Three-finger swipe up | Win+Tab (task view) |

- Acceleration: speed-based curve (slow movement = precise, fast = covers the screen), with a sensitivity slider. Values tuned by trying them, starting from a gain of 1.0 below 5 px/frame rising to 3.0 above 40 px/frame.
- Check gestures the client already uses (`gesture_help.dart`) and keep the existing ones that don't conflict, so current users aren't surprised; update `gesture_help.dart` to show the new table.

## Not changed

Protocol, host. Relative mouse moves are already handled by the host.

## Risks

- Some phones' Flutter view may not keep focus needed for pointer capture when an overlay is shown; capture must be requested on the view that has focus.
- Mouse report rate: batching per frame is required, or the platform channel becomes the bottleneck.
- Samsung DeX and Android desktop modes may behave differently; test one Samsung phone.

## Tests

- Manual, phone + Bluetooth mouse, Windows host:
  1. Turn mouse lock on; move the mouse far right repeatedly → PC cursor keeps moving (no edge stop); phone cursor hidden.
  2. In a 3D game or Blender viewport: mouse-look works smoothly.
  3. Pull the notification shade → lock released, message shown; turn on again works.
  4. Back button exits mouse lock.
- Manual, trackpad: every gesture in the table works; existing gestures still work.

## Done when

Manual checks pass on two different Android phones (one Samsung).
