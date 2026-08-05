import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/seed/seed_data.dart';

enum NavSection { smartLists, projects, overview, tags }

class NavItem {
  const NavItem({
    required this.id,
    required this.label,
    required this.section,
    required this.icon,
    this.count,
    this.tagColor,
  });

  final String id;
  final String label;
  final NavSection section;
  final IconData icon;
  final int? count;
  final Color? tagColor;

  NavItem withCount(int? count) => NavItem(
        id: id,
        label: label,
        section: section,
        icon: icon,
        count: count,
        tagColor: tagColor,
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

  static List<NavItem> projectsFrom(List<Project> projects, NavCounts counts) {
    return [
      for (final project in projects)
        NavItem(
          id: project.id,
          label: project.name,
          section: NavSection.projects,
          icon: Icons.account_tree_outlined,
          count: counts.byProject[project.id] ?? 0,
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
    List<Tag> tags = const [],
    NavCounts counts = const NavCounts(),
  }) {
    for (final item in [
      ...smartListsWithCounts(counts),
      ...projectsFrom(projects, counts),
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
