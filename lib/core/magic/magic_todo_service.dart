import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MagicTodoException implements Exception {
  MagicTodoException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// One AI-generated Magic step: short title, notes, and prerequisite indices.
class MagicTodoStep {
  const MagicTodoStep({
    required this.title,
    this.notes = '',
    this.after = const [],
  });

  final String title;
  final String notes;

  /// 0-based indices of sibling steps that must finish before this one.
  final List<int> after;
}

class MagicRefineEdge {
  const MagicRefineEdge({
    required this.fromTaskId,
    required this.toTaskId,
  });

  final String fromTaskId;
  final String toTaskId;
}

/// AI cleanup plan after Magic generation.
class MagicRefinePlan {
  const MagicRefinePlan({
    required this.deleteTaskIds,
    required this.edges,
    required this.reverseEdges,
    required this.summary,
  });

  final List<String> deleteTaskIds;
  final List<MagicRefineEdge> edges;
  final List<MagicRefineEdge> reverseEdges;
  final String summary;
}

/// Contract used by [TaskActions] for Magic ToDo operations.
abstract interface class MagicTodoClient {
  Future<List<MagicTodoStep>> breakdown({
    required String taskText,
    required int spiciness,
  });

  Future<MagicRefinePlan> refine({
    required String goalId,
    required List<String> candidateIds,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> dependencies,
  });
}

/// Calls Magic ToDo Supabase Edge Functions.
class MagicTodoService implements MagicTodoClient {
  MagicTodoService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<MagicTodoStep>> breakdown({
    required String taskText,
    required int spiciness,
  }) async {
    final trimmed = taskText.trim();
    if (trimmed.isEmpty) {
      throw MagicTodoException('Task needs a title before Magic breakdown');
    }

    final session = _client.auth.currentSession;
    if (session == null) {
      throw MagicTodoException('Sign in to use Magic ToDo');
    }

    try {
      final response = await _client.functions.invoke(
        'magic-todo-breakdown',
        body: {
          'taskText': trimmed,
          'spiciness': spiciness.clamp(1, 5),
        },
      );

      final data = response.data;
      if (data is Map) {
        final error = data['error'];
        if (error != null) {
          throw MagicTodoException(error.toString());
        }
        final raw = data['subtasks'];
        if (raw is List) {
          final steps = <MagicTodoStep>[];
          for (final item in raw) {
            if (item is String) {
              final title = item.trim();
              if (title.isNotEmpty) {
                steps.add(
                  MagicTodoStep(
                    title: title,
                    after: steps.isEmpty ? const [] : [steps.length - 1],
                  ),
                );
              }
              continue;
            }
            if (item is Map) {
              final title = (item['title'] as String?)?.trim() ?? '';
              final notes = (item['notes'] as String?)?.trim() ?? '';
              final after = <int>[];
              final rawAfter = item['after'];
              if (rawAfter is List) {
                for (final v in rawAfter) {
                  if (v is int) {
                    after.add(v);
                  } else if (v is num) {
                    after.add(v.toInt());
                  }
                }
              }
              if (title.isNotEmpty) {
                steps.add(
                  MagicTodoStep(title: title, notes: notes, after: after),
                );
              }
            }
          }
          if (steps.isEmpty) {
            throw MagicTodoException('No steps returned from Magic ToDo');
          }
          return steps;
        }
      }

      if (response.status != 200) {
        throw MagicTodoException(
          'Magic ToDo failed (HTTP ${response.status})',
        );
      }

      throw MagicTodoException('Unexpected Magic ToDo response');
    } on MagicTodoException {
      rethrow;
    } on FunctionException catch (e) {
      throw _fromFunctionException(e);
    } catch (e) {
      if (e is MagicTodoException) rethrow;
      throw MagicTodoException('Magic ToDo failed: $e');
    }
  }

  /// Post-generation cleanup: drop duplicates and fix parent/child graph.
  Future<MagicRefinePlan> refine({
    required String goalId,
    required List<String> candidateIds,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> dependencies,
  }) async {
    final session = _client.auth.currentSession;
    if (session == null) {
      throw MagicTodoException('Sign in to use Magic ToDo');
    }
    if (candidateIds.isEmpty) {
      return const MagicRefinePlan(
        deleteTaskIds: [],
        edges: [],
        reverseEdges: [],
        summary: 'No Magic steps to refine',
      );
    }

    try {
      final response = await _client.functions.invoke(
        'magic-todo-refine',
        body: {
          'goalId': goalId,
          'candidateIds': candidateIds,
          'tasks': tasks,
          'dependencies': dependencies,
        },
      );

      final data = response.data;
      if (data is Map) {
        final error = data['error'];
        if (error != null) {
          throw MagicTodoException(error.toString());
        }

        final deleteTaskIds = _stringList(data['deleteTaskIds']);
        final edges = _edgeList(data['edges']);
        final reverseEdges = _edgeList(data['reverseEdges']);
        final summary = (data['summary'] as String?)?.trim();
        return MagicRefinePlan(
          deleteTaskIds: deleteTaskIds,
          edges: edges,
          reverseEdges: reverseEdges,
          summary: (summary == null || summary.isEmpty)
              ? 'Refined Magic ToDo lineage'
              : summary,
        );
      }

      if (response.status != 200) {
        throw MagicTodoException(
          'Magic refine failed (HTTP ${response.status})',
        );
      }

      throw MagicTodoException('Unexpected Magic refine response');
    } on MagicTodoException {
      rethrow;
    } on FunctionException catch (e) {
      throw _fromFunctionException(e, label: 'Magic refine');
    } catch (e) {
      if (e is MagicTodoException) rethrow;
      throw MagicTodoException('Magic refine failed: $e');
    }
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static List<MagicRefineEdge> _edgeList(Object? raw) {
    if (raw is! List) return const [];
    final out = <MagicRefineEdge>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final from = (item['fromTaskId'] as String?)?.trim() ?? '';
      final to = (item['toTaskId'] as String?)?.trim() ?? '';
      if (from.isEmpty || to.isEmpty || from == to) continue;
      final key = '$from->$to';
      if (!seen.add(key)) continue;
      out.add(MagicRefineEdge(fromTaskId: from, toTaskId: to));
    }
    return out;
  }

  static MagicTodoException _fromFunctionException(
    FunctionException e, {
    String label = 'Magic ToDo',
  }) {
    final details = e.details;
    if (details is Map && details['error'] != null) {
      return MagicTodoException(details['error'].toString());
    }
    return MagicTodoException(
      e.reasonPhrase ?? '$label failed (HTTP ${e.status})',
    );
  }
}

final magicTodoServiceProvider = Provider<MagicTodoClient>((ref) {
  return MagicTodoService();
});

/// Test/dev stub that never calls Supabase.
class NoopMagicTodoClient implements MagicTodoClient {
  const NoopMagicTodoClient();

  @override
  Future<List<MagicTodoStep>> breakdown({
    required String taskText,
    required int spiciness,
  }) async =>
      const [];

  @override
  Future<MagicRefinePlan> refine({
    required String goalId,
    required List<String> candidateIds,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> dependencies,
  }) async =>
      const MagicRefinePlan(
        deleteTaskIds: [],
        edges: [],
        reverseEdges: [],
        summary: 'noop',
      );
}
