import 'dart:ui' show Offset;

const String kOptionTrackpadSensitivity = 'trackpad-sensitivity';

const double kTrackpadAccelMinSpeed = 5.0;
const double kTrackpadAccelMaxSpeed = 40.0;
const double kTrackpadAccelMinGain = 1.0;
const double kTrackpadAccelMaxGain = 3.0;

const double kTrackpadSensitivityMin = 0.5;
const double kTrackpadSensitivityMax = 2.0;
const double kTrackpadSensitivityDefault = 1.0;

const double kTrackpadFrameMicros = 16000.0;
// 2 ms floor (500 Hz cap) prevents coalesced/burst timestamps from spiking speed
// while keeping full resolution on 240 Hz (~4.17 ms) touch screens.
const int kTrackpadMinDtMicros = 2000;

const double kThreeFingerSwipeMinDistance = 60.0;

const double kTwoFingerPinchThreshold = 0.12;
const double kTwoFingerScrollThreshold = 12.0;
const double kTwoFingerScrollStepPx = 14.0;
const double kTwoFingerScrollAxisLockRatio = 1.6;

enum ThreeFingerSwipeDirection { left, right, up, down }

enum TwoFingerGestureMode { undecided, scroll, zoom }

/// Returns the cursor movement gain for [speedPxPerFrame] (logical pixels per
/// 16 ms frame), scaled by [sensitivity].
///
/// Gain is 1.0 at or below 5 px/frame, rises via smoothstep to 3.0 at 40
/// px/frame and above, then multiplies by [sensitivity].
double trackpadGain(
  double speedPxPerFrame, [
  double sensitivity = kTrackpadSensitivityDefault,
]) {
  final double baseGain;
  if (speedPxPerFrame <= kTrackpadAccelMinSpeed) {
    baseGain = kTrackpadAccelMinGain;
  } else if (speedPxPerFrame >= kTrackpadAccelMaxSpeed) {
    baseGain = kTrackpadAccelMaxGain;
  } else {
    final t = (speedPxPerFrame - kTrackpadAccelMinSpeed) /
        (kTrackpadAccelMaxSpeed - kTrackpadAccelMinSpeed);
    final smooth = t * t * (3.0 - 2.0 * t);
    baseGain = kTrackpadAccelMinGain +
        (kTrackpadAccelMaxGain - kTrackpadAccelMinGain) * smooth;
  }
  return baseGain * sensitivity;
}

/// Converts a single pan update's distance in logical pixels and elapsed time
/// [dtMicros] into speed normalized to a 16 ms frame.
double trackpadSpeedPxPerFrame(double distancePx, int dtMicros) {
  if (distancePx <= 0.0) {
    return 0.0;
  }
  if (dtMicros <= 0) {
    return distancePx;
  }
  final effectiveDt =
      dtMicros < kTrackpadMinDtMicros ? kTrackpadMinDtMicros : dtMicros;
  return distancePx * (kTrackpadFrameMicros / effectiveDt);
}

double clampTrackpadSensitivity(double value) {
  if (!value.isFinite) {
    return kTrackpadSensitivityDefault;
  }
  return value
      .clamp(kTrackpadSensitivityMin, kTrackpadSensitivityMax)
      .toDouble();
}

double parseTrackpadSensitivity(String? raw) {
  if (raw == null || raw.isEmpty) {
    return kTrackpadSensitivityDefault;
  }
  final parsed = double.tryParse(raw.trim());
  if (parsed == null) {
    return kTrackpadSensitivityDefault;
  }
  return clampTrackpadSensitivity(parsed);
}

/// Classifies a three-finger swipe from its accumulated [totalDelta].
///
/// Returns `null` when neither axis reaches [minDistance] or when both axes
/// moved equally.
ThreeFingerSwipeDirection? classifyThreeFingerSwipe(
  Offset totalDelta, {
  double minDistance = kThreeFingerSwipeMinDistance,
}) {
  final absDx = totalDelta.dx.abs();
  final absDy = totalDelta.dy.abs();
  if (absDx < minDistance && absDy < minDistance) {
    return null;
  }
  if (absDx > absDy) {
    return totalDelta.dx < 0
        ? ThreeFingerSwipeDirection.left
        : ThreeFingerSwipeDirection.right;
  }
  if (absDy > absDx) {
    return totalDelta.dy < 0
        ? ThreeFingerSwipeDirection.up
        : ThreeFingerSwipeDirection.down;
  }
  return null;
}

TwoFingerGestureMode classifyTwoFingerMode({
  required double scale,
  required Offset accumulatedFocalDelta,
  required bool allowZoom,
}) {
  if (allowZoom && (scale - 1.0).abs() >= kTwoFingerPinchThreshold) {
    return TwoFingerGestureMode.zoom;
  }
  if (accumulatedFocalDelta.distance >= kTwoFingerScrollThreshold) {
    return TwoFingerGestureMode.scroll;
  }
  return TwoFingerGestureMode.undecided;
}

Offset filterTwoFingerScrollDelta(Offset delta) {
  final absDx = delta.dx.abs();
  final absDy = delta.dy.abs();
  if (absDy >= absDx * kTwoFingerScrollAxisLockRatio) {
    return Offset(0.0, delta.dy);
  }
  if (absDx >= absDy * kTwoFingerScrollAxisLockRatio) {
    return Offset(delta.dx, 0.0);
  }
  return delta;
}
