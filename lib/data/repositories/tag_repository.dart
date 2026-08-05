import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../mappers.dart';
import '../models/models.dart';

class TagRepository {
  TagRepository(this._db);

  final AppDatabase _db;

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
}
