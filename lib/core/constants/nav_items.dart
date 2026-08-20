import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/seed/seed_data.dart';
import '../../data/sub_project_gates.dart';

enum NavSection { smartLists, projects, templates, overview, tags }

class NavItem {
  const NavItem({
    required this.id,
    required this.label,
    required this.section,
    required this.icon,
    this.count,
    this.tagColor,
    this.showVaultLock = false,
    this.depth = 0,
    this.isSubProject = false,
    this.isShared = false,
    this.isOwned = true,
  });

  final String id;
  final String label;
  final NavSection section;
  final IconData icon;
  final int? count;
  final Color? tagColor;

  /// Shown when vault is unlocked and this project is vault-protected.
  final bool showVaultLock;

  /// Indent depth for nested sub-projects in the sidebar.
  final int depth;

  /// True when this row is a sub-project nested under a parent.
  final bool isSubProject;

  /// True when the project has team members or is shared with the current user.
  final bool isShared;

  /// False when viewing a project owned by someone else.
  final bool isOwned;

  NavItem withCount(int? count) => NavItem(
        id: id,
        label: label,
        section: section,
        icon: icon,
        count: count,
        tagColor: tagColor,
        showVaultLock: showVaultLock,
        depth: depth,
        isSubProject: isSubProject,
        isShared: isShared,
        isOwned: isOwned,
      );
}

/// Shell navigation structure (counts filled from [NavCounts]).
abstract final class ShellNav {
  static const List<NavItem> smartLists = [
    NavItem(
      id: 'actual',
      label: 'Actual',
      section: NavSection.smartLists,
      icon: Icons.star_rounded,
    ),
    NavItem(
      id: 'today',
      label: 'Today',
      section: NavSection.smartLists,
      icon: Icons.calendar_today_outlined,
    ),
  ];

  static const List<NavItem> overview = [
    NavItem(
      id: 'upcoming',
      label: 'Upcoming',
      section: NavSection.overview,
      icon: Icons.schedule_outlined,
    ),
    NavItem(
      id: 'anytime',
      label: 'Anytime',
      section: NavSection.overview,
      icon: Icons.inbox_outlined,
    ),
    NavItem(
      id: 'delegated',
      label: 'Delegated',
      section: NavSection.overview,
      icon: Icons.person_outline,
    ),
    NavItem(
      id: 'completed',
      label: 'Completed',
      section: NavSection.overview,
      icon: Icons.check_circle_outline,
    ),
  ];

  static List<NavItem> projectsFrom(
    List<Project> projects,
    NavCounts counts, {
    bool showVaultLocks = false,
    String? currentUserId,
    Set<String> sharedProjectIds = const {},
  }) {
    return projectsTreeFrom(
      projects,
      counts,
      showVaultLocks: showVaultLocks,
      currentUserId: currentUserId,
      sharedProjectIds: sharedProjectIds,
    );
  }

  static List<NavItem> projectsTreeFrom(
    List<Project> projects,
    NavCounts counts, {
    bool showVaultLocks = false,
    String? currentUserId,
    Set<String> sharedProjectIds = const {},
  }) {
    return [
      for (final entry in SubProjectGates.projectTree(projects))
        NavItem(
          id: entry.project.id,
          label: entry.project.name,
          section: NavSection.projects,
          icon: Icons.account_tree_outlined,
          count: counts.byProject[entry.project.id] ?? 0,
          showVaultLock: showVaultLocks && entry.project.isHidden,
          depth: entry.depth,
          isSubProject: entry.depth > 0,
          isOwned: entry.project.isOwnedBy(currentUserId),
          isShared: sharedProjectIds.contains(entry.project.id) ||
              !entry.project.isOwnedBy(currentUserId),
        ),
    ];
  }

  static List<NavItem> templatesFrom(
    List<Project> templates,
    NavCounts counts,
  ) {
    return [
      for (final template in templates)
        NavItem(
          id: template.id,
          label: template.name,
          section: NavSection.templates,
          icon: Icons.dashboard_customize_outlined,
          count: counts.byProject[template.id] ?? 0,
        ),
    ];
  }

  static List<NavItem> tagsFrom(List<Tag> tags, NavCounts counts) {
    return [
      for (final tag in tags)
        NavItem(
          id: tag.id,
          label: tag.name,
          section: NavSection.tags,
          icon: Icons.circle,
          count: counts.byTag[tag.id] ?? 0,
          tagColor: Color(tag.colorValue),
        ),
    ];
  }

  static List<NavItem> smartListsWithCounts(NavCounts counts) => [
        for (final item in smartLists) item.withCount(counts.forNavId(item.id)),
      ];

  static List<NavItem> overviewWithCounts(NavCounts counts) => [
        for (final item in overview) item.withCount(counts.forNavId(item.id)),
      ];

  static NavItem findById(
    String id, {
    List<Project> projects = const [],
    List<Project> templates = const [],
    List<Tag> tags = const [],
    NavCounts counts = const NavCounts(),
  }) {
    for (final item in [
      ...smartListsWithCounts(counts),
      ...projectsFrom(projects, counts),
      ...templatesFrom(templates, counts),
      ...overviewWithCounts(counts),
      ...tagsFrom(tags, counts),
    ]) {
      if (item.id == id) return item;
    }

    // Fallback labels for known seed IDs before streams emit.
    if (id == SeedIds.summerVacation) {
      return const NavItem(
        id: SeedIds.summerVacation,
        label: 'Summer Vacation',
        section: NavSection.projects,
        icon: Icons.account_tree_outlined,
      );
    }
    if (id == SeedIds.promoMovie) {
      return const NavItem(
        id: SeedIds.promoMovie,
        label: 'Promo Movie',
        section: NavSection.projects,
        icon: Icons.account_tree_outlined,
      );
    }
    if (id == SeedIds.houseParty) {
      return const NavItem(
        id: SeedIds.houseParty,
        label: 'House Party',
        section: NavSection.projects,
        icon: Icons.account_tree_outlined,
      );
    }

    return smartListsWithCounts(counts).first;
  }

  static Color tagColorFor(String tagId) {
    switch (tagId) {
      case SeedIds.thingsToBuy:
        return AppColors.tagGreen;
      case SeedIds.toDoubleCheck:
        return AppColors.tagRed;
      case SeedIds.paperwork:
        return AppColors.tagBlue;
      case SeedIds.travel:
        return AppColors.tagOrange;
      default:
        return AppColors.tagPurple;
    }
  }
}
