import 'dart:async';
import 'dart:ui';

import 'package:filbert/features/ai/data/prompt_repository.dart';
import 'package:filbert/features/ai/domain/ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_request.dart';
import 'package:filbert/features/ai/domain/prompt.dart';

/// Records what's sent and the button [anchors]; [fail] makes the next send
/// throw, [cancel] makes it return false (the user cancelled).
class FakeAiProvider implements AiProvider {
  FakeAiProvider({this.targets = const [AiTarget.share]});

  @override
  final List<AiTarget> targets;

  final sent = <(AiRequest, AiTarget)>[];
  final anchors = <Rect?>[];
  var fail = false;
  var cancel = false;

  @override
  Future<bool> send(
    AiRequest request, {
    required AiTarget target,
    Rect? anchor,
  }) async {
    if (fail) {
      fail = false;
      throw StateError('hand-off failed');
    }
    if (cancel) {
      cancel = false;
      return false;
    }
    sent.add((request, target));
    anchors.add(anchor);
    return true;
  }
}

/// Own prompts in memory, ordered as the Drift one orders them.
class FakePromptRepository implements PromptRepository {
  final _prompts = <String, Prompt>{};
  final _changes = StreamController<void>.broadcast();
  var _next = 1;

  List<Prompt> get all => _sorted();

  Prompt seed(String title, String text) {
    final prompt = Prompt(id: 'own-${_next++}', title: title, text: text);
    _prompts[prompt.id] = prompt;
    _changes.add(null);
    return prompt;
  }

  List<Prompt> _sorted() => _prompts.values.toList()
    ..sort((a, b) {
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
    });

  @override
  Stream<List<Prompt>> watchAll() async* {
    yield _sorted();
    yield* _changes.stream.map((_) => _sorted());
  }

  @override
  Future<Prompt> create({required String title, required String text}) async {
    if (title.trim().isEmpty || text.trim().isEmpty) throw ArgumentError();
    return seed(title.trim(), text.trim());
  }

  @override
  Future<void> update(
    String id, {
    required String title,
    required String text,
  }) async {
    if (!_prompts.containsKey(id)) throw PromptNotFoundException(id);
    _prompts[id] = Prompt(id: id, title: title.trim(), text: text.trim());
    _changes.add(null);
  }

  @override
  Future<void> delete(String id) async {
    _prompts.remove(id);
    _changes.add(null);
  }
}
