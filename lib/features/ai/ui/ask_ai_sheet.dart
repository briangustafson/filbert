import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/adaptive_sheet.dart';
import '../../photo_viewer/photo_files.dart';
import '../../photos/data/image_providers.dart';
import '../../photos/domain/project_image.dart';
import '../../projects/data/project_providers.dart';
import '../../projects/domain/project.dart';
import '../../projects/domain/size_presets.dart';
import '../data/ai_providers.dart';
import '../data/prompt_repository.dart';
import '../domain/ai_prompt_composer.dart';
import '../domain/ai_provider.dart';
import '../domain/ai_request.dart';
import '../domain/builtin_prompts.dart';
import '../domain/prompt.dart';
import 'prompt_dialogs.dart';

/// Opens the Ask AI sheet about [image] (m4-design §3). True once a
/// hand-off has started.
Future<bool?> showAskAiSheet(BuildContext context, ProjectImage image) =>
    showAdaptiveSheet<bool>(context, builder: (_) => AskAiSheet(image: image));

/// The prompt list, the editable text, the include options and the send
/// buttons (m4-design §3.1). The buttons stay put while the rest scrolls.
class AskAiSheet extends ConsumerStatefulWidget {
  const AskAiSheet({super.key, required this.image});

  final ProjectImage image;

  @override
  ConsumerState<AskAiSheet> createState() => _AskAiSheetState();
}

class _AskAiSheetState extends ConsumerState<AskAiSheet> {
  final _text = TextEditingController(text: builtInPrompts.first.text);
  Prompt _selected = builtInPrompts.first;
  var _withReference = true;
  var _withNotes = true;
  var _withSize = true;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _select(Prompt prompt) => setState(() {
    _selected = prompt;
    _text.text = prompt.text;
    _error = null;
  });

  bool get _edited => _text.text.trim() != _selected.text.trim();

  Future<void> _saveAsMine() async {
    final title = await askPromptTitle(context, initial: _selected.title);
    if (title == null || !mounted) return;
    final saved = await ref
        .read(promptRepositoryProvider)
        .create(title: title, text: _text.text);
    if (mounted) _select(saved);
  }

  Future<void> _edit(Prompt prompt) async {
    final result = await editOwnPrompt(context, prompt);
    if (!mounted) return;
    final repository = ref.read(promptRepositoryProvider);
    switch (result) {
      case null:
        return;
      case PromptEdited(:final title, :final text):
        await repository.update(prompt.id, title: title, text: text);
        if (mounted && _selected.id == prompt.id) {
          _select(
            Prompt(id: prompt.id, title: title.trim(), text: text.trim()),
          );
        }
      case PromptDeleted():
        await repository.delete(prompt.id);
        if (mounted && _selected.id == prompt.id) _select(builtInPrompts.first);
    }
  }

