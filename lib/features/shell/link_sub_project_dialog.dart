import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/project_repository.dart';

enum SubProjectDialogMode { create, link }

Future<Project?> showLinkSubProjectDialog(
  BuildContext context, {
  required SubProjectDialogMode mode,
  required String parentProjectId,
  required String linkedTaskId,
  String defaultName = 'Sub-project',
  SubProjectLinkRole initialRole = SubProjectLinkRole.parentGate,
}) {
  return showDialog<Project>(
    context: context,
    builder: (context) => _LinkSubProjectDialog(
      mode: mode,
      parentProjectId: parentProjectId,
      linkedTaskId: linkedTaskId,
      defaultName: defaultName,
      initialRole: initialRole,
    ),
  );
}

class _LinkSubProjectDialog extends ConsumerStatefulWidget {
  const _LinkSubProjectDialog({
    required this.mode,
    required this.parentProjectId,
    required this.linkedTaskId,
    required this.defaultName,
    required this.initialRole,
  });

  final SubProjectDialogMode mode;
  final String parentProjectId;
  final String linkedTaskId;
  final String defaultName;
  final SubProjectLinkRole initialRole;

  @override
  ConsumerState<_LinkSubProjectDialog> createState() =>
      _LinkSubProjectDialogState();
}

class _LinkSubProjectDialogState extends ConsumerState<_LinkSubProjectDialog> {
  late final TextEditingController _nameController;
  late SubProjectLinkRole _role;
  String? _selectedProjectId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.defaultName);
    _role = widget.initialRole;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  List<Project> _eligibleProjects(List<Project> all) {
    final descendants = _collectDescendants(all, widget.parentProjectId);
    return all
        .where(
          (p) =>
              !p.isTemplate &&
              p.id != widget.parentProjectId &&
              !descendants.contains(p.id) &&
              (!p.isGateLinked || p.linkedTaskId == widget.linkedTaskId),
        )
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Set<String> _collectDescendants(List<Project> all, String rootId) {
    final children = <String>{};
    var frontier = {rootId};
    while (frontier.isNotEmpty) {
      final next = <String>{};
      for (final project in all) {
        final parentId = project.parentProjectId;
        if (parentId != null && frontier.contains(parentId)) {
          if (children.add(project.id)) {
            next.add(project.id);
          }
        }
      }
      frontier = next;
    }
    return children;
  }

  String _messageForResult(SubProjectLinkResult result) {
    return switch (result) {
      SubProjectLinkResult.success => '',
      SubProjectLinkResult.taskNotFound => 'Gate task not found',
      SubProjectLinkResult.projectNotFound => 'Project not found',
      SubProjectLinkResult.taskWrongProject =>
        'Task must belong to the parent project',
      SubProjectLinkResult.templateNotAllowed =>
        'Templates cannot be sub-projects',
      SubProjectLinkResult.cycleDetected =>
        'That would create a circular project hierarchy',
      SubProjectLinkResult.gateTaskAlreadyLinked =>
        'This task already has a linked sub-project',
      SubProjectLinkResult.subProjectAlreadyLinked =>
        'That project is already linked to another task',
    };
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final actions = ref.read(projectActionsProvider);
    try {
      if (widget.mode == SubProjectDialogMode.create) {
        final result = await actions.createSubProject(
          parentProjectId: widget.parentProjectId,
          linkedTaskId: widget.linkedTaskId,
          role: _role,
          name: _nameController.text,
        );
        if (!mounted) return;
        if (result.project != null) {
          Navigator.pop(context, result.project);
          return;
        }
        setState(() {
          _error = _messageForResult(result.result);
          _saving = false;
        });
        return;
      }

      final subProjectId = _selectedProjectId;
      if (subProjectId == null) {
        setState(() {
          _error = 'Choose a project to link';
          _saving = false;
        });
        return;
      }

      final linkResult = await actions.linkSubProject(
        subProjectId: subProjectId,
        parentProjectId: widget.parentProjectId,
        linkedTaskId: widget.linkedTaskId,
        role: _role,
      );
      if (!mounted) return;
      if (linkResult == SubProjectLinkResult.success) {
        final project =
            await ref.read(projectRepositoryProvider).getById(subProjectId);
        if (mounted && project != null) Navigator.pop(context, project);
        return;
      }
      setState(() {
        _error = _messageForResult(linkResult);
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(projectsProvider).value ?? const [];
    final eligible = _eligibleProjects(projects);

    return AlertDialog(
      title: Text(
        widget.mode == SubProjectDialogMode.create
            ? 'Create sub-project'
            : 'Link sub-project',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Link role',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            SegmentedButton<SubProjectLinkRole>(
              segments: const [
                ButtonSegment(
                  value: SubProjectLinkRole.parentGate,
                  label: Text('Parent gate'),
                  tooltip:
                      'Sub-project starts when this task is active; completes when sub-project is done',
                ),
                ButtonSegment(
                  value: SubProjectLinkRole.childGate,
                  label: Text('Child gate'),
                  tooltip:
                      'Sub-project runs in parallel; this task completes when sub-project is done',
                ),
              ],
              selected: {_role},
              onSelectionChanged: (selection) {
                setState(() => _role = selection.first);
              },
            ),
            const SizedBox(height: 16),
            if (widget.mode == SubProjectDialogMode.create)
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Sub-project name',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
              )
            else ...[
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _selectedProjectId != null &&
                        eligible.any((p) => p.id == _selectedProjectId)
                    ? _selectedProjectId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Existing project',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final project in eligible)
                    DropdownMenuItem(
                      value: project.id,
                      child: Text(project.name),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _selectedProjectId = value),
              ),
              if (eligible.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'No eligible projects. Create a new sub-project instead.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.colors.textSecondary,
                        ),
                  ),
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.tagRed,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  widget.mode == SubProjectDialogMode.create ? 'Create' : 'Link',
                ),
        ),
      ],
    );
  }
}
