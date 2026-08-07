import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';

class TagRepository {
  TagRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<Tag>> watchAll() {
    final query = _db.select(_db.tags)
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    return query.watch().map((rows) => rows.map(tagFromRow).toList());
  }

  Future<List<Tag>> getAll() async {
    final rows = await (_db.select(_db.tags)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    return rows.map(tagFromRow).toList();
  }

  Future<Tag?> getById(String id) async {
    final row = await (_db.select(_db.tags)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : tagFromRow(row);
  }

  Future<Tag> createTag({
    required String name,
    required int colorValue,
  }) async {
    final existing = await getAll();
    final maxOrder = existing.isEmpty
        ? -1
        : existing.map((t) => t.sortOrder).reduce((a, b) => a > b ? a : b);
    final trimmed = name.trim();
    final tag = Tag(
      id: 'tag-${_uuid.v4()}',
      name: trimmed.isEmpty ? 'New Tag' : trimmed,
      colorValue: colorValue,
      sortOrder: maxOrder + 1,
    );
    await upsert(tag);
    return tag;
  }

  Future<void> upsert(Tag tag) async {
    await _db.into(_db.tags).insertOnConflictUpdate(
          TagsCompanion.insert(
            id: tag.id,
            name: tag.name,
            colorValue: tag.colorValue,
            sortOrder: Value(tag.sortOrder),
          ),
        );
  }

  /// Removes the tag and clears it from all tasks via the join table.
  Future<void> deleteTag(String tagId) {
    return _db.transaction(() async {
      await (_db.delete(_db.taskTags)..where((t) => t.tagId.equals(tagId)))
          .go();
      await (_db.delete(_db.tags)..where((t) => t.id.equals(tagId))).go();
    });
  }
}
