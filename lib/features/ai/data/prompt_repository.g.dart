// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'prompt_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(promptRepository)
final promptRepositoryProvider = PromptRepositoryProvider._();

final class PromptRepositoryProvider
    extends
        $FunctionalProvider<
          PromptRepository,
          PromptRepository,
          PromptRepository
        >
    with $Provider<PromptRepository> {
  PromptRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'promptRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$promptRepositoryHash();

  @$internal
  @override
  $ProviderElement<PromptRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PromptRepository create(Ref ref) {
    return promptRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromptRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromptRepository>(value),
    );
  }
}

String _$promptRepositoryHash() => r'e3abd24d207175495f0ebad9ae0450205992ea5d';
