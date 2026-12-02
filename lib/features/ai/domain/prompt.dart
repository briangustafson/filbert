import 'package:flutter/foundation.dart';

/// A prompt the Ask AI sheet offers (m4-design §4): a built-in one, or one
/// of the user's own.
@immutable
class Prompt {
  const Prompt({
    required this.id,
    required this.title,
    required this.text,
    this.builtIn = false,
    this.comparesWithReference = false,
  });

  /// Built-ins: a stable `builtin:` id; own prompts: their record's UUIDv7.
  final String id;

  /// Shown in the list.
  final String title;

  /// Sent, after any edits in the sheet.
  final String text;

  final bool builtIn;

  /// The text asks to compare with the reference; the sheet says so when
  /// the reference isn't included (§4.1).
  final bool comparesWithReference;

  @override
  bool operator ==(Object other) =>
      other is Prompt &&
      other.id == id &&
      other.title == title &&
      other.text == text &&
      other.builtIn == builtIn &&
      other.comparesWithReference == comparesWithReference;

  @override
  int get hashCode =>
      Object.hash(id, title, text, builtIn, comparesWithReference);

  @override
  String toString() => 'Prompt($id, $title)';
}
