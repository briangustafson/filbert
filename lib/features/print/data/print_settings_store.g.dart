// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'print_settings_store.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(printSettingsStore)
final printSettingsStoreProvider = PrintSettingsStoreProvider._();

final class PrintSettingsStoreProvider
    extends
        $FunctionalProvider<
          PrintSettingsStore,
          PrintSettingsStore,
          PrintSettingsStore
        >
    with $Provider<PrintSettingsStore> {
  PrintSettingsStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'printSettingsStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$printSettingsStoreHash();

  @$internal
  @override
  $ProviderElement<PrintSettingsStore> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PrintSettingsStore create(Ref ref) {
    return printSettingsStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PrintSettingsStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PrintSettingsStore>(value),
    );
  }
}

String _$printSettingsStoreHash() =>
    r'cb2a4a2de53b60630da1aa298273bc789ddba0b5';
