import '../../data/models/models.dart';
import '../../data/seed/seed_data.dart';

/// Resolves which project a new task should belong to for the current nav.
String preferredProjectId({
  required String navId,
  required List<Project> projects,
}) {
  final match = projects.where((p) => p.id == navId);
  if (match.isNotEmpty) return match.first.id;
  if (projects.isNotEmpty) return projects.first.id;
  return SeedIds.summerVacation;
}
