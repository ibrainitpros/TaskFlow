import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../data/providers.dart';
import '../../data/task_filters.dart';
import '../shell/shell_state.dart';
import 'flowchart_pdf_exporter.dart';

Future<void> shareCurrentFlowchart(BuildContext context, WidgetRef ref) async {
  final shell = ref.read(shellProvider);
  final tasks = ref.read(tasksProvider).valueOrNull ?? const [];
  final projects = ref.read(projectsProvider).valueOrNull ?? const [];
  final tags = ref.read(tagsProvider).valueOrNull ?? const [];
  final deps = ref.read(dependenciesProvider).valueOrNull ?? const [];
  final blocked = ref.read(blockedTaskIdsProvider);

  final filtered = TaskFilters.forNav(
    navId: shell.selectedNavId,
    tasks: tasks,
    blockedIds: blocked,
    projectIds: {for (final p in projects) p.id},
    tagIds: {for (final t in tags) t.id},
    showCompleted: shell.showCompleted,
  );

  if (filtered.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No tasks to export in this view')),
      );
    }
    return;
  }

  final title = () {
    for (final project in projects) {
      if (project.id == shell.selectedNavId) return project.name;
    }
    for (final tag in tags) {
      if (tag.id == shell.selectedNavId) return tag.name;
    }
    switch (shell.selectedNavId) {
      case 'actual':
        return 'Actual';
      case 'today':
        return 'Today';
      case 'upcoming':
        return 'Upcoming';
      case 'anytime':
        return 'Anytime';
      case 'delegated':
        return 'Delegated';
      case 'completed':
        return 'Completed';
      default:
        return 'TaskFlow';
    }
  }();

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 14),
              Text('Building PDF…'),
            ],
          ),
        ),
      ),
    ),
  );

  try {
    final bytes = await const FlowchartPdfExporter().build(
      title: title,
      tasks: filtered,
      projects: projects,
      dependencies: deps,
    );
    if (context.mounted) Navigator.of(context).pop();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Share flowchart',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined,
                      color: AppColors.accent),
                  title: const Text('Share PDF'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await _sharePdf(bytes, title);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.print_outlined,
                      color: AppColors.accent),
                  title: const Text('Print / system share'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await Printing.layoutPdf(
                      onLayout: (_) async => bytes,
                      name: 'TaskFlow-$title',
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  } catch (error) {
    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $error')),
      );
    }
  }
}

Future<void> _sharePdf(Uint8List bytes, String title) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(
          bytes,
          mimeType: 'application/pdf',
          name: 'taskflow-${title.toLowerCase().replaceAll(' ', '-')}.pdf',
        ),
      ],
      subject: 'TaskFlow — $title',
      text: 'Flowchart exported from TaskFlow',
    ),
  );
}