  /// Renders the previews, composes the text and hands it off (§5.1).
  /// [anchor] is the button's rect, for the Mac's share menu. A hand-off
  /// the user cancelled leaves the sheet open.
  Future<void> _send(
    AiTarget target,
    Project project,
    ProjectImage? reference,
    Rect? anchor,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photoIsReference = project.referenceImageId == widget.image.id;
      final withReference = reference != null && _withReference;
      final List<File> images;
      try {
        images = [
          await _preview(widget.image),
          if (withReference) await _preview(reference),
        ];
      } on Object catch (e) {
        debugPrint('Ask AI: preview failed: $e');
        throw const _SendError("Couldn't get the photos ready.");
      }
      if (!mounted) return;
      final text = AiPromptComposer.compose(
        text: _text.text,
        photoIsReference: photoIsReference,
        withReference: withReference,
        startNotes: _withNotes ? project.startNotes : null,
        size: _withSize ? project.size : null,
      );
      final bool started;
      try {
        started = await ref
            .read(aiProviderProvider)
            .send(
              AiRequest(text: text, images: images),
              target: target,
              anchor: anchor,
            );
      } on Object catch (e) {
        debugPrint('Ask AI: hand-off failed: $e');
        throw const _SendError("Couldn't hand this off.");
      }
      if (!mounted) return;
      if (started) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
      }
    } on _SendError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  /// The photo's 2048 px preview (proposal 3), as the photo screen shows
  /// it; kept alive while it renders.
  Future<File> _preview(ProjectImage image) async {
    final provider = previewFileProvider(image);
    final keep = ref.listenManual(provider, (_, _) {});
    try {
      return await ref.read(provider.future);
    } finally {
      keep.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final project = ref.watch(projectProvider(widget.image.projectId)).value;
    final own = ref.watch(ownPromptsProvider).value ?? const <Prompt>[];
    final images =
        ref.watch(projectImagesProvider(widget.image.projectId)).value ??
        const <ProjectImage>[];
    final targets = ref.watch(aiProviderProvider).targets;

    final referenceId = project?.referenceImageId;
    final reference = referenceId == null || referenceId == widget.image.id
        ? null
        : images.where((i) => i.id == referenceId).firstOrNull;
    final notes = project?.startNotes.trim() ?? '';
    final size = project?.size;
    final hasSize = size != null && size is! NoSize;
    final referenceGoes = reference != null && _withReference;
    final ready = project != null && !_busy && _text.text.trim().isNotEmpty;

    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ask AI', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final prompt in builtInPrompts) _tile(prompt),
                      if (own.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 4),
                          child: Text(
                            'My prompts',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        for (final prompt in own) _tile(prompt, editable: true),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('ai-text'),
                        controller: _text,
                        enabled: !_busy,
                        minLines: 3,
                        maxLines: 6,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Prompt',
                        ),
                      ),
                      if (_selected.comparesWithReference && !referenceGoes)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'This prompt compares with the reference.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (_edited && _text.text.trim().isNotEmpty)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: const ValueKey('ai-save-prompt'),
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: const Text('Save as my prompt'),
                            onPressed: _busy ? null : _saveAsMine,
                          ),
                        ),
                      if (reference != null || notes.isNotEmpty || hasSize) ...[
                        const SizedBox(height: 12),
                        Text('Include', style: theme.textTheme.titleSmall),
                        if (reference != null)
                          _include(
                            'reference',
                            'Reference photo',
                            _withReference,
                            (on) => _withReference = on,
                          ),
                        if (notes.isNotEmpty)
                          _include(
                            'notes',
                            'Start notes',
                            _withNotes,
                            (on) => _withNotes = on,
                          ),
                        if (hasSize)
                          _include(
                            'size',
                            'Size (${sizeLabel(size)})',
                            _withSize,
                            (on) => _withSize = on,
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_busy)
                const _Progress()
              else ...[
                if (_error case final error?) _ErrorRow(message: error),
                for (final (i, target) in targets.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Builder(
                    builder: (button) => _sendButton(
                      target,
                      primary: i == 0,
                      onPressed: ready
                          ? () => _send(
                              target,
                              project,
                              reference,
                              _globalRect(button),
                            )
                          : null,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  targets.contains(AiTarget.claude)
                      ? 'Open Claude fills in the prompt: press ⌘V there to '
                            'add the photos. Share… and Open ChatGPT copy the '
                            'prompt.'
                      : 'The prompt is also copied, in case the app leaves '
                            'it out.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static Rect? _globalRect(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
  }

  Widget _tile(Prompt prompt, {bool editable = false}) {
    final selected = prompt.id == _selected.id;
    return ListTile(
      key: ValueKey('ai-prompt-${prompt.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      selected: selected,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(prompt.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: editable
          ? IconButton(
              key: ValueKey('ai-edit-${prompt.id}'),
              tooltip: 'Edit prompt',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _busy ? null : () => _edit(prompt),
            )
          : null,
      onTap: _busy || selected ? null : () => _select(prompt),
    );
  }

  Widget _include(
    String key,
    String label,
    bool value,
    void Function(bool on) set,
  ) => CheckboxListTile(
    key: ValueKey('ai-include-$key'),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(label),
    value: value,
    onChanged: _busy ? null : (on) => setState(() => set(on == true)),
  );

  Widget _sendButton(
    AiTarget target, {
    required bool primary,
    required VoidCallback? onPressed,
  }) {
    final (icon, label) = switch (target) {
      AiTarget.share => (Icons.share_outlined, 'Share…'),
      AiTarget.claude => (Icons.open_in_browser, 'Open Claude'),
      AiTarget.chatGpt => (Icons.open_in_browser, 'Open ChatGPT'),
    };
    final key = ValueKey('ai-send-${target.name}');
    return primary
        ? FilledButton.icon(
            key: key,
            icon: Icon(icon),
            label: Text(label),
            onPressed: onPressed,
          )
        : OutlinedButton.icon(
            key: key,
            icon: Icon(icon),
            label: Text(label),
            onPressed: onPressed,
          );
  }
}

class _SendError implements Exception {
  const _SendError(this.message);

  final String message;
}

class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        LinearProgressIndicator(semanticsLabel: 'Getting the photos ready'),
        SizedBox(height: 12),
        Text('Getting the photos ready…'),
      ],
    ),
  );
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: colors.error)),
          ),
        ],
      ),
    );
  }
}
