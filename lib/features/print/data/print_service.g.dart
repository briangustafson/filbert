// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'print_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(printService)
final printServiceProvider = PrintServiceProvider._();

final class PrintServiceProvider
    extends $FunctionalProvider<PrintService, PrintService, PrintService>
    with $Provider<PrintService> {
  PrintServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'printServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$printServiceHash();

  @$internal
  @override
  $ProviderElement<PrintService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PrintService create(Ref ref) {
    return printService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PrintService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PrintService>(value),
    );
  }
}

String _$printServiceHash() => r'99c281a4749a81d61ee770d1f8010982ee982835';

@ProviderFor(printPdfBuild)
final printPdfBuildProvider = PrintPdfBuildProvider._();

final class PrintPdfBuildProvider
    extends $FunctionalProvider<PrintPdfBuild, PrintPdfBuild, PrintPdfBuild>
    with $Provider<PrintPdfBuild> {
  PrintPdfBuildProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'printPdfBuildProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$printPdfBuildHash();

  @$internal
  @override
  $ProviderElement<PrintPdfBuild> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PrintPdfBuild create(Ref ref) {
    return printPdfBuild(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PrintPdfBuild value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PrintPdfBuild>(value),
    );
  }
}

String _$printPdfBuildHash() => r'5d26357a503be4420df94ee203e322212a78d957';
