import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/magic/magic_breakdown_runner.dart';
import '../../core/magic/magic_generating_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/due_date_format.dart';
import '../../data/collaboration_permissions.dart';
import '../../data/due_date_constraints.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/seed/seed_data.dart';
import '../auth/auth_providers.dart';
import '../vault/vault_providers.dart';
import '../vault/vault_visibility.dart';
import '../shell/delete_tag_dialog.dart';
import '../shell/link_sub_project_dialog.dart';
import '../shell/shell_state.dart';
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
  String? _assigneeUserId;
  bool _saving = false;
  Task? _persistedTask;
  List<UserProfile> _teamProfiles = const [];
  bool _teamLoaded = false;

  bool get _isNew => widget.task == null && _persistedTask == null;

  Task? get _editingTask => widget.task ?? _persistedTask;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _persistedTask = task;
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
    _assigneeUserId = task?.assigneeUserId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTeamProfiles());
  }

  Future<void> _loadTeamProfiles() async {
    final projects = ref.read(projectsProvider).value ?? const [];
    Project? project;
    for (final p in projects) {
      if (p.id == _projectId) {
        project = p;
        break;
      }
    }
    if (project == null) {
      if (mounted) {
        setState(() {
          _teamProfiles = const [];
          _teamLoaded = true;
        });
      }
      return;
    }
    final members =
        await ref.read(teamRepositoryProvider).getMembers(project.id);
    if (members.isEmpty && project.isOwnedBy(ref.read(authUserProvider)?.id)) {
      if (mounted) {
        setState(() {
          _teamProfiles = const [];
          _teamLoaded = true;
        });
      }
      return;
    }
    try {
      final profiles = await ref
          .read(teamCloudServiceProvider)
          .teamProfilesForPicker(project);
      if (mounted) {
        setState(() {
          _teamProfiles = profiles;
          _teamLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _teamProfiles = const [];
          _teamLoaded = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _delegateController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  DueDateBounds _dueDateBounds() {
    final tasks = ref.read(tasksProvider).value ?? const [];
    final deps = ref.read(dependenciesProvider).value ?? const [];
    final taskId = widget.task?.id ?? _persistedTask?.id ?? '__new__';
    final parentId = widget.parentTaskId;
    return DueDateConstraints.dueDateBounds(
      taskId: taskId,
      tasks: tasks,
      dependencies: deps,
      extraAncestorIds: parentId == null ? const {} : {parentId},
    );
  }

  String? _dueDateConstraintHint(DueDateBounds bounds) {
    final parts = <String>[];
    final earliestFrom = bounds.earliestFrom;
    if (earliestFrom != null && bounds.earliest != null) {
      final when = DueDateFormat.format(bounds.earliest) ?? 'its due date';
      parts.add('on or after “${earliestFrom.title}” ($when)');
    }
    final latestFrom = bounds.latestFrom;
    if (latestFrom != null && bounds.latest != null) {
      final when = DueDateFormat.format(bounds.latest) ?? 'its due date';
      parts.add('on or before “${latestFrom.title}” ($when)');
    }
    if (parts.isEmpty) return null;
    return 'Must be ${parts.join(' and ')}';
  }

  String _dueDatePickerHelpText(DueDateBounds bounds) {
    final earliestFrom = bounds.earliestFrom;
    final latestFrom = bounds.latestFrom;
    if (earliestFrom != null && latestFrom != null) {
      return 'Between “${earliestFrom.title}” and “${latestFrom.title}”';
    }
    if (earliestFrom != null) {
      return 'Must be on or after “${earliestFrom.title}”';
    }
    if (latestFrom != null) {
      return 'Must be on or before “${latestFrom.title}”';
    }
    return 'Select due date';
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  DateTime _clampDate(DateTime value, DateTime first, DateTime last) {
    if (value.isBefore(first)) return first;
    if (value.isAfter(last)) return last;
    return value;
  }

  Future<Task?> _save({
    bool createDependent = false,
    bool popAfter = true,
  }) async {
    if (_saving) return null;

    final bounds = _dueDateBounds();
    if (bounds.isViolatedBy(_dueAt)) {
      final hint = _dueDateConstraintHint(bounds);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hint ?? 'Due date conflicts with a parent or child task',
          ),
        ),
      );
      return null;
    }

    setState(() => _saving = true);

    final actions = ref.read(taskActionsProvider);
    final repo = ref.read(taskRepositoryProvider);
    final title = _titleController.text.trim().isEmpty
        ? 'New task'
        : _titleController.text.trim();
    final notes = _notesController.text.trim();
    final delegate = _delegateController.text.trim();
    final location = _locationController.text.trim();
    final assigneeUserId = _assigneeUserId;

    try {
      Task saved;
      if (_isNew) {
        saved = await actions.createTask(
          projectId: _projectId,
          title: title,
          notes: notes.isEmpty ? null : notes,
          dueAt: _dueAt,
          delegate: delegate.isEmpty ? null : delegate,
          assigneeUserId: assigneeUserId,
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
        _persistedTask = saved;
      } else {
        final existing = _editingTask!;
        saved = existing.copyWith(
          title: title,
          notes: notes.isEmpty ? null : notes,
          isCompleted: _isCompleted,
          dueAt: _dueAt,
          delegate: delegate.isEmpty ? null : delegate,
          assigneeUserId: assigneeUserId,
          location: location.isEmpty ? null : location,
          colorValue: _colorValue,
          tagIds: _tagIds,
          updatedAt: DateTime.now(),
          clearNotes: notes.isEmpty,
          clearDueAt: _dueAt == null,
          clearDelegate: delegate.isEmpty,
          clearAssigneeUserId: assigneeUserId == null || assigneeUserId.isEmpty,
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
            assigneeUserId: saved.assigneeUserId,
            location: saved.location,
            latitude: saved.latitude,
            longitude: saved.longitude,
            locationNotified: saved.locationNotified,
            colorValue: saved.colorValue,
            positionX: saved.positionX,
            positionY: saved.positionY,
            createdAt: saved.createdAt,
            updatedAt: saved.updatedAt,
            tagIds: saved.tagIds,
            isHidden: saved.isHidden,
            vaultCiphertext: saved.vaultCiphertext,
          );
        }
        await actions.saveTask(saved);
        _persistedTask = saved;
      }

      if (createDependent && mounted) {
        final child = await actions.createDependentTask(parent: saved);
        if (!mounted) return saved;
        Navigator.of(context).pop();
        await showTaskEditor(context, task: child);
        return saved;
      }

      if (popAfter && mounted) Navigator.of(context).pop();
      return saved;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final bounds = _dueDateBounds();
    var firstDate = DateTime(now.year - 1);
    var lastDate = DateTime(now.year + 5);

    if (bounds.earliest != null) {
      final earliestDay = _dateOnly(bounds.earliest!);
      if (earliestDay.isAfter(firstDate)) firstDate = earliestDay;
    }
    if (bounds.latest != null) {
      final latestDay = _dateOnly(bounds.latest!);
      if (latestDay.isBefore(lastDate)) lastDate = latestDay;
    }

    if (firstDate.isAfter(lastDate)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _dueDateConstraintHint(bounds) ??
                'No valid due date fits parent and child constraints',
          ),
        ),
      );
      return;
    }

    final initial = _clampDate(
      _dateOnly(_dueAt ?? now),
      firstDate,
      lastDate,
    );
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: _dueDatePickerHelpText(bounds),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt ?? now),
    );
    if (!mounted) return;
    var selected = time == null
        ? DateTime(date.year, date.month, date.day, 9)
        : DateTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          );
    selected = bounds.clamp(selected);
    setState(() => _dueAt = selected);
  }

  Future<void> _toggleHidden() async {
    final task = _editingTask;
    if (task == null) return;
    final visibility = ref.read(vaultVisibilityProvider);
    if (task.isHidden) {
      await visibility.unhideTask(task);
    } else {
      await _save(popAfter: false);
      final updated = ref.read(taskRepositoryProvider).getById(task.id);
      final latest = await updated;
      if (latest == null || !mounted) return;
      await visibility.hideTask(latest);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final task = _editingTask;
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

  Future<void> _magicBreakdown() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a title before Magic breakdown')),
      );
      return;
    }

    final confirmed = await confirmMagicBreakdown(
      context,
      taskTitle: title,
    );
    if (!confirmed || !mounted) return;

    final saved = await _save(popAfter: false);
    if (!mounted || saved == null) return;
    await runMagicBreakdown(
      context,
      ref,
      saved,
      alreadyConfirmed: true,
    );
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
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final deps = ref.watch(dependenciesProvider).value ?? const [];
    final blocked = ref.watch(blockedTaskIdsProvider);
    final gateTaskIds = ref.watch(gateTaskIdsProvider);
    final subProjectByGate =
        ref.watch(subProjectByGateTaskProvider);
    final vaultRevealed = ref.watch(vaultRevealedProvider);
    final editingId = _editingTask?.id;
    final isGateTask =
        editingId != null && gateTaskIds.contains(editingId);
    final linkedSubProject =
        editingId != null ? subProjectByGate[editingId] : null;
    final isBlocked =
        editingId != null && blocked.contains(editingId);
    final selectedProject =
        projects.where((p) => p.id == _projectId).firstOrNull;
    final currentUserId = ref.watch(authUserProvider)?.id;
    final membersAsync = ref.watch(projectMembersProvider(_projectId));
    final hasTeam = (membersAsync.value?.isNotEmpty ?? false) ||
        (selectedProject != null &&
            !selectedProject.isOwnedBy(currentUserId));
    final canAssign = selectedProject == null
        ? true
        : CollaborationPermissions.canAssign(
            project: selectedProject,
            currentUserId: currentUserId,
          );
    final draftTask = Task(
      id: _editingTask?.id ?? 'draft',
      projectId: _projectId,
      title: _titleController.text,
      isCompleted: _isCompleted,
      assigneeUserId: _assigneeUserId,
      delegate: _delegateController.text.trim().isEmpty
          ? null
          : _delegateController.text.trim(),
      createdAt: _editingTask?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final completionEnabled = selectedProject?.isTemplate != true;
    final canComplete = completionEnabled &&
        !_isNew &&
        (!isBlocked || _isCompleted) &&
        (!isGateTask || _isCompleted) &&
        draftTask.canCompleteBy(currentUserId);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final dueBounds = DueDateConstraints.dueDateBounds(
      taskId: widget.task?.id ?? '__new__',
      tasks: tasks,
      dependencies: deps,
      extraAncestorIds:
          widget.parentTaskId == null ? const {} : {widget.parentTaskId!},
    );
    final dueHint = _dueDateConstraintHint(dueBounds);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: context.colors.background,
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
                        color: context.colors.divider,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (completionEnabled)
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
                      if (isGateTask && !_isCompleted && completionEnabled)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.link,
                            size: 18,
                            color: AppColors.accent,
                          ),
                        ),
                      if (isBlocked && !_isCompleted && completionEnabled)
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
                      Builder(
                        builder: (context) {
                          final taskId = _editingTask?.id;
                          final isGenerating = taskId != null &&
                              ref
                                  .watch(magicGeneratingIdsProvider)
                                  .contains(taskId);
                          if (isGenerating) {
                            return const SizedBox(
                              width: 40,
                              height: 40,
                              child: Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            );
                          }
                          return IconButton(
                            tooltip: 'Magic breakdown',
                            onPressed: _saving ? null : _magicBreakdown,
                            icon: const Icon(Icons.auto_awesome, size: 20),
                            color: AppColors.accent,
                          );
                        },
                      ),
                      if (!_isNew)
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline, size: 20),
                          color: context.colors.textSecondary,
                        ),
                    ],
                  ),
                  TextField(
                    controller: _notesController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Add notes…',
                      filled: true,
                      fillColor: context.colors.canvas,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Highlight',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: context.colors.textSecondary,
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
                                  ? context.colors.background
                                  : AppColors.adaptHighlight(
                                      Color(color),
                                      Theme.of(context).brightness,
                                    ),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _colorValue == color
                                    ? AppColors.accent
                                    : context.colors.divider,
                                width: _colorValue == color ? 2.5 : 1,
                              ),
                            ),
                            child: color == null
                                ? Icon(Icons.block, size: 14, color: context.colors.textMuted)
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
                          color: context.colors.textSecondary,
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
                            backgroundColor: context.colors.canvas,
                            side: BorderSide.none,
                          ),
                        ),
                      ActionChip(
                        label: const Text('New tag'),
                        avatar: const Icon(Icons.add, size: 16),
                        onPressed: _createTag,
                        backgroundColor: context.colors.canvas,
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
                      decoration: InputDecoration(
                        labelText: 'Project',
                        filled: true,
                        fillColor: context.colors.canvas,
                      ),
                      items: [
                        for (final project in projects)
                          DropdownMenuItem(
                            value: project.id,
                            child: Text(project.name),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _projectId = value);
                          _loadTeamProfiles();
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (!_isNew && editingId != null) ...[
                    _SubProjectSection(
                      parentProjectId: _projectId,
                      linkedTaskId: editingId,
                      taskTitle: _titleController.text,
                      linkedSubProject: linkedSubProject,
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
                  if (dueHint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                      child: Text(
                        dueHint,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.colors.textMuted,
                            ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (hasTeam && _teamLoaded)
                    InputDecorator(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.person_outline),
                        hintText: 'Add Delegate',
                        filled: true,
                        fillColor: context.colors.canvas,
                        enabled: canAssign,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          isExpanded: true,
                          value: _teamProfiles.any((p) => p.userId == _assigneeUserId)
                              ? _assigneeUserId
                              : null,
                          hint: const Text('Add Delegate'),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Unassigned'),
                            ),
                            for (final profile in _teamProfiles)
                              DropdownMenuItem<String?>(
                                value: profile.userId,
                                child: Text(profile.label),
                              ),
                          ],
                          onChanged: !canAssign
                              ? null
                              : (value) {
                                  setState(() {
                                    _assigneeUserId = value;
                                    if (value == null) {
                                      _delegateController.clear();
                                    } else {
                                      final match = _teamProfiles
                                          .where((p) => p.userId == value)
                                          .firstOrNull;
                                      _delegateController.text =
                                          match?.label ?? '';
                                    }
                                  });
                                },
                        ),
                      ),
                    )
                  else
                    TextField(
                      controller: _delegateController,
                      enabled: canAssign,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.person_outline),
                        hintText: 'Add Delegate',
                        filled: true,
                        fillColor: context.colors.canvas,
                      ),
                      onChanged: (_) {
                        if (_assigneeUserId != null) {
                          setState(() => _assigneeUserId = null);
                        }
                      },
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _locationController,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.place_outlined),
                      hintText: 'Add Location',
                      helperText: 'Used for nearby reminders when coordinates resolve',
                      filled: true,
                      fillColor: context.colors.canvas,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (!_isNew && vaultRevealed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _toggleHidden,
                        icon: Icon(
                          _editingTask?.isHidden == true
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        label: Text(
                          _editingTask?.isHidden == true
                              ? 'Unhide task'
                              : 'Hide task',
                        ),
                      ),
                    ),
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
                  if (isGateTask && !_isCompleted)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'This task completes automatically when its sub-project is fully done',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.colors.textMuted,
                            ),
                      ),
                    )
                  else if (isBlocked && !_isCompleted)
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
                              color: context.colors.textMuted,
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

