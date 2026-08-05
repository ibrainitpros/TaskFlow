import '../../core/theme/app_colors.dart';
import '../database/app_database.dart';
import '../models/models.dart';
import '../repositories/project_repository.dart';
import '../repositories/tag_repository.dart';
import '../repositories/task_repository.dart';

/// Stable IDs used by seed data and later UI steps.
abstract final class SeedIds {
  static const summerVacation = 'summer-vacation';
  static const promoMovie = 'promo-movie';
  static const houseParty = 'house-party';

  static const thingsToBuy = 'things-to-buy';
  static const toDoubleCheck = 'to-double-check';
  static const paperwork = 'paperwork';
  static const travel = 'travel';
}

/// Seeds demo projects/tasks once when the DB is empty.
class SeedData {
  SeedData(AppDatabase db)
      : _projects = ProjectRepository(db),
        _tags = TagRepository(db),
        _tasks = TaskRepository(db);

  final ProjectRepository _projects;
  final TagRepository _tags;
  final TaskRepository _tasks;

  Future<void> ensureSeeded() async {
    final existing = await _projects.getAll();
    if (existing.isNotEmpty) return;
    await seed();
  }

  Future<void> seed() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12, 30);
    final tomorrow = today.add(const Duration(days: 1)).copyWith(hour: 10);
    final nextWeek = today.add(const Duration(days: 7));

    await _projects.upsert(
      Project(
        id: SeedIds.summerVacation,
        name: 'Summer Vacation',
        sortOrder: 0,
        createdAt: now,
      ),
    );
    await _projects.upsert(
      Project(
        id: SeedIds.promoMovie,
        name: 'Promo Movie',
        sortOrder: 1,
        createdAt: now,
      ),
    );
    await _projects.upsert(
      Project(
        id: SeedIds.houseParty,
        name: 'House Party',
        sortOrder: 2,
        createdAt: now,
      ),
    );

    await _tags.upsert(
      Tag(
        id: SeedIds.thingsToBuy,
        name: 'Things to buy',
        colorValue: AppColors.tagGreen.toARGB32(),
        sortOrder: 0,
      ),
    );
    await _tags.upsert(
      Tag(
        id: SeedIds.toDoubleCheck,
        name: 'To double check',
        colorValue: AppColors.tagRed.toARGB32(),
        sortOrder: 1,
      ),
    );
    await _tags.upsert(
      Tag(
        id: SeedIds.paperwork,
        name: 'Paperwork',
        colorValue: AppColors.tagBlue.toARGB32(),
        sortOrder: 2,
      ),
    );
    await _tags.upsert(
      Tag(
        id: SeedIds.travel,
        name: 'Travel',
        colorValue: AppColors.tagOrange.toARGB32(),
        sortOrder: 3,
      ),
    );

    Future<void> task({
      required String id,
      required String projectId,
      required String title,
      String? notes,
      bool completed = false,
      DateTime? dueAt,
      String? delegate,
      String? location,
      double? latitude,
      double? longitude,
      int? color,
      double x = 0,
      double y = 0,
      List<String> tags = const [],
    }) {
      return _tasks.upsert(
        Task(
          id: id,
          projectId: projectId,
          title: title,
          notes: notes,
          isCompleted: completed,
          dueAt: dueAt,
          delegate: delegate,
          location: location,
          latitude: latitude,
          longitude: longitude,
          colorValue: color,
          positionX: x,
          positionY: y,
          createdAt: now,
          updatedAt: now,
          tagIds: tags,
        ),
      );
    }

    // --- Summer Vacation flowchart sample ---
    await task(
      id: 'sv-take-vacation',
      projectId: SeedIds.summerVacation,
      title: 'Take a vacation',
      x: 280,
      y: 40,
    );
    await task(
      id: 'sv-book-flights',
      projectId: SeedIds.summerVacation,
      title: 'Book flights',
      dueAt: nextWeek,
      color: AppColors.pastelBlue.toARGB32(),
      tags: [SeedIds.paperwork, SeedIds.travel],
      x: 80,
      y: 160,
    );
    await task(
      id: 'sv-laptop-charger',
      projectId: SeedIds.summerVacation,
      title: 'Laptop charger',
      tags: [SeedIds.thingsToBuy],
      color: AppColors.pastelGreen.toARGB32(),
      x: 280,
      y: 160,
    );
    await task(
      id: 'sv-travel-adapter',
      projectId: SeedIds.summerVacation,
      title: 'Travel adapter',
      notes: 'Not sure if we need one or multiple',
      location: 'Local Store',
      latitude: 37.7749,
      longitude: -122.4194,
      tags: [SeedIds.thingsToBuy, SeedIds.travel],
      color: AppColors.pastelGreen.toARGB32(),
      x: 280,
      y: 280,
    );
    await task(
      id: 'sv-large-bag',
      projectId: SeedIds.summerVacation,
      title: 'Get a large travel bag',
      tags: [SeedIds.thingsToBuy],
      x: 480,
      y: 160,
    );
    await task(
      id: 'sv-fleece',
      projectId: SeedIds.summerVacation,
      title: 'Fleece jacket',
      tags: [SeedIds.thingsToBuy],
      x: 420,
      y: 280,
    );
    await task(
      id: 'sv-backpack',
      projectId: SeedIds.summerVacation,
      title: 'Travel backpack',
      tags: [SeedIds.thingsToBuy],
      x: 560,
      y: 280,
    );
    await task(
      id: 'sv-airbnb',
      projectId: SeedIds.summerVacation,
      title: 'Lookup apartments on Airbnb',
      dueAt: tomorrow,
      color: AppColors.pastelYellow.toARGB32(),
      tags: [SeedIds.toDoubleCheck],
      x: 80,
      y: 280,
    );
    await task(
      id: 'sv-parking-underground',
      projectId: SeedIds.summerVacation,
      title: 'Find out about underground parking',
      tags: [SeedIds.toDoubleCheck],
      x: 80,
      y: 400,
    );
    await task(
      id: 'sv-parking-nearby',
      projectId: SeedIds.summerVacation,
      title: 'Find out about a parking space nearby',
      x: 280,
      y: 400,
    );
    await task(
      id: 'sv-parking-arrangements',
      projectId: SeedIds.summerVacation,
      title: 'Make parking arrangements',
      x: 180,
      y: 520,
    );
    await task(
      id: 'sv-gps',
      projectId: SeedIds.summerVacation,
      title: 'Rent a GPS navigator',
      notes: 'Maybe consider an iPhone app instead',
      tags: [SeedIds.thingsToBuy],
      x: 420,
      y: 400,
    );

    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-1',
        fromTaskId: 'sv-take-vacation',
        toTaskId: 'sv-book-flights',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-2',
        fromTaskId: 'sv-take-vacation',
        toTaskId: 'sv-laptop-charger',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-3',
        fromTaskId: 'sv-take-vacation',
        toTaskId: 'sv-large-bag',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-4',
        fromTaskId: 'sv-laptop-charger',
        toTaskId: 'sv-travel-adapter',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-5',
        fromTaskId: 'sv-large-bag',
        toTaskId: 'sv-fleece',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-6',
        fromTaskId: 'sv-large-bag',
        toTaskId: 'sv-backpack',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-7',
        fromTaskId: 'sv-parking-underground',
        toTaskId: 'sv-parking-arrangements',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-sv-8',
        fromTaskId: 'sv-parking-nearby',
        toTaskId: 'sv-parking-arrangements',
      ),
    );

    // --- Promo Movie ---
    await task(
      id: 'pm-script',
      projectId: SeedIds.promoMovie,
      title: 'Write several versions of the script',
      completed: true,
      x: 200,
      y: 40,
    );
    await task(
      id: 'pm-casting',
      projectId: SeedIds.promoMovie,
      title: 'Schedule casting session',
      dueAt: today,
      x: 200,
      y: 160,
    );
    await task(
      id: 'pm-backgrounds',
      projectId: SeedIds.promoMovie,
      title: 'Shoot the backgrounds',
      color: AppColors.pastelOrange.toARGB32(),
      tags: [SeedIds.toDoubleCheck],
      x: 200,
      y: 280,
    );
    await task(
      id: 'pm-pavilion',
      projectId: SeedIds.promoMovie,
      title: 'Book a pavilion',
      tags: [SeedIds.paperwork],
      x: 40,
      y: 280,
    );
    await task(
      id: 'pm-script-doctor',
      projectId: SeedIds.promoMovie,
      title: 'Script doctoring',
      delegate: 'Alex',
      x: 360,
      y: 160,
    );
    await task(
      id: 'pm-edit',
      projectId: SeedIds.promoMovie,
      title: 'Rough cut edit',
      dueAt: nextWeek,
      x: 200,
      y: 400,
    );

    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-pm-1',
        fromTaskId: 'pm-script',
        toTaskId: 'pm-casting',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-pm-2',
        fromTaskId: 'pm-casting',
        toTaskId: 'pm-backgrounds',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-pm-3',
        fromTaskId: 'pm-pavilion',
        toTaskId: 'pm-backgrounds',
      ),
    );
    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-pm-4',
        fromTaskId: 'pm-backgrounds',
        toTaskId: 'pm-edit',
      ),
    );

    // --- House Party ---
    await task(
      id: 'hp-guest-list',
      projectId: SeedIds.houseParty,
      title: 'Finalize guest list',
      dueAt: tomorrow,
      tags: [SeedIds.toDoubleCheck],
      x: 160,
      y: 80,
    );
    await task(
      id: 'hp-groceries',
      projectId: SeedIds.houseParty,
      title: 'Buy snacks and drinks',
      location: 'Grocery Store',
      latitude: 37.7849,
      longitude: -122.4094,
      tags: [SeedIds.thingsToBuy],
      color: AppColors.pastelGreen.toARGB32(),
      x: 160,
      y: 200,
    );
    await task(
      id: 'hp-playlist',
      projectId: SeedIds.houseParty,
      title: 'Build playlist',
      delegate: 'Sam',
      x: 320,
      y: 200,
    );
    await task(
      id: 'hp-cleanup',
      projectId: SeedIds.houseParty,
      title: 'Clean living room',
      completed: true,
      x: 40,
      y: 200,
    );

    await _tasks.upsertDependency(
      const TaskDependency(
        id: 'dep-hp-1',
        fromTaskId: 'hp-guest-list',
        toTaskId: 'hp-groceries',
      ),
    );
  }
}
