import 'dart:convert';

import 'package:flutter/widgets.dart';

/// Texts longer than this are pasted through the clipboard instead of typed.
/// Typed text is also sent in chunks of this size.
const kComposeTypeLimit = 200;
const kComposeHistoryMax = 20;

/// What the Enter key of the phone keyboard does in the compose bar.
enum ComposeEnter {
  newline('newline'),
  send('send'),
  sendEnter('send_enter');

  const ComposeEnter(this.option);
  final String option;

  static ComposeEnter fromOption(String value) => ComposeEnter.values
      .firstWhere((e) => e.option == value, orElse: () => ComposeEnter.newline);
}

sealed class ComposeOp {
  const ComposeOp();
}

class ComposeType extends ComposeOp {
  const ComposeType(this.text);
  final String text;

  @override
  bool operator ==(Object other) => other is ComposeType && other.text == text;
  @override
  int get hashCode => text.hashCode;
  @override
  String toString() => 'ComposeType($text)';
}

class ComposeEnterKey extends ComposeOp {
  const ComposeEnterKey();

  @override
  bool operator ==(Object other) => other is ComposeEnterKey;
  @override
  int get hashCode => 1;
  @override
  String toString() => 'ComposeEnterKey()';
}

/// Turns composed text into what is sent to the remote device: text chunks
/// typed as Unicode, and real Enter presses for line breaks (a typed `\n`
/// is not a new line in most apps).
List<ComposeOp> planTyping(String text,
    {bool pressEnterAfter = false, int chunk = kComposeTypeLimit}) {
  final ops = <ComposeOp>[];
  final lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  for (var i = 0; i < lines.length; i++) {
    if (i > 0) ops.add(const ComposeEnterKey());
    // Split by user-perceived characters so emoji are never cut in half.
    var rest = lines[i].characters;
    while (rest.isNotEmpty) {
      final part = rest.take(chunk);
      ops.add(ComposeType(part.string));
      rest = rest.skip(chunk);
    }
  }
  if (pressEnterAfter) ops.add(const ComposeEnterKey());
  return ops;
}

/// Live typing: the text to send now, or null while the keyboard is still
/// composing (autocorrect candidate, swipe word, IME conversion). Composing
/// text is never sent, so autocorrect can't send a wrong word.
String? takeLiveCommit(TextEditingValue value) {
  if (value.text.isEmpty) return null;
  final composing = value.composing;
  if (composing.isValid && !composing.isCollapsed) return null;
  return value.text;
}

/// Newest first, no duplicates, at most [max] items.
List<String> pushHistory(List<String> history, String text,
    {int max = kComposeHistoryMax}) {
  return [text, ...history.where((e) => e != text)].take(max).toList();
}

List<String> decodeHistory(String raw) {
  if (raw.isEmpty) return [];
  try {
    return (jsonDecode(raw) as List).whereType<String>().toList();
  } catch (_) {
    return [];
  }
}