class _SubProjectSection extends ConsumerWidget {
  const _SubProjectSection({
    required this.parentProjectId,
    required this.linkedTaskId,
    required this.taskTitle,
    required this.linkedSubProject,
  });

  final String parentProjectId;
  final String linkedTaskId;
  final String taskTitle;
  final Project? linkedSubProject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final roleLabel = linkedSubProject?.linkRole == SubProjectLinkRole.childGate
        ? 'Child gate'
        : 'Parent gate';

    return Material(
      color: colors.canvas,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sub-project',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            if (linkedSubProject != null) ...[
              Row(
                children: [
                  const Icon(Icons.subdirectory_arrow_right, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      linkedSubProject!.name,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  Text(
                    roleLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      ref
                          .read(shellProvider.notifier)
                          .selectNav(linkedSubProject!.id);
                      Navigator.pop(context);
                    },
                    child: const Text('Open sub-project'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await ref
                          .read(projectActionsProvider)
                          .unlinkSubProject(linkedSubProject!.id);
                    },
                    child: const Text('Unlink'),
                  ),
                ],
              ),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await showLinkSubProjectDialog(
                        context,
                        mode: SubProjectDialogMode.create,
                        parentProjectId: parentProjectId,
                        linkedTaskId: linkedTaskId,
                        defaultName: taskTitle.trim().isEmpty
                            ? 'Sub-project'
                            : taskTitle.trim(),
                      );
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Create'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await showLinkSubProjectDialog(
                        context,
                        mode: SubProjectDialogMode.link,
                        parentProjectId: parentProjectId,
                        linkedTaskId: linkedTaskId,
                        defaultName: taskTitle.trim().isEmpty
                            ? 'Sub-project'
                            : taskTitle.trim(),
                      );
                    },
                    icon: const Icon(Icons.link, size: 18),
                    label: const Text('Link existing'),
                  ),
                ],
              ),
          ],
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
      color: context.colors.canvas,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: context.colors.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.colors.textPrimary,
                      ),
                ),
              ),
              if (onClear != null)
                IconButton(
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 18),
                  color: context.colors.textMuted,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
