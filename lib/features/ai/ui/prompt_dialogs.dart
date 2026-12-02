import 'package:material_ui/material_ui.dart';

import '../domain/prompt.dart';

/// Asks for a title for Save as my prompt (m4-design §3.1), prefilled with
/// [initial]. The trimmed title, or null if cancelled.
Future<String?> askPromptTitle(
  BuildContext context, {
  required String initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TitleDialog(initial: initial),
);

class _TitleDialog extends StatefulWidget {
  const _TitleDialog({required this.initial});

  final String initial;

  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  late final _title = TextEditingController(text: widget.initial)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isNotEmpty) Navigator.pop(context, title);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save as my prompt'),
    content: TextField(
      key: const ValueKey('ai-prompt-title'),
      controller: _title,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Title'),
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _title.text.trim().isEmpty ? null : _save,
        child: const Text('Save'),
      ),
    ],
  );
}

/// What [editOwnPrompt] ended with.
sealed class PromptEditResult {
  const PromptEditResult();
}

class PromptEdited extends PromptEditResult {
  const PromptEdited(this.title, this.text);

  final String title;
  final String text;
}

class PromptDeleted extends PromptEditResult {
  const PromptDeleted();
}

/// Title and Text of one of the user's own prompts, with Save and Delete
/// (m4-design §3.1). Delete asks first. Null if cancelled.
Future<PromptEditResult?> editOwnPrompt(BuildContext context, Prompt prompt) =>
    showDialog<PromptEditResult>(
      context: context,
      builder: (_) => _EditDialog(prompt: prompt),
    );

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.prompt});

  final Prompt prompt;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _title = TextEditingController(text: widget.prompt.title)
    ..addListener(() => setState(() {}));
  late final _text = TextEditingController(text: widget.prompt.text)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this prompt?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.pop(context, const PromptDeleted());
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = _title.text.trim().isNotEmpty && _text.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Edit prompt'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('ai-edit-title'),
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ai-edit-text'),
                controller: _text,
                minLines: 3,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                  labelText: 'Text',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('ai-edit-delete'),
          onPressed: _delete,
          child: const Text('Delete'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('ai-edit-save'),
          onPressed: valid
              ? () => Navigator.pop(
                  context,
                  PromptEdited(_title.text.trim(), _text.text.trim()),
                )
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
