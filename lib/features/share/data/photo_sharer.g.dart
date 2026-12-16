// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'photo_sharer.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(photoSharer)
final photoSharerProvider = PhotoSharerProvider._();

final class PhotoSharerProvider
    extends $FunctionalProvider<PhotoSharer, PhotoSharer, PhotoSharer>
    with $Provider<PhotoSharer> {
  PhotoSharerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'photoSharerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$photoSharerHash();

  @$internal
  @override
  $ProviderElement<PhotoSharer> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PhotoSharer create(Ref ref) {
    return photoSharer(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PhotoSharer value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PhotoSharer>(value),
    );
  }
}

String _$photoSharerHash() => r'72a883bba15cc4ee088392e2ce5035450794214f';
