import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

Future<String?> showSaveTemplateDialog(
  BuildContext context, {
  required String defaultName,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _SaveTemplateDialog(defaultName: defaultName),
  );
}

class _SaveTemplateDialog extends StatefulWidget {
  const _SaveTemplateDialog({required this.defaultName});

  final String defaultName;

  @override
  State<_SaveTemplateDialog> createState() => _SaveTemplateDialogState();
}

class _SaveTemplateDialogState extends State<_SaveTemplateDialog> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.defaultName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save as Template'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: 'Template name',
            hintStyle: TextStyle(color: context.colors.textMuted),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter a template name';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
