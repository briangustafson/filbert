import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/google_photos_import.dart';
import '../data/google_photos_picker.dart';

/// What [showGooglePhotosDialog] ended with.
sealed class GooglePhotosOutcome {
  const GooglePhotosOutcome();
}

class GooglePhotosPicked extends GooglePhotosOutcome {
  const GooglePhotosPicked(this.done);

  final GooglePhotosDone done;
}

class GooglePhotosFailed extends GooglePhotosOutcome {
  const GooglePhotosFailed(this.failure);

  final GooglePhotosFailure failure;
}

/// Opens Google's picker in the browser and waits for the user there, then
/// downloads what they picked (m3-design §9). Null if they cancel.
Future<GooglePhotosOutcome?> showGooglePhotosDialog(
  BuildContext context, {
  required bool single,
}) => showDialog<GooglePhotosOutcome>(
  context: context,
  barrierDismissible: false,
  builder: (_) => GooglePhotosDialog(single: single),
);

class GooglePhotosDialog extends ConsumerStatefulWidget {
  const GooglePhotosDialog({super.key, required this.single});

  final bool single;

  @override
  ConsumerState<GooglePhotosDialog> createState() => _GooglePhotosDialogState();
}

class _GooglePhotosDialogState extends ConsumerState<GooglePhotosDialog> {
  StreamSubscription<GooglePhotosProgress>? _sub;
  GooglePhotosProgress? _progress;

  GooglePhotosImport get _import => ref.read(googlePhotosImportProvider);

  @override
  void initState() {
    super.initState();
    _sub = _import
        .pick(single: widget.single)
        .listen(
          (progress) {
            if (progress is GooglePhotosDone) {
              _close(GooglePhotosPicked(progress));
            } else {
              setState(() => _progress = progress);
            }
          },
          onError: (Object e) {
            debugPrint('Google Photos failed: $e');
            _close(
              GooglePhotosFailed(
                e is GooglePhotosException
                    ? e.failure
                    : GooglePhotosFailure.other,
              ),
            );
          },
        );
  }

  void _close(GooglePhotosOutcome? outcome) {
    _sub = null;
    if (mounted) Navigator.pop(context, outcome);
  }

  Future<void> _cancel() async {
    final sub = _sub;
    _close(null);
    await sub?.cancel();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final (String text, double? value) = switch (progress) {
      GooglePhotosDownloading(:final done, :final total) => (
        'Downloading ${done < total ? done + 1 : total} of $total…',
        total == 0 ? null : done / total,
      ),
      GooglePhotosWaiting() => (
        widget.single
            ? 'Choose a photo in Google Photos, in your browser, then '
                  'click Done.'
            : 'Choose photos in Google Photos, in your browser, then '
                  'click Done.',
        null,
      ),
      _ => ('Opening Google Photos…', null),
    };
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Google Photos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: value),
          ],
        ),
        actions: [
          if (progress case GooglePhotosWaiting(:final pickerUri))
            TextButton(
              onPressed: () => unawaited(_import.reopen(pickerUri)),
              child: const Text('Open again'),
            ),
          TextButton(onPressed: _cancel, child: const Text('Cancel')),
        ],
      ),
    );
  }
}
