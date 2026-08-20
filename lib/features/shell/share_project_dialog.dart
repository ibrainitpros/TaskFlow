import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/collaboration_permissions.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../features/auth/auth_providers.dart';

Future<void> showShareProjectDialog(
  BuildContext context, {
  required Project project,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => ShareProjectDialog(project: project),
  );
}

class ShareProjectDialog extends ConsumerStatefulWidget {
  const ShareProjectDialog({super.key, required this.project});

  final Project project;

  @override
  ConsumerState<ShareProjectDialog> createState() => _ShareProjectDialogState();
}

class _ShareProjectDialogState extends ConsumerState<ShareProjectDialog> {
  late final TextEditingController _emailController;
  late CollaborationMode _mode;
  var _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _mode = widget.project.collaborationMode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(teamCloudServiceProvider).refreshProjectTeam(widget.project.id);
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Project get _project {
    final async = ref.read(projectsProvider).asData?.value;
    if (async != null) {
      for (final p in async) {
        if (p.id == widget.project.id) return p;
      }
    }
    return widget.project;
  }

  Future<void> _setMode(CollaborationMode mode) async {
    final userId = ref.read(authUserProvider)?.id;
    final project = _project;
    if (!CollaborationPermissions.canManageSharing(
      project: project,
      currentUserId: userId,
    )) {
      return;
    }
    setState(() {
      _mode = mode;
      _busy = true;
      _statusMessage = null;
    });
    try {
      await ref.read(teamCloudServiceProvider).setCollaborationMode(
            project: project,
            mode: mode,
          );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _statusMessage = 'Enter a valid email address');
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final appUrl = kIsWeb ? Uri.base.origin : 'https://tasksflow-web.web.app';
      final result = await ref.read(teamCloudServiceProvider).invite(
            projectId: widget.project.id,
            email: email,
            appUrl: appUrl,
          );
      _emailController.clear();
      if (mounted) {
        setState(() => _statusMessage = result.message);
      }
      await ref
          .read(teamCloudServiceProvider)
          .refreshProjectTeam(widget.project.id);
    } catch (e) {
      if (mounted) {
        final message = e.toString()
            .replaceFirst('Bad state: ', '')
            .replaceFirst('Exception: ', '');
        setState(() => _statusMessage = message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authUserProvider)?.id;
    final project = _project;
    final isOwner = CollaborationPermissions.canManageSharing(
      project: project,
      currentUserId: userId,
    );
    final membersAsync = ref.watch(projectMembersProvider(project.id));
    final invitesAsync = ref.watch(projectInvitesProvider(project.id));
    final colors = context.colors;

    return AlertDialog(
      title: Text(isOwner ? 'Share project' : 'Project team'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                project.name,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
              const SizedBox(height: 16),
              if (isOwner) ...[
                Text(
                  'Member permissions',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                ...CollaborationMode.values.map((mode) {
                  return RadioListTile<CollaborationMode>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_modeLabel(mode)),
                    subtitle: Text(
                      _modeSubtitle(mode),
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textMuted,
                      ),
                    ),
                    value: mode,
                    groupValue: _mode,
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) _setMode(value);
                          },
                  );
                }),
                const SizedBox(height: 12),
                TextField(
                  controller: _emailController,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    hintText: 'Invite by email',
                    hintStyle: TextStyle(color: colors.textMuted),
                    suffixIcon: IconButton(
                      onPressed: _busy ? null : _invite,
                      icon: const Icon(Icons.send_outlined),
                      tooltip: 'Send invite',
                    ),
                  ),
                  onSubmitted: (_) => _invite(),
                ),
                const SizedBox(height: 16),
              ] else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Permissions: ${_modeLabel(project.collaborationMode)}',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
              Text(
                'Members',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              membersAsync.when(
                data: (members) {
                  if (members.isEmpty) {
                    return Text(
                      isOwner
                          ? 'No members yet. Invite someone by email.'
                          : 'You are collaborating on this project.',
                      style: TextStyle(color: colors.textMuted),
                    );
                  }
                  return Column(
                    children: [
                      for (final m in members)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.person_outline),
                          title: Text(m.label),
                          subtitle: m.email != null ? Text(m.email!) : null,
                          trailing: isOwner
                              ? IconButton(
                                  tooltip: 'Remove',
                                  onPressed: _busy
                                      ? null
                                      : () async {
                                          setState(() => _busy = true);
                                          try {
                                            await ref
                                                .read(teamCloudServiceProvider)
                                                .removeMember(
                                                  project: project,
                                                  memberUserId: m.memberUserId,
                                                );
                                          } finally {
                                            if (mounted) {
                                              setState(() => _busy = false);
                                            }
                                          }
                                        },
                                  icon: const Icon(Icons.close, size: 18),
                                )
                              : null,
                        ),
                    ],
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('$e'),
              ),
              if (isOwner) ...[
                const SizedBox(height: 16),
                Text(
                  'Pending invites',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                invitesAsync.when(
                  data: (invites) {
                    if (invites.isEmpty) {
                      return Text(
                        'No pending invites',
                        style: TextStyle(color: colors.textMuted),
                      );
                    }
                    return Column(
                      children: [
                        for (final inv in invites)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: const Icon(Icons.mail_outline),
                            title: Text(inv.email),
                            trailing: IconButton(
                              tooltip: 'Revoke',
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      setState(() => _busy = true);
                                      try {
                                        await ref
                                            .read(teamCloudServiceProvider)
                                            .revokeInvite(
                                              project: project,
                                              inviteId: inv.id,
                                            );
                                      } finally {
                                        if (mounted) {
                                          setState(() => _busy = false);
                                        }
                                      }
                                    },
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ),
                      ],
                    );
                  },
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('$e'),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _statusMessage!,
                  style: TextStyle(color: colors.textSecondary, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  static String _modeLabel(CollaborationMode mode) {
    switch (mode) {
      case CollaborationMode.viewComplete:
        return 'View + complete';
      case CollaborationMode.assignComplete:
        return 'Assign + complete';
      case CollaborationMode.fullEdit:
        return 'Full edit';
    }
  }

  static String _modeSubtitle(CollaborationMode mode) {
    switch (mode) {
      case CollaborationMode.viewComplete:
        return 'Members can view and complete. You assign delegates.';
      case CollaborationMode.assignComplete:
        return 'Members can assign delegates and complete tasks.';
      case CollaborationMode.fullEdit:
        return 'Members can create, edit, delete, assign, and complete.';
    }
  }
}
