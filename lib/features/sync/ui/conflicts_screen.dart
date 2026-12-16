import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sync_engine/sync_engine.dart' show RecordKey, RecordKind;

import '../../../app/layout.dart';
import '../../../app/routes.dart';
import '../../../app/shortcuts.dart';
import '../../../core/clock/clock.dart';
import '../../photos/domain/project_image.dart';
import '../../photos/ui/image_thumbnail.dart';
import '../data/conflicts.dart';
import '../data/sync_controller.dart';
import 'sync_settings_section.dart' show timeAgo;

/// The project list's sync-conflict badge (m3-design §7.2); nothing when
/// there are none.
class ConflictsBadge extends ConsumerWidget {
  const ConflictsBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(syncConflictsProvider).value?.length ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Sync conflicts',
      icon: Badge(label: Text('$count'), child: const Icon(Icons.sync_problem)),
      onPressed: () => context.go(Routes.conflicts),
    );
  }
}

/// One card per record changed here and on another device; the user keeps
/// one version (m3-design §7.2).
class ConflictsScreen extends ConsumerStatefulWidget {
  const ConflictsScreen({super.key});

  static const anotherDevice = 'another device';

  @override
  ConsumerState<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends ConsumerState<ConflictsScreen> {
  /// The user's choice per card: true keeps this device's version.
  final _keepHere = <RecordKey, bool>{};
  final _resolving = <RecordKey>{};

  Future<void> _resolve(SyncConflictView conflict, bool keepHere) async {
    setState(() => _resolving.add(conflict.key));
    try {
      await ref
          .read(conflictRepositoryProvider)
          .resolve(conflict.key, keepHere: keepHere);
      // Push this device's version, or settle the other, at once.
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    } finally {
      if (mounted) setState(() => _resolving.remove(conflict.key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final conflicts = ref.watch(syncConflictsProvider);
    final now = ref.watch(clockProvider).now();
    return KeyBindings(
      bindings: [
        KeyBinding(
          const SingleActivator(LogicalKeyboardKey.escape),
          () => Navigator.maybePop(context),
        ),
      ],
      child: Scaffold(
        appBar: AppBar(title: const Text('Sync conflicts')),
        body: MaxWidth(
          child: switch (conflicts) {
            AsyncData(:final value) when value.isEmpty => const Center(
              child: Text('No conflicts'),
            ),
            AsyncData(:final value) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final conflict in value)
                  _ConflictCard(
                    key: ValueKey(conflict.key),
                    conflict: conflict,
                    now: now,
                    keepHere: _keepHere[conflict.key] ?? !conflict.thereIsNewer,
                    resolving: _resolving.contains(conflict.key),
                    onChoose: (keepHere) =>
                        setState(() => _keepHere[conflict.key] = keepHere),
                    onKeep: (keepHere) => _resolve(conflict, keepHere),
                  ),
              ],
            ),
            AsyncError() => const Center(
              child: Text('Couldn’t read the conflicts'),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    super.key,
    required this.conflict,
    required this.now,
    required this.keepHere,
    required this.resolving,
    required this.onChoose,
    required this.onKeep,
  });

  final SyncConflictView conflict;
  final DateTime now;
  final bool keepHere;
  final bool resolving;
  final ValueChanged<bool> onChoose;
  final ValueChanged<bool> onKeep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final there = conflict.there.deviceName ?? ConflictsScreen.anotherDevice;
    final what = conflict.key.kind == RecordKind.image
        ? 'A photo in ${conflict.title}'
        : conflict.title;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(what, style: theme.textTheme.titleMedium),
            Text(
              'Changed here and on $there',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _VersionTile(
                      label: conflict.here.deviceName == null
                          ? 'This device'
                          : 'This device (${conflict.here.deviceName})',
                      version: conflict.here,
                      now: now,
                      selected: keepHere,
                      onTap: () => onChoose(true),
                      child: _content(context, conflict, here: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _VersionTile(
                      label: there[0].toUpperCase() + there.substring(1),
                      version: conflict.there,
                      now: now,
                      selected: !keepHere,
                      onTap: () => onChoose(false),
                      child: _content(context, conflict, here: false),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: resolving ? null : () => onKeep(keepHere),
                child: const Text('Keep selected'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _content(
    BuildContext context,
    SyncConflictView conflict, {
    required bool here,
  }) {
    final version = here ? conflict.here : conflict.there;
    if (version.deleted) return const Text('Deleted');
    return switch (conflict.detail) {
      ImageConflictDetail(here: final a, there: final b) => _Photo(
        image: here ? a : b,
        size: 160,
      ),
      final ProjectConflictDetail d => _ProjectFields(detail: d, here: here),
    };
  }
}

/// A version of a photo, its crop rendered from the original.
class _Photo extends StatelessWidget {
  const _Photo({required this.image, required this.size});

  final ProjectImage image;
  final double size;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: size, maxWidth: size),
    child: AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ImageThumbnail(image: image),
      ),
    ),
  );
}

/// The project fields that differ, as one version has them.
class _ProjectFields extends StatelessWidget {
  const _ProjectFields({required this.detail, required this.here});

  final ProjectConflictDetail detail;
  final bool here;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    Widget label(String l) => Text(
      l,
      style: text.labelSmall?.copyWith(color: colors.onSurfaceVariant),
    );
    final reference = here ? detail.hereReference : detail.thereReference;
    final finalPainting = here ? detail.hereFinal : detail.thereFinal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final field in detail.fields) ...[
          label(field.label),
          Text(
            (here ? field.here : field.there).isEmpty
                ? '—'
                : (here ? field.here : field.there),
          ),
          const SizedBox(height: 6),
        ],
        if (detail.referenceChanged) ...[
          label('Reference photo'),
          const SizedBox(height: 4),
          if (reference == null)
            const Text('None')
          else
            _Photo(image: reference, size: 64),
          const SizedBox(height: 6),
        ],
        if (detail.finalChanged) ...[
          label('Final painting'),
          const SizedBox(height: 4),
          if (finalPainting == null)
            const Text('None')
          else
            _Photo(image: finalPainting, size: 64),
        ],
      ],
    );
  }
}

class _VersionTile extends StatelessWidget {
  const _VersionTile({
    required this.label,
    required this.version,
    required this.now,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final ConflictVersion version;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: selected ? colors.primary : colors.outline,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(label, style: text.titleSmall)),
                ],
              ),
              Text(
                '${version.deleted ? 'Deleted' : 'Changed'} '
                '${timeAgo(version.changedAt, now)}',
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
