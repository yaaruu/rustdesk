import 'dart:ui' show Offset;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/trackpad_accel.dart';

void main() {
  group('trackpadGain', () {
    test('returns 1.0 floor at and below 5 px/frame', () {
      expect(trackpadGain(-1.0, 1.0), 1.0);
      expect(trackpadGain(0.0, 1.0), 1.0);
      expect(trackpadGain(2.5, 1.0), 1.0);
      expect(trackpadGain(5.0, 1.0), 1.0);
    });

    test('caps at 3.0 at and above 40 px/frame', () {
      expect(trackpadGain(40.0, 1.0), 3.0);
      expect(trackpadGain(60.0, 1.0), 3.0);
      expect(trackpadGain(200.0, 1.0), 3.0);
    });

    test('increases strictly monotonically between 5 and 40 px/frame', () {
      var prev = trackpadGain(5.0, 1.0);
      for (var speed = 6.0; speed <= 40.0; speed += 1.0) {
        final next = trackpadGain(speed, 1.0);
        expect(next, greaterThan(prev),
            reason: 'gain at $speed should exceed gain at ${speed - 1.0}');
        prev = next;
      }
      // Midpoint of smoothstep (t = 0.5) has exact gain 2.0.
      expect(trackpadGain(22.5, 1.0), closeTo(2.0, 1e-9));
    });

    test('scales linearly with sensitivity and defaults to 1.0', () {
      expect(trackpadGain(22.5), closeTo(trackpadGain(22.5, 1.0), 1e-9));
      for (final speed in [0.0, 5.0, 15.0, 22.5, 40.0, 80.0]) {
        final base = trackpadGain(speed, 1.0);
        expect(trackpadGain(speed, 0.5), closeTo(base * 0.5, 1e-9));
        expect(trackpadGain(speed, 1.5), closeTo(base * 1.5, 1e-9));
        expect(trackpadGain(speed, 2.0), closeTo(base * 2.0, 1e-9));
      }
    });
  });

  group('trackpadSpeedPxPerFrame', () {
    test('normalizes displacement to a 16 ms frame across refresh rates', () {
      // 60 Hz (16 ms) -> 1x
      expect(trackpadSpeedPxPerFrame(10.0, 16000), closeTo(10.0, 1e-9));
      // 120 Hz (8 ms) -> 2x
      expect(trackpadSpeedPxPerFrame(10.0, 8000), closeTo(20.0, 1e-9));
      // 240 Hz (4 ms) -> 4x
      expect(trackpadSpeedPxPerFrame(10.0, 4000), closeTo(40.0, 1e-9));
    });

    test('handles zero/non-positive dt and clamps sub-2ms bursts', () {
      expect(trackpadSpeedPxPerFrame(0.0, 4000), 0.0);
      expect(trackpadSpeedPxPerFrame(8.0, 0), 8.0);
      expect(trackpadSpeedPxPerFrame(8.0, -100), 8.0);
      // 100 us burst clamps to kTrackpadMinDtMicros (2000 us -> 8x frame)
      expect(trackpadSpeedPxPerFrame(5.0, 100), closeTo(40.0, 1e-9));
    });
  });

  group('parseTrackpadSensitivity', () {
    test('parses valid values and clamps out-of-range inputs', () {
      expect(parseTrackpadSensitivity('1.0'), 1.0);
      expect(parseTrackpadSensitivity('0.5'), 0.5);
      expect(parseTrackpadSensitivity('1.75'), 1.75);
      expect(parseTrackpadSensitivity('2.0'), 2.0);
      expect(parseTrackpadSensitivity('0.1'), kTrackpadSensitivityMin);
      expect(parseTrackpadSensitivity('5.0'), kTrackpadSensitivityMax);
    });

    test('falls back to default 1.0 on missing or invalid input', () {
      expect(parseTrackpadSensitivity(null), kTrackpadSensitivityDefault);
      expect(parseTrackpadSensitivity(''), kTrackpadSensitivityDefault);
      expect(parseTrackpadSensitivity('abc'), kTrackpadSensitivityDefault);
      expect(clampTrackpadSensitivity(double.nan), kTrackpadSensitivityDefault);
      expect(clampTrackpadSensitivity(double.infinity),
          kTrackpadSensitivityDefault);
    });
  });

  group('classifyThreeFingerSwipe', () {
    test('returns null below minimum distance', () {
      expect(classifyThreeFingerSwipe(Offset.zero), isNull);
      expect(classifyThreeFingerSwipe(const Offset(59.9, 0.0)), isNull);
      expect(classifyThreeFingerSwipe(const Offset(-59.9, 10.0)), isNull);
      expect(classifyThreeFingerSwipe(const Offset(0.0, -59.9)), isNull);
      expect(classifyThreeFingerSwipe(const Offset(45.0, 45.0)), isNull);
    });

    test('classifies left, right, up, and down on dominant axis', () {
      expect(
        classifyThreeFingerSwipe(const Offset(-60.0, 0.0)),
        ThreeFingerSwipeDirection.left,
      );
      expect(
        classifyThreeFingerSwipe(const Offset(60.0, 15.0)),
        ThreeFingerSwipeDirection.right,
      );
      expect(
        classifyThreeFingerSwipe(const Offset(20.0, -80.0)),
        ThreeFingerSwipeDirection.up,
      );
      expect(
        classifyThreeFingerSwipe(const Offset(-10.0, 75.0)),
        ThreeFingerSwipeDirection.down,
      );
    });

    test('returns null on exact 45-degree diagonal', () {
      expect(classifyThreeFingerSwipe(const Offset(70.0, 70.0)), isNull);
      expect(classifyThreeFingerSwipe(const Offset(-80.0, -80.0)), isNull);
    });
  });

  group('two-finger trackpad helpers', () {
    test('classifies pinch vs scroll and respects allowZoom', () {
      expect(
        classifyTwoFingerMode(
          scale: 1.03,
          accumulatedFocalDelta: const Offset(4.0, 4.0),
          allowZoom: true,
        ),
        TwoFingerGestureMode.undecided,
      );
      expect(
        classifyTwoFingerMode(
          scale: 1.15,
          accumulatedFocalDelta: const Offset(4.0, 2.0),
          allowZoom: true,
        ),
        TwoFingerGestureMode.zoom,
      );
      expect(
        classifyTwoFingerMode(
          scale: 1.15,
          accumulatedFocalDelta: const Offset(0.0, 15.0),
          allowZoom: false,
        ),
        TwoFingerGestureMode.scroll,
      );
      expect(
        classifyTwoFingerMode(
          scale: 1.02,
          accumulatedFocalDelta: const Offset(15.0, 2.0),
          allowZoom: true,
        ),
        TwoFingerGestureMode.scroll,
      );
    });

    test('filters dominant-axis wobble while keeping diagonal scroll', () {
      expect(
        filterTwoFingerScrollDelta(const Offset(2.0, 10.0)),
        const Offset(0.0, 10.0),
      );
      expect(
        filterTwoFingerScrollDelta(const Offset(-10.0, 3.0)),
        const Offset(-10.0, 0.0),
      );
      expect(
        filterTwoFingerScrollDelta(const Offset(8.0, 8.0)),
        const Offset(8.0, 8.0),
      );
    });
  });
}
