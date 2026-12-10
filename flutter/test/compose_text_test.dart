import 'package:flutter/services.dart';
import 'package:flutter_hbb/mobile/widgets/compose_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('planTyping', () {
    test('line breaks become real Enter presses', () {
      expect(planTyping('hello\r\nworld\n'), const [
        ComposeType('hello'),
        ComposeEnterKey(),
        ComposeType('world'),
        ComposeEnterKey(),
      ]);
    });

    test('send and press Enter adds a final Enter', () {
      expect(planTyping('ls -la', pressEnterAfter: true),
          const [ComposeType('ls -la'), ComposeEnterKey()]);
    });

    test('long text is split into chunks without cutting emoji', () {
      final ops = planTyping('ab👍🏽cd', chunk: 3);
      expect(ops, const [ComposeType('ab👍🏽'), ComposeType('cd')]);
    });
  });

  group('takeLiveCommit', () {
    test('a word still being composed is not sent', () {
      const v = TextEditingValue(
          text: 'helo', composing: TextRange(start: 0, end: 4));
      expect(takeLiveCommit(v), isNull);
    });

    test('text is sent once the keyboard commits it', () {
      const v = TextEditingValue(text: 'hello ');
      expect(takeLiveCommit(v), 'hello ');
    });

    test('empty box sends nothing', () {
      expect(takeLiveCommit(TextEditingValue.empty), isNull);
    });
  });

  group('history', () {
    test('newest first, no duplicates, capped', () {
      var h = <String>[];
      for (final t in ['a', 'b', 'a', 'c']) {
        h = pushHistory(h, t, max: 2);
      }
      expect(h, ['c', 'a']);
    });

    test('broken stored history reads as empty', () {
      expect(decodeHistory('not json'), isEmpty);
    });
  });
}
