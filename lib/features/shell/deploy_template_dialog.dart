import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

Future<String?> showDeployTemplateDialog(
  BuildContext context, {
  required String defaultName,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _DeployTemplateDialog(defaultName: defaultName),
  );
}

class _DeployTemplateDialog extends StatefulWidget {
  const _DeployTemplateDialog({required this.defaultName});

  final String defaultName;

  @override
  State<_DeployTemplateDialog> createState() => _DeployTemplateDialogState();
}

class _DeployTemplateDialogState extends State<_DeployTemplateDialog> {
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
      title: const Text('Deploy as Project'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: 'Project name',
            hintStyle: TextStyle(color: context.colors.textMuted),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter a project name';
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
          child: const Text('Deploy'),
        ),
      ],
    );
  }
}
