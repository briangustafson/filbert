// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conflicts.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(conflictRepository)
final conflictRepositoryProvider = ConflictRepositoryProvider._();

final class ConflictRepositoryProvider
    extends
        $FunctionalProvider<
          ConflictRepository,
          ConflictRepository,
          ConflictRepository
        >
    with $Provider<ConflictRepository> {
  ConflictRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'conflictRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$conflictRepositoryHash();

  @$internal
  @override
  $ProviderElement<ConflictRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ConflictRepository create(Ref ref) {
    return conflictRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConflictRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConflictRepository>(value),
    );
  }
}

String _$conflictRepositoryHash() =>
    r'5fa96cda72506b533a096f5f02ddabb6ba7907af';

/// The conflicts waiting for the user (the project list's badge, the
/// Conflicts screen).

@ProviderFor(syncConflicts)
final syncConflictsProvider = SyncConflictsProvider._();

/// The conflicts waiting for the user (the project list's badge, the
/// Conflicts screen).

final class SyncConflictsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SyncConflictView>>,
          List<SyncConflictView>,
          Stream<List<SyncConflictView>>
        >
    with
        $FutureModifier<List<SyncConflictView>>,
        $StreamProvider<List<SyncConflictView>> {
  /// The conflicts waiting for the user (the project list's badge, the
  /// Conflicts screen).
  SyncConflictsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncConflictsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncConflictsHash();

  @$internal
  @override
  $StreamProviderElement<List<SyncConflictView>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<SyncConflictView>> create(Ref ref) {
    return syncConflicts(ref);
  }
}

String _$syncConflictsHash() => r'e66cb2a6e41aeba3ba8cab320d8ce03cb90197c4';
