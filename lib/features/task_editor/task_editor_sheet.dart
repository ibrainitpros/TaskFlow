import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/due_date_format.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/seed/seed_data.dart';
import '../shell/delete_tag_dialog.dart';
import '../shell/tag_editor_dialog.dart';

Future<void> showTaskEditor(
  BuildContext context, {
  Task? task,
  String? preferredProjectId,
  String? parentTaskId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return TaskEditorSheet(
        task: task,
        preferredProjectId: preferredProjectId,
        parentTaskId: parentTaskId,
      );
    },
  );
}

class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({
    super.key,
    this.task,
    this.preferredProjectId,
    this.parentTaskId,
  });

  final Task? task;
  final String? preferredProjectId;
  final String? parentTaskId;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  static const _highlightChoices = <int?>[
    null,
    0xFFD8F0D8, // green
    0xFFD6E8F8, // blue
    0xFFF5D6D6, // red
    0xFFF5F0D0, // yellow
    0xFFF5E0D0, // orange
  ];

  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late final TextEditingController _delegateController;
  late final TextEditingController _locationController;

  late String _projectId;
  late bool _isCompleted;
  late int? _colorValue;
  late List<String> _tagIds;
  DateTime? _dueAt;
  bool _saving = false;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _notesController = TextEditingController(text: task?.notes ?? '');
    _delegateController = TextEditingController(text: task?.delegate ?? '');
    _locationController = TextEditingController(text: task?.location ?? '');
    _projectId = task?.projectId ??
        widget.preferredProjectId ??
        SeedIds.summerVacation;
    _isCompleted = task?.isCompleted ?? false;
    _colorValue = task?.colorValue;
    _tagIds = List<String>.from(task?.tagIds ?? const []);
    _dueAt = task?.dueAt;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _delegateController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _save({bool createDependent = false}) async {
    if (_saving) return;
    setState(() => _saving = true);

    final actions = ref.read(taskActionsProvider);
    final repo = ref.read(taskRepositoryProvider);
    final title = _titleController.text.trim().isEmpty
        ? 'New task'
        : _titleController.text.trim();
    final notes = _notesController.text.trim();
    final delegate = _delegateController.text.trim();
    final location = _locationController.text.trim();

    try {
      Task saved;
      if (_isNew) {
        saved = await actions.createTask(
          projectId: _projectId,
          title: title,
          notes: notes.isEmpty ? null : notes,
          dueAt: _dueAt,
          delegate: delegate.isEmpty ? null : delegate,
          location: location.isEmpty ? null : location,
          colorValue: _colorValue,
          tagIds: _tagIds,
        );
        final parentId = widget.parentTaskId;
        if (parentId != null) {
          await repo.upsertDependency(
            TaskDependency(
              id: 'dep-${const Uuid().v4()}',
              fromTaskId: parentId,
              toTaskId: saved.id,
            ),
          );
        }
      } else {
        final existing = widget.task!;
        saved = existing.copyWith(
          title: title,
          notes: notes.isEmpty ? null : notes,
          isCompleted: _isCompleted,
          dueAt: _dueAt,
          delegate: delegate.isEmpty ? null : delegate,
          location: location.isEmpty ? null : location,
          colorValue: _colorValue,
          tagIds: _tagIds,
          updatedAt: DateTime.now(),
          clearNotes: notes.isEmpty,
          clearDueAt: _dueAt == null,
          clearDelegate: delegate.isEmpty,
          clearLocation: location.isEmpty,
          clearColor: _colorValue == null,
        );
        if (_projectId != existing.projectId) {
          saved = Task(
            id: saved.id,
            projectId: _projectId,
            title: saved.title,
            notes: saved.notes,
            isCompleted: saved.isCompleted,
            dueAt: saved.dueAt,
            delegate: saved.delegate,
            location: saved.location,
            colorValue: saved.colorValue,
            positionX: saved.positionX,
            positionY: saved.positionY,
            createdAt: saved.createdAt,
            updatedAt: saved.updatedAt,
            tagIds: saved.tagIds,
          );
        }
        await actions.saveTask(saved);
      }

      if (createDependent && mounted) {
        final child = await actions.createDependentTask(parent: saved);
        if (!mounted) return;
        Navigator.of(context).pop();
        await showTaskEditor(context, task: child);
        return;
      }

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final initial = _dueAt ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;
    setState(() {
      if (time == null) {
        _dueAt = DateTime(date.year, date.month, date.day, 9);
      } else {
        _dueAt = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        );
      }
    });
  }

  Future<void> _delete() async {
    final task = widget.task;
    if (task == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('“${task.title}” will be removed permanently.'),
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
    if (confirmed != true || !mounted) return;
    await ref.read(taskActionsProvider).deleteTask(task.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _createTag() async {
    final result = await showCreateTagDialog(context);
    if (result == null || result.delete || !mounted) return;
    final tag = await ref.read(tagActionsProvider).createTag(
          name: result.name,
          colorValue: result.colorValue,
        );
    if (!mounted) return;
    setState(() {
      if (!_tagIds.contains(tag.id)) {
        _tagIds = [..._tagIds, tag.id];
      }
    });
  }

  Future<void> _editTag(Tag tag) async {
    final result = await showEditTagDialog(context, tag: tag);
    if (result == null || !mounted) return;

    if (result.delete) {
      final counts = ref.read(navCountsProvider).value;
      final taskCount = counts?.byTag[tag.id] ?? 0;
      final confirmed = await confirmDeleteTag(
        context,
        tagName: tag.name,
        taskCount: taskCount,
      );
      if (!confirmed || !mounted) return;
      await ref.read(tagActionsProvider).deleteTag(tag.id);
      if (!mounted) return;
      setState(() {
        _tagIds = _tagIds.where((id) => id != tag.id).toList();
      });
      return;
    }

    await ref.read(tagActionsProvider).updateTag(
          Tag(
            id: tag.id,
            name: result.name,
            colorValue: result.colorValue,
            sortOrder: tag.sortOrder,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(projectsProvider).value ?? const [];
    final tags = ref.watch(tagsProvider).value ?? const [];
    final blocked = ref.watch(blockedTaskIdsProvider);
    final isBlocked =
        widget.task != null && blocked.contains(widget.task!.id);
    final canComplete = !_isNew && (!isBlocked || _isCompleted);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: AppColors.background,
          elevation: 8,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.9,
              maxWidth: 520,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Checkbox(
                        value: _isCompleted,
                        onChanged: canComplete
                            ? (value) {
                                if (value != null) {
                                  setState(() => _isCompleted = value);
                                }
                              }
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        activeColor: AppColors.accent,
                      ),
                      if (isBlocked && !_isCompleted)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: AppColors.tagOrange,
                          ),
                        ),
                      Expanded(
                        child: TextField(
                          controller: _titleController,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                          decoration: const InputDecoration(
                            hintText: 'Task title',
                            border: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                          ),
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ),
                      if (!_isNew)
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline, size: 20),
                          color: AppColors.textSecondary,
                        ),
                    ],
                  ),
                  TextField(
                    controller: _notesController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Add notes…',
                      filled: true,
                      fillColor: AppColors.canvas,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Highlight',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final color in _highlightChoices) ...[
                        GestureDetector(
                          onTap: () => setState(() => _colorValue = color),
                          child: Container(
                            width: 28,
                            height: 28,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: color == null
                                  ? AppColors.background
                                  : Color(color),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _colorValue == color
                                    ? AppColors.accent
                                    : AppColors.divider,
                                width: _colorValue == color ? 2.5 : 1,
                              ),
                            ),
                            child: color == null
                                ? const Icon(Icons.block, size: 14, color: AppColors.textMuted)
                                : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Tags',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in tags)
                        GestureDetector(
                          onLongPress: () => _editTag(tag),
                          child: FilterChip(
                            label: Text(tag.name),
                            selected: _tagIds.contains(tag.id),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _tagIds = [..._tagIds, tag.id];
                                } else {
                                  _tagIds =
                                      _tagIds.where((id) => id != tag.id).toList();
                                }
                              });
                            },
                            avatar: CircleAvatar(
                              backgroundColor: Color(tag.colorValue),
                              radius: 6,
                            ),
                            selectedColor:
                                Color(tag.colorValue).withValues(alpha: 0.25),
                            checkmarkColor: Color(tag.colorValue),
                            backgroundColor: AppColors.canvas,
                            side: BorderSide.none,
                          ),
                        ),
                      ActionChip(
                        label: const Text('New tag'),
                        avatar: const Icon(Icons.add, size: 16),
                        onPressed: _createTag,
                        backgroundColor: AppColors.canvas,
                        side: BorderSide.none,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (projects.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      // ignore: deprecated_member_use
                      value: projects.any((p) => p.id == _projectId)
                          ? _projectId
                          : projects.first.id,
                      decoration: const InputDecoration(
                        labelText: 'Project',
                        filled: true,
                        fillColor: AppColors.canvas,
                      ),
                      items: [
                        for (final project in projects)
                          DropdownMenuItem(
                            value: project.id,
                            child: Text(project.name),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _projectId = value);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  _MetaTile(
                    icon: Icons.event_outlined,
                    label: _dueAt == null
                        ? 'Add Due Date'
                        : DueDateFormat.format(_dueAt!) ?? 'Due date',
                    onTap: _pickDueDate,
                    onClear: _dueAt == null
                        ? null
                        : () => setState(() => _dueAt = null),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _delegateController,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.person_outline),
                      hintText: 'Add Delegate',
                      filled: true,
                      fillColor: AppColors.canvas,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _locationController,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.place_outlined),
                      hintText: 'Add Location',
                      helperText: 'Used for nearby reminders when coordinates resolve',
                      filled: true,
                      fillColor: AppColors.canvas,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving ? null : () => _save(),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(_isNew ? 'Create task' : 'Save'),
                        ),
                      ),
                      if (!_isNew) ...[
                        const SizedBox(width: 12),
                        Material(
                          color: AppColors.accent,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _saving
                                ? null
                                : () => _save(createDependent: true),
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(Icons.add, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (isBlocked && !_isCompleted)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Complete all prerequisite tasks before marking this done',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.tagOrange,
                            ),
                      ),
                    ),
                  if (!_isNew && !isBlocked)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Tap + to create a dependent follow-up task',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaTile extends StatelessWidget {
  const _MetaTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                ),
              ),
              if (onClear != null)
                IconButton(
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 18),
                  color: AppColors.textMuted,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
