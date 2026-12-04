import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/clock/clock.dart';
import '../../../core/files/file_store.dart';
import '../../../core/settings/app_settings.dart';
import '../domain/ai_provider.dart';
import '../domain/prompt.dart';
import 'handoff_ai_provider.dart';
import 'prompt_repository.dart';

part 'ai_providers.g.dart';

/// The user's own prompts, live, by title.
@riverpod
Stream<List<Prompt>> ownPrompts(Ref ref) =>
    ref.watch(promptRepositoryProvider).watchAll();

/// Where Ask AI sends (m4-design §6): the hand-off to another app, or on
/// the Mac also to the browser.
@Riverpod(keepAlive: true)
AiProvider aiProvider(Ref ref) => HandoffAiProvider(
  files: ref.watch(fileStoreProvider),
  clock: ref.watch(clockProvider),
  settings: ref.watch(settingsStoreProvider),
);
