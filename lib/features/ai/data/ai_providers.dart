import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/ai_provider.dart';
import '../domain/ai_request.dart';
import '../domain/prompt.dart';
import 'prompt_repository.dart';

part 'ai_providers.g.dart';

/// The user's own prompts, live, by title.
@riverpod
Stream<List<Prompt>> ownPrompts(Ref ref) =>
    ref.watch(promptRepositoryProvider).watchAll();

/// Where Ask AI sends (m4-design §6). Until the hand-off (T5) it only copies
/// the prompt.
@Riverpod(keepAlive: true)
AiProvider aiProvider(Ref ref) => const ClipboardOnlyAiProvider();

/// Copies the text and nothing else: a stand-in until `HandoffAiProvider`
/// (T5), so the sheet can be tried.
class ClipboardOnlyAiProvider implements AiProvider {
  const ClipboardOnlyAiProvider();

  @override
  List<AiTarget> get targets => const [AiTarget.share];

  @override
  Future<void> send(AiRequest request, {required AiTarget target}) =>
      Clipboard.setData(ClipboardData(text: request.text));
}
