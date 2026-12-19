import 'dart:convert';

import 'package:kosmos_core/kosmos_core.dart';

/// Converts a legacy KOSMOS V2 snapshot into a validated Core engine snapshot.
///
/// The original task and event JSON is retained in each item's body metadata.
/// This allows the V2 compatibility layer to reconstruct its original models
/// without losing fields that Core does not currently represent.
class CoreMigration {
  CoreMigration._();

  static const int metadataVersion = 1;

  static Map<String, dynamic> convert(Map<String, dynamic> legacy) {
    final tasks = (legacy['tasks'] as List? ?? const [])
        .map((value) => Map<String, dynamic>.from(value as Map))
        .toList();

    final events = (legacy['events'] as List? ?? const [])
        .map((value) => Map<String, dynamic>.from(value as Map))
        .toList();

    final taskIds = tasks.map((task) => task['id'] as String).toSet();

    final items = <Map<String, dynamic>>[];
    final occurrences = <Map<String, dynamic>>[];

    for (final task in tasks) {
      final id = task['id'] as String;
      final repeat = task['repeat'] as String? ?? 'none';
      final recurring = repeat != 'none';

      final taskEvents = events
          .where((event) => event['taskId'] == id)
          .toList();

      final unassignedEvents = tasks.isNotEmpty && id == tasks.first['id']
          ? events.where((event) => !taskIds.contains(event['taskId'])).toList()
          : <Map<String, dynamic>>[];

      final originalIntent = task['intent'] as String? ?? 'pursuing';
      final originalCondition = task['condition'] as String? ?? 'ready';

      var intention = Intention.values.byName(originalIntent);
      var condition = Condition.values.byName(originalCondition);

      // Core requires active items to be pursuing and completed items ready.
      if (condition == Condition.active && intention != Intention.pursuing) {
        condition = Condition.ready;
      }
      if (intention == Intention.completed) {
        condition = Condition.ready;
      }

      final checklist = (task['checklist'] as List? ?? const [])
          .map((entry) => Map<String, dynamic>.from(entry as Map))
          .toList();

      final current = (task['progress'] as num?)?.toDouble() ?? 0;
      final target = (task['target'] as num?)?.toDouble();
      final unit = task['unit'] as String? ?? '';

      late final Progress progress;

      if (checklist.isNotEmpty) {
        progress = ChecklistProgress([
          for (var index = 0; index < checklist.length; index++)
            ChecklistItem(
              id: 'v2-$id-$index',
              text: checklist[index]['text'] as String? ?? '',
              done: checklist[index]['done'] as bool? ?? false,
            ),
        ]);
      } else if (target != null && target > 0 && current >= 0) {
        progress = QuantifiedProgress(
          current: current,
          target: target,
          unit: unit,
        );
      } else {
        progress = const NoProgress();
      }

      Recurrence? recurrence;

      if (repeat == 'daily') {
        recurrence = EveryNDays(1);
      } else if (repeat == 'weekly') {
        final weekdays = (task['weekdays'] as List? ?? const [])
            .map((day) => (day as num).toInt())
            .toSet();

        recurrence = Weekly(
          weekdays.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : weekdays,
        );
      }

      final createdAt = DateTime.parse(task['createdAt'] as String);

      final updatedAt = DateTime.parse(
        task['updatedAt'] as String? ?? task['createdAt'] as String,
      );

      final dueAt = task['dueAt'] == null
          ? null
          : DateTime.parse(task['dueAt'] as String);

      final lastCompletedAt = task['lastCompletedAt'] == null
          ? null
          : DateTime.parse(task['lastCompletedAt'] as String);

      final metadata = <String, dynamic>{
        'kosmosV2': {
          'version': metadataVersion,
          'legacyVersion': legacy['version'],
          'seeded': legacy['seeded'] ?? false,
          'legacyTask': task,
          'legacyEvents': taskEvents,
          'unassignedEvents': unassignedEvents,
          'originalState': {
            'intention': originalIntent,
            'condition': originalCondition,
          },
        },
      };

      items.add(
        Item(
          id: id,
          kind: recurring ? ItemKind.routine : ItemKind.task,
          title: task['title'] as String,
          why: task['description'] as String?,
          body: jsonEncode(metadata),
          state: ItemState(intention, condition),
          progress: progress,
          createdAt: createdAt,
          updatedAt: updatedAt,
          deadline: dueAt,
          recurrence: recurrence,
          requires: {'area:${task['area'] ?? 'general'}'},
        ).toJson(),
      );

      if (recurring && lastCompletedAt != null) {
        occurrences.add(
          Occurrence(
            id: 'legacy-occ-$id',
            routineId: id,
            at: lastCompletedAt,
          ).toJson(),
        );
      }
    }

    final snapshot = <String, dynamic>{
      'schema': KosmosEngine.schemaVersion,
      'nextId': 1,
      'items': items,
      'events': <Map<String, dynamic>>[],
      'sessions': <Map<String, dynamic>>[],
      'occurrences': occurrences,
      'decisions': <Map<String, dynamic>>[],
      'kosmosV2': {
        'version': metadataVersion,
        'legacyVersion': legacy['version'],
        'seeded': legacy['seeded'] ?? false,
        'unassignedEvents': events
            .where((event) => !taskIds.contains(event['taskId']))
            .toList(),
      },
    };

    // Fail immediately if conversion produces an invalid Core snapshot.
    KosmosEngine.fromJson(snapshot);

    return snapshot;
  }
}
