import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';

/// Palette used when creating or editing a tag.
const List<int> kTagColorChoices = [
  0xFF34C759, // AppColors.tagGreen
  0xFFFF3B30, // AppColors.tagRed
  0xFF007AFF, // AppColors.tagBlue
  0xFFFF9500, // AppColors.tagOrange
  0xFFAF52DE, // AppColors.tagPurple
];

class TagEditorResult {
  const TagEditorResult.save({
    required this.name,
    required this.colorValue,
  }) : delete = false;

  const TagEditorResult.delete()
      : name = '',
        colorValue = 0,
        delete = true;

  final String name;
  final int colorValue;
  final bool delete;
}

Future<TagEditorResult?> showCreateTagDialog(BuildContext context) {
  return showDialog<TagEditorResult>(
    context: context,
    builder: (context) => const _TagEditorDialog(),
  );
}

Future<TagEditorResult?> showEditTagDialog(
  BuildContext context, {
  required Tag tag,
}) {
  return showDialog<TagEditorResult>(
    context: context,
    builder: (context) => _TagEditorDialog(tag: tag),
  );
}

class _TagEditorDialog extends StatefulWidget {
  const _TagEditorDialog({this.tag});

  final Tag? tag;

  @override
  State<_TagEditorDialog> createState() => _TagEditorDialogState();
}

class _TagEditorDialogState extends State<_TagEditorDialog> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();
  late int _colorValue;

  bool get _isNew => widget.tag == null;

  @override
  void initState() {
    super.initState();
    final tag = widget.tag;
    _controller = TextEditingController(text: tag?.name ?? '');
    final existing = tag?.colorValue;
    _colorValue = existing ?? kTagColorChoices.first;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      TagEditorResult.save(
        name: _controller.text.trim(),
        colorValue: _colorValue,
      ),
    );
  }

  void _requestDelete() {
    Navigator.of(context).pop(const TagEditorResult.delete());
  }

  @override
  Widget build(BuildContext context) {
    final colors = <int>{
      ...kTagColorChoices,
      if (widget.tag != null) widget.tag!.colorValue,
    }.toList();

    final themeColors = context.colors;
    return AlertDialog(
      title: Text(_isNew ? 'New Tag' : 'Edit Tag'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'Tag name',
                hintStyle: TextStyle(color: themeColors.textMuted),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a tag name';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Color',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: themeColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final color in colors)
                  GestureDetector(
                    onTap: () => setState(() => _colorValue = color),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color(color),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorValue == color
                              ? themeColors.textPrimary
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (!_isNew)
          TextButton(
            onPressed: _requestDelete,
            style: TextButton.styleFrom(foregroundColor: AppColors.tagRed),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(_isNew ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
