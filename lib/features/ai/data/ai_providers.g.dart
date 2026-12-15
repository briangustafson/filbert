// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The user's own prompts, live, by title.

@ProviderFor(ownPrompts)
final ownPromptsProvider = OwnPromptsProvider._();

/// The user's own prompts, live, by title.

final class OwnPromptsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Prompt>>,
          List<Prompt>,
          Stream<List<Prompt>>
        >
    with $FutureModifier<List<Prompt>>, $StreamProvider<List<Prompt>> {
  /// The user's own prompts, live, by title.
  OwnPromptsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ownPromptsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ownPromptsHash();

  @$internal
  @override
  $StreamProviderElement<List<Prompt>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Prompt>> create(Ref ref) {
    return ownPrompts(ref);
  }
}

String _$ownPromptsHash() => r'c24b2fa7b6c5ecc138c14f37d961d56acecb620b';

/// Where Ask AI sends (m4-design §6): the hand-off to another app, or on
/// the Mac also to the browser.

@ProviderFor(aiProvider)
final aiProviderProvider = AiProviderProvider._();

/// Where Ask AI sends (m4-design §6): the hand-off to another app, or on
/// the Mac also to the browser.

final class AiProviderProvider
    extends $FunctionalProvider<AiProvider, AiProvider, AiProvider>
    with $Provider<AiProvider> {
  /// Where Ask AI sends (m4-design §6): the hand-off to another app, or on
  /// the Mac also to the browser.
  AiProviderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'aiProviderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$aiProviderHash();

  @$internal
  @override
  $ProviderElement<AiProvider> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AiProvider create(Ref ref) {
    return aiProvider(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AiProvider value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AiProvider>(value),
    );
  }
}

String _$aiProviderHash() => r'bac6e15d69cd225cbcb58f95dd1f87004f5068c9';
