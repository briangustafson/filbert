// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'google_photos_import.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(googlePhotosImport)
final googlePhotosImportProvider = GooglePhotosImportProvider._();

final class GooglePhotosImportProvider
    extends
        $FunctionalProvider<
          GooglePhotosImport,
          GooglePhotosImport,
          GooglePhotosImport
        >
    with $Provider<GooglePhotosImport> {
  GooglePhotosImportProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'googlePhotosImportProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$googlePhotosImportHash();

  @$internal
  @override
  $ProviderElement<GooglePhotosImport> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  GooglePhotosImport create(Ref ref) {
    return googlePhotosImport(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GooglePhotosImport value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GooglePhotosImport>(value),
    );
  }
}

String _$googlePhotosImportHash() =>
    r'c60fb9af4681166b2e3c21937d718d0157e9a6cd';

/// Whether Add photos offers Google Photos: on the Mac only (m3-design §9;
/// Android's own picker already lists Google Photos).

@ProviderFor(googlePhotosAvailable)
final googlePhotosAvailableProvider = GooglePhotosAvailableProvider._();

/// Whether Add photos offers Google Photos: on the Mac only (m3-design §9;
/// Android's own picker already lists Google Photos).

final class GooglePhotosAvailableProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether Add photos offers Google Photos: on the Mac only (m3-design §9;
  /// Android's own picker already lists Google Photos).
  GooglePhotosAvailableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'googlePhotosAvailableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$googlePhotosAvailableHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return googlePhotosAvailable(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$googlePhotosAvailableHash() =>
    r'fa54ec3ce1569d014bcc9095692ed7c8c711040c';
