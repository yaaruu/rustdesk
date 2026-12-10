# RFC 0004: Physical mouse lock and trackpad gestures

Status: Implemented, not yet checked with a physical mouse · Platform: Android (API 26+ for mouse lock)

## Problem

1. **No mouse lock on Android.** With a Bluetooth/USB mouse connected to the phone, the Android cursor stops at the screen edges and moves in absolute positions. Games and 3D apps on the PC need raw relative movement (mouse-look). Upstream relative mouse mode is desktop-only.
2. **Trackpad mode is basic.** In mouse mode the phone screen is a trackpad, but movement has no acceleration curve and few gestures.

## Part A: mouse lock with Android pointer capture

Android lets an app take the mouse: `View.requestPointerCapture()`. While captured, the system cursor is hidden, the mouse has no screen edges, and raw relative movement goes to the view's `OnCapturedPointerListener` instead of Flutter.

- `PointerCapture.kt` (created in `MainActivity.configureFlutterEngine`) serves the channel `org.rustdesk.rustdesk/host`, the same channel and method names macOS uses for its native relative mouse mode, so `RelativeMouseModel` drives both:
  - `enableNativeRelativeMouseMode` / `disableNativeRelativeMouseMode` request and release capture on the Flutter view.
  - Movement is summed and sent as `onMouseDelta {dx, dy}` at most every 8 ms (a 1000 Hz mouse would flood the channel); the sub-pixel remainder is kept.
  - Buttons go as `onMouseButton {buttons, down}`, one per changed button (Flutter button bits), after any pending movement. Wheel goes as `onMouseWheel {dx, dy}` (±1 per notch, the direction convention of `InputModel`'s wheel path).
  - `Activity.onPointerCaptureChanged(false)` while locked: buttons still down are released, then `onCaptureLost`.
- `RelativeMouseModel`: the native path is enabled on Android when `setRelativeMouseMode(true, capturePointer: true)` is called (`InputModel.setMouseLock`). Without `capturePointer`, mobile relative mode still serves the virtual joystick as upstream. Capture lost → relative mode off, toast "Mouse released".
- UI: a lock button in the session bar, in mouse (trackpad) mode or once a physical mouse was used. Without a physical mouse the lock needs no capture: one-finger trackpad drags are sent as relative movement (scaled to remote pixels), so a game's camera turns; taps still click. Back releases the lock instead of closing the session. The desktop exit shortcut (Ctrl+Alt on Windows hosts) still works.

## Part B: trackpad gestures and acceleration

Mouse mode only (`touchMode` off); touch mode is unchanged. Implemented in `remote_input.dart` and `gestures.dart`.

| Gesture | Action |
|---|---|
| One finger move | Move cursor (relative), accelerated |
| Tap | Left click |
| Two-finger tap | Right click |
| Three-finger tap | Middle click |
| Double tap and move | Drag (left button held) |
| Two-finger move | Scroll, vertical and horizontal |
| Three-finger swipe left / right | Alt+Tab / Alt+Shift+Tab |
| Three-finger swipe up | Win+Tab (task view) |

- Acceleration (`trackpad_accel.dart`): gain 1.0 below 5 px per 16 ms, smoothstep to 3.0 at 40 px per 16 ms, times a sensitivity of 0.5–2.0. Speed uses the real time between touch samples (phones report up to 240 Hz).
- Sensitivity: slider in the gesture help panel, stored per peer (`trackpad-sensitivity`).
- Chords are sent with `InputModel.sendKeyChord` (map mode HID events; legacy names for Android peers).
- Changed from upstream mouse mode: two fingers used to always zoom/pan the local view; now the first movement decides: spreading/pinching zooms (when the canvas isn't locked), moving together scrolls. Three-finger vertical drag used to scroll; three fingers now swipe for the chords above.

## Not changed

Protocol, host. Relative mouse moves are already handled by the host.

## Risks

- Some phones' Flutter view may not keep the focus pointer capture needs when an overlay is shown.
- Samsung DeX and Android desktop modes may behave differently.

## Tests

- `flutter/test/trackpad_accel_test.dart`: gain floor, cap, monotonic curve, sensitivity scaling, swipe classification.
- Manual, phone + Bluetooth mouse, Windows host:
  1. Turn mouse lock on; move the mouse far right repeatedly → PC cursor keeps moving (no edge stop); phone cursor hidden.
  2. In a 3D game or Blender viewport: mouse-look works smoothly.
  3. Pull the notification shade → lock released, message shown; turning it on again works.
  4. Back button exits mouse lock.
- Manual, trackpad: every gesture in the table works.
