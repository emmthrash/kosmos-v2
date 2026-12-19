import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos/data/core_migration.dart';
import 'package:kosmos_core/kosmos_core.dart';

void main() {
  group('CoreMigration', () {
    final legacy = <String, dynamic>{
      'version': 1,
      'seeded': true,
      'tasks': [
        {
          'id': 'routine-1',
          'title': 'Morning workout',
          'description': 'Train consistently',
          'area': 'workout',
          'createdAt': '2026-11-27T08:00:00.000',
          'updatedAt': '2026-11-27T09:00:00.000',
          'intent': 'pursuing',
          'condition': 'ready',
          'repeat': 'daily',
          'weekdays': [],
          'dueAt': null,
          'lastCompletedAt': '2026-11-27T09:00:00.000',
          'unit': null,
          'progress': 0.0,
          'target': null,
          'checklist': [],
          'notes': [],
        },
        {
          'id': 'quantified-1',
          'title': 'Push-ups',
          'description': null,
          'area': 'workout',
          'createdAt': '2026-11-27T08:00:00.000',
          'updatedAt': '2026-11-27T10:00:00.000',
          'intent': 'completed',
          'condition': 'ready',
          'repeat': 'none',
          'weekdays': [],
          'dueAt': null,
          'lastCompletedAt': '2026-11-27T10:00:00.000',
          'unit': 'reps',
          'progress': 45.0,
          'target': 100.0,
          'checklist': [],
          'notes': [],
        },
        {
          'id': 'checklist-1',
          'title': 'Portfolio',
          'description': null,
          'area': 'portfolio',
          'createdAt': '2026-11-27T08:00:00.000',
          'updatedAt': '2026-11-27T11:00:00.000',
          'intent': 'completed',
          'condition': 'ready',
          'repeat': 'none',
          'weekdays': [],
          'dueAt': null,
          'lastCompletedAt': '2026-11-27T11:00:00.000',
          'unit': null,
          'progress': 0.0,
          'target': null,
          'checklist': [
            {'text': 'Choose projects', 'done': true},
            {'text': 'Write descriptions', 'done': false},
          ],
          'notes': [],
        },
      ],
      'events': [
        {
          'id': 'event-1',
          'taskId': 'routine-1',
          'type': 'created',
          'timestamp': '2026-11-27T08:00:00.000',
          'description': 'Created',
          'value': null,
        },
        {
          'id': 'event-2',
          'taskId': 'quantified-1',
          'type': 'completed',
          'timestamp': '2026-11-27T10:00:00.000',
          'description': 'Completed',
          'value': null,
        },
        {
          'id': 'event-3',
          'taskId': 'checklist-1',
          'type': 'completed',
          'timestamp': '2026-11-27T11:00:00.000',
          'description': 'Completed',
          'value': null,
        },
      ],
    };

    test('handles empty task lists and preserves orphan events', () {
      final emptyLegacy = <String, dynamic>{
        'version': 1,
        'seeded': true,
        'tasks': <dynamic>[],
        'events': [
          {
            'id': 'orphan-1',
            'taskId': 'missing-task',
            'type': 'noteAdded',
            'timestamp': '2026-11-27T08:00:00.000',
            'description': 'Orphan event',
            'value': null,
          },
        ],
      };

      final snapshot = CoreMigration.convert(emptyLegacy);
      final engine = KosmosEngine.fromJson(snapshot);

      expect(engine.items, isEmpty);
      expect(snapshot['kosmosV2']['seeded'], true);
      expect(snapshot['kosmosV2']['unassignedEvents'], hasLength(1));
    });

    test('restores converted snapshot in Core', () {
      final snapshot = CoreMigration.convert(legacy);
      final engine = KosmosEngine.fromJson(snapshot);

      expect(engine.items.length, 3);
      expect(engine.occurrencesFor('routine-1').length, 1);
    });

    test('preserves original task and event metadata', () {
      final snapshot = CoreMigration.convert(legacy);

      final items = snapshot['items'] as List;
      var preservedEvents = 0;

      for (final raw in items) {
        final item = Item.fromJson(Map<String, dynamic>.from(raw as Map));

        final metadata = jsonDecode(item.body!) as Map;
        final v2 = metadata['kosmosV2'] as Map;

        preservedEvents += (v2['legacyEvents'] as List).length;
      }

      expect(preservedEvents, 3);
    });

    test('maps routine recurrence and occurrence', () {
      final snapshot = CoreMigration.convert(legacy);
      final engine = KosmosEngine.fromJson(snapshot);

      final routine = engine.get('routine-1');

      expect(routine.kind, ItemKind.routine);
      expect(routine.recurrence, isA<EveryNDays>());
      expect(engine.occurrencesFor('routine-1').length, 1);
    });

    test('maps quantified and checklist progress', () {
      final snapshot = CoreMigration.convert(legacy);
      final engine = KosmosEngine.fromJson(snapshot);

      expect(engine.get('quantified-1').progress, isA<QuantifiedProgress>());

      final checklist = engine.get('checklist-1').progress as ChecklistProgress;

      expect(checklist.items.length, 2);
      expect(checklist.doneCount, 1);
    });

    test('preserves original V2 seeded state', () {
      final snapshot = CoreMigration.convert(legacy);
      final item = Item.fromJson(
        Map<String, dynamic>.from((snapshot['items'] as List).first as Map),
      );

      final metadata = jsonDecode(item.body!) as Map;
      expect(metadata['kosmosV2']['seeded'], true);
    });
  });
}
