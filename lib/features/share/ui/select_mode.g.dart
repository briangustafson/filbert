// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'select_mode.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Select mode on a project's photos (m6-design §3): null when off, else
/// the ticked photos in order. Lives while the project screen watches it,
/// so leaving the screen ends it. A deleted photo drops out.

@ProviderFor(ShareSelectMode)
final shareSelectModeProvider = ShareSelectModeFamily._();

/// Select mode on a project's photos (m6-design §3): null when off, else
/// the ticked photos in order. Lives while the project screen watches it,
/// so leaving the screen ends it. A deleted photo drops out.
final class ShareSelectModeProvider
    extends $NotifierProvider<ShareSelectMode, ShareSelection?> {
  /// Select mode on a project's photos (m6-design §3): null when off, else
  /// the ticked photos in order. Lives while the project screen watches it,
  /// so leaving the screen ends it. A deleted photo drops out.
  ShareSelectModeProvider._({
    required ShareSelectModeFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'shareSelectModeProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$shareSelectModeHash();

  @override
  String toString() {
    return r'shareSelectModeProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  ShareSelectMode create() => ShareSelectMode();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ShareSelection? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ShareSelection?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ShareSelectModeProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$shareSelectModeHash() => r'26004348fd860c97943afa28cc0438d0ea3c66ed';

/// Select mode on a project's photos (m6-design §3): null when off, else
/// the ticked photos in order. Lives while the project screen watches it,
/// so leaving the screen ends it. A deleted photo drops out.

final class ShareSelectModeFamily extends $Family
    with
        $ClassFamilyOverride<
          ShareSelectMode,
          ShareSelection?,
          ShareSelection?,
          ShareSelection?,
          String
        > {
  ShareSelectModeFamily._()
    : super(
        retry: null,
        name: r'shareSelectModeProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Select mode on a project's photos (m6-design §3): null when off, else
  /// the ticked photos in order. Lives while the project screen watches it,
  /// so leaving the screen ends it. A deleted photo drops out.

  ShareSelectModeProvider call(String projectId) =>
      ShareSelectModeProvider._(argument: projectId, from: this);

  @override
  String toString() => r'shareSelectModeProvider';
}

/// Select mode on a project's photos (m6-design §3): null when off, else
/// the ticked photos in order. Lives while the project screen watches it,
/// so leaving the screen ends it. A deleted photo drops out.

abstract class _$ShareSelectMode extends $Notifier<ShareSelection?> {
  late final _$args = ref.$arg as String;
  String get projectId => _$args;

  ShareSelection? build(String projectId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ShareSelection?, ShareSelection?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ShareSelection?, ShareSelection?>,
              ShareSelection?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
