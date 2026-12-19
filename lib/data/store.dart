import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kosmos_core/kosmos_core.dart';

import '../logic/attention_engine.dart';
import '../logic/habit_stats.dart';
import '../models/enums.dart';
import '../models/kosmos_event.dart';
import '../models/kosmos_task.dart';
import '../util/format.dart';
import 'core_migration.dart';
import 'storage.dart';

/// V2-compatible application store backed by the deterministic Core engine.
class KosmosStore extends ChangeNotifier {
  KosmosStore({required this.storage, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _engine = KosmosEngine(now: clock ?? DateTime.now);

  final KosmosStorage storage;
  final DateTime Function() _clock;

  KosmosEngine _engine;
  final Map<String, Map<String, dynamic>> _metadataById = {};
  final List<Map<String, dynamic>> _unassignedEvents = [];

  bool _seeded = false;
  int _sequence = 0;
  Future<void> _saveChain = Future<void>.value();

  String? saveError;

  DateTime get now => _clock();

  List<KosmosTask> get tasks =>
      List.unmodifiable(_engine.items.map(_projectTask));

  List<KosmosEvent> get events {
    final result = <KosmosEvent>[];

    for (final metadata in _metadataById.values) {
      for (final raw in (metadata['legacyEvents'] as List? ?? const [])) {
        result.add(KosmosEvent.fromJson(Map<String, dynamic>.from(raw as Map)));
      }
    }

    for (final raw in _unassignedEvents) {
      result.add(KosmosEvent.fromJson(raw));
    }

    result.sort((a, b) {
      final time = a.timestamp.compareTo(b.timestamp);
      return time != 0 ? time : a.id.compareTo(b.id);
    });

    return List.unmodifiable(result);
  }

  KosmosTask? taskById(String id) {
    final item = _engine.find(id);
    return item == null ? null : _projectTask(item);
  }

  /// Newest first.
  List<KosmosEvent> historyFor(String taskId) => [
    for (final event in events.reversed)
      if (event.taskId == taskId) event,
  ];

  HabitStats get habits => HabitStats(events);

  AttentionResult assess() =>
      const AttentionEngine().assess(tasks, habits, _clock());

  // -------------------------------------------------------------------------
  // Loading and persistence
  // -------------------------------------------------------------------------

  Future<void> load() async {
    final data = await storage.load();

    _engine = KosmosEngine(now: _clock);
    _metadataById.clear();
    _unassignedEvents.clear();
    _seeded = false;

    if (data == null) {
      notifyListeners();
      return;
    }

    // Legacy V2 snapshot.
    if (data['schema'] == null && data['tasks'] is List) {
      final converted = CoreMigration.convert(data);

      try {
        if (storage is BackupCapableKosmosStorage) {
          await (storage as BackupCapableKosmosStorage).backupOriginal();
        }
      } catch (error) {
        saveError = 'Could not back up original V2 data: $error';
        notifyListeners();
        rethrow;
      }

      _engine = KosmosEngine.fromJson(converted, now: _clock);
      _readMetadataFromItems();

      final v2 = Map<String, dynamic>.from(converted['kosmosV2'] as Map);
      _seeded = v2['seeded'] as bool? ?? false;
      _unassignedEvents.addAll(_maps(v2['unassignedEvents']));

      _commit();
      return;
    }

    // Current wrapped Core format.
    if (data['format'] == 'kosmos_core' && data['core'] is Map) {
      _engine = KosmosEngine.fromJson(
        Map<String, dynamic>.from(data['core'] as Map),
        now: _clock,
      );

      final v2 = Map<String, dynamic>.from(data['kosmosV2'] as Map? ?? {});

      _seeded = v2['seeded'] as bool? ?? false;

      final rawMetadata = v2['metadataById'];
      if (rawMetadata is Map) {
        for (final entry in rawMetadata.entries) {
          _metadataById[entry.key.toString()] = Map<String, dynamic>.from(
            entry.value as Map,
          );
        }
      }

      _unassignedEvents.addAll(_maps(v2['unassignedEvents']));
      _readMetadataFromItems();

      notifyListeners();
      return;
    }

    // Plain Core snapshot, useful for imports and tests.
    if (data['schema'] == KosmosEngine.schemaVersion) {
      _engine = KosmosEngine.fromJson(data, now: _clock);
      _readMetadataFromItems();
      notifyListeners();
      return;
    }

    throw StateError('Unrecognized KOSMOS data format');
  }

  List<Map<String, dynamic>> _maps(Object? value) => [
    for (final entry in (value as List? ?? const []))
      Map<String, dynamic>.from(entry as Map),
  ];

  void _readMetadataFromItems() {
    for (final item in _engine.items) {
      if (!_metadataById.containsKey(item.id) && item.body != null) {
        try {
          final decoded = jsonDecode(item.body!);

          if (decoded is Map && decoded['kosmosV2'] is Map) {
            _metadataById[item.id] = Map<String, dynamic>.from(
              decoded['kosmosV2'] as Map,
            );
          }
        } catch (_) {
          // Ordinary non-JSON Core body is valid user content.
        }
      }

      _metadataById.putIfAbsent(
        item.id,
        () => {
          'version': CoreMigration.metadataVersion,
          'legacyEvents': <Map<String, dynamic>>[],
          'notes': <String>[],
        },
      );
    }
  }

  Future<void> flush() => _saveChain;

  Map<String, dynamic> _snapshot() => {
    'format': 'kosmos_core',
    'core': _engine.toJson(),
    'kosmosV2': {
      'version': CoreMigration.metadataVersion,
      'seeded': _seeded,
      'metadataById': _metadataById,
      'unassignedEvents': _unassignedEvents,
    },
  };

  void _commit() {
    final snapshot =
        jsonDecode(jsonEncode(_snapshot())) as Map<String, dynamic>;

    _saveChain = _saveChain
        .then((_) => storage.save(snapshot))
        .then<void>(
          (_) => saveError = null,
          onError: (Object error) {
            saveError = error.toString();
          },
        );

    notifyListeners();
  }

  String _newId(String prefix) {
    final stamp = _clock().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix$stamp${(_sequence++).toRadixString(36)}';
  }

  Map<String, dynamic> _meta(String id) => _metadataById.putIfAbsent(
    id,
    () => {
      'version': CoreMigration.metadataVersion,
      'legacyEvents': <Map<String, dynamic>>[],
      'notes': <String>[],
    },
  );

  void _log(
    String taskId,
    KosmosEventType type,
    String description, {
    double? value,
    DateTime? at,
  }) {
    final event = KosmosEvent(
      id: _newId('e'),
      taskId: taskId,
      type: type,
      timestamp: at ?? _clock(),
      description: description,
      value: value,
    );

    (_meta(taskId)['legacyEvents'] as List).add(event.toJson());
  }

  // -------------------------------------------------------------------------
  // Core -> V2 projection
  // -------------------------------------------------------------------------

  KosmosTask _projectTask(Item item) {
    final metadata = _meta(item.id);
    final legacyTask = metadata['legacyTask'] is Map
        ? Map<String, dynamic>.from(metadata['legacyTask'] as Map)
        : <String, dynamic>{};

    final state = item.state;
    final progress = item.progress;

    final checklist = progress is ChecklistProgress
        ? [
            for (final entry in progress.items)
              ChecklistEntry(text: entry.text, done: entry.done),
          ]
        : <ChecklistEntry>[];

    Repeat repeat = Repeat.none;
    var weekdays = <int>[];

    if (item.kind == ItemKind.routine) {
      final recurrence = item.recurrence;

      if (recurrence is EveryNDays && recurrence.days == 1) {
        repeat = Repeat.daily;
      } else if (recurrence is Weekly) {
        repeat = Repeat.weekly;
        weekdays = recurrence.weekdays.toList()..sort();
      }
    }

    final areaTag = item.requires
        .where((tag) => tag.startsWith('area:'))
        .firstOrNull;

    final areaName =
        areaTag?.substring(5) ?? legacyTask['area'] as String? ?? 'general';

    final area = enumByName(Area.values, areaName, Area.general);

    double current =
        (metadata['rawProgress'] as num?)?.toDouble() ??
        (legacyTask['progress'] as num?)?.toDouble() ??
        0;

    double? target;
    String? unit;

    if (progress is QuantifiedProgress) {
      current = progress.current;
      target = progress.target;
      unit = progress.unit.isEmpty ? null : progress.unit;
    }

    DateTime? lastCompletedAt;

    if (item.kind == ItemKind.routine) {
      final completed = _engine
          .occurrencesFor(item.id)
          .where((occurrence) => !occurrence.skipped)
          .toList();

      if (completed.isNotEmpty) {
        lastCompletedAt = completed.last.at;
      } else {
        final raw = legacyTask['lastCompletedAt'];
        if (raw is String) lastCompletedAt = DateTime.tryParse(raw);
      }
    } else {
      final raw = metadata['lastCompletedAt'] ?? legacyTask['lastCompletedAt'];

      if (raw is String) {
        lastCompletedAt = DateTime.tryParse(raw);
      }
    }

    final notes = [
      for (final note
          in (metadata['notes'] as List? ??
              legacyTask['notes'] as List? ??
              const []))
        note.toString(),
    ];

    return KosmosTask(
      id: item.id,
      title: item.title,
      description: item.why,
      area: area,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt,
      intent: TaskIntent.values.byName(state.intention.name),
      condition: TaskCondition.values.byName(state.condition.name),
      repeat: repeat,
      weekdays: weekdays,
      dueAt: item.deadline,
      lastCompletedAt: lastCompletedAt,
      unit:
          unit ??
          metadata['unit'] as String? ??
          (legacyTask['unit'] as String?),
      progress: current,
      target:
          target ??
          (metadata['target'] as num?)?.toDouble() ??
          (legacyTask['target'] as num?)?.toDouble(),
      checklist: checklist.isNotEmpty
          ? checklist
          : [
              for (final raw in (legacyTask['checklist'] as List? ?? const []))
                ChecklistEntry.fromJson(Map<String, dynamic>.from(raw as Map)),
            ],
      notes: notes,
    );
  }

  Progress _progressForTask(KosmosTask task) {
    if (task.checklist.isNotEmpty) {
      final existing = _engine.find(task.id)?.progress;
      final oldItems = existing is ChecklistProgress
          ? existing.items
          : const <ChecklistItem>[];

      return ChecklistProgress([
        for (var i = 0; i < task.checklist.length; i++)
          ChecklistItem(
            id: i < oldItems.length ? oldItems[i].id : 'v2-${task.id}-$i',
            text: task.checklist[i].text,
            done: task.checklist[i].done,
          ),
      ]);
    }

    if (task.target != null && task.target! > 0) {
      return QuantifiedProgress(
        current: task.progress < 0 ? 0 : task.progress,
        target: task.target!,
        unit: task.unit ?? '',
      );
    }

    return const NoProgress();
  }

  Recurrence _recurrenceFor(Repeat repeat, List<int> weekdays) {
    if (repeat == Repeat.daily) return EveryNDays(1);

    final days = weekdays.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : weekdays.toSet();

    return Weekly(days);
  }

  Set<String> _areaRequires(Area area) => {'area:${area.name}'};

  // -------------------------------------------------------------------------
  // Creating, editing, deleting
  // -------------------------------------------------------------------------

  KosmosTask createTask({
    required String title,
    Area area = Area.general,
    String? description,
    Repeat repeat = Repeat.none,
    List<int> weekdays = const [],
    DateTime? dueAt,
    double? target,
    String? unit,
    List<String> checklist = const [],
  }) {
    final at = _clock();
    final id = _newId('t');

    final initialChecklist = [
      for (var i = 0; i < checklist.length; i++)
        ChecklistItem(id: 'v2-$id-$i', text: checklist[i]),
    ];

    final Progress initialProgress = initialChecklist.isNotEmpty
        ? ChecklistProgress(initialChecklist)
        : target != null && target > 0
        ? QuantifiedProgress(current: 0, target: target, unit: unit ?? '')
        : const NoProgress();

    _engine.create(
      repeat == Repeat.none ? ItemKind.task : ItemKind.routine,
      title.trim(),
      id: id,
      why: description,
      deadline: dueAt,
      progress: initialProgress,
      recurrence: repeat == Repeat.none
          ? null
          : _recurrenceFor(repeat, weekdays),
      requires: _areaRequires(area),
    );

    final metadata = _meta(id);
    metadata['notes'] = <String>[];
    metadata['rawProgress'] = 0.0;
    if (target != null) metadata['target'] = target;
    if (unit != null) metadata['unit'] = unit;

    _log(id, KosmosEventType.created, 'Created', at: at);
    _commit();

    return _projectTask(_engine.get(id));
  }

  /// Replaces a task with an edited copy.
  void editTask(KosmosTask edited) {
    final current = _engine.find(edited.id);
    if (current == null) return;

    if (current.kind == ItemKind.routine && edited.repeat == Repeat.none) {
      _engine.convertRoutineToTask(edited.id);
    } else if (current.kind == ItemKind.task && edited.repeat != Repeat.none) {
      _engine.convertTaskToRoutine(
        edited.id,
        _recurrenceFor(edited.repeat, edited.weekdays),
      );
    } else if (current.kind == ItemKind.routine &&
        edited.repeat != Repeat.none) {
      _engine.setRecurrence(
        edited.id,
        _recurrenceFor(edited.repeat, edited.weekdays),
      );
    }

    _engine.edit(
      edited.id,
      title: edited.title.trim(),
      why: edited.description,
      clearWhy: edited.description == null,
      deadline: edited.dueAt,
      clearDeadline: edited.dueAt == null,
      requires: _areaRequires(edited.area),
    );

    final desiredIntent = Intention.values.byName(edited.intent.name);
    if (_engine.get(edited.id).state.intention != desiredIntent) {
      _engine.setIntention(edited.id, desiredIntent);
    }

    final desiredCondition = Condition.values.byName(edited.condition.name);
    if (_engine.get(edited.id).state.condition != desiredCondition) {
      _engine.setCondition(edited.id, desiredCondition);
    }

    _engine.setProgress(edited.id, _progressForTask(edited));

    final metadata = _meta(edited.id);
    metadata['notes'] = List<String>.from(edited.notes);
    if (edited.target == null) {
      metadata.remove('target');
    } else {
      metadata['target'] = edited.target;
    }
    if (edited.unit == null) {
      metadata.remove('unit');
    } else {
      metadata['unit'] = edited.unit;
    }

    if (edited.target == null && edited.checklist.isEmpty) {
      metadata['rawProgress'] = edited.progress;
    } else {
      metadata.remove('rawProgress');
    }

    if (edited.lastCompletedAt == null) {
      metadata.remove('lastCompletedAt');
    } else {
      metadata['lastCompletedAt'] = edited.lastCompletedAt!.toIso8601String();
    }

    _log(edited.id, KosmosEventType.changed, 'Edited');
    _commit();
  }

  void deleteTask(String id) {
    if (_engine.find(id) == null) return;

    while (_engine.occurrencesFor(id).isNotEmpty) {
      _engine.removeLastOccurrence(id);
    }

    _engine.delete(id);
    _metadataById.remove(id);
    _commit();
  }

  // -------------------------------------------------------------------------
  // State changes
  // -------------------------------------------------------------------------

  void _change(
    String id,
    KosmosEventType type,
    String description,
    void Function() action,
  ) {
    if (_engine.find(id) == null) return;

    action();
    _log(id, type, description);
    _commit();
  }

  void startTask(String id) =>
      _change(id, KosmosEventType.started, 'Started', () {
        _engine.setCondition(id, Condition.active);
      });

  void pauseTask(String id) =>
      _change(id, KosmosEventType.paused, 'Paused', () {
        _engine.setCondition(id, Condition.waiting);
      });

  void resumeTask(String id) =>
      _change(id, KosmosEventType.resumed, 'Resumed', () {
        _engine.setCondition(id, Condition.active);
      });

  void parkTask(String id) => _change(id, KosmosEventType.parked, 'Parked', () {
    _engine.park(id);
  });

  void unparkTask(String id) =>
      _change(id, KosmosEventType.unparked, 'Unparked', () {
        _engine.resume(id);
      });

  /// One-off tasks complete permanently; routines record an occurrence.
  void completeTask(String id) {
    final item = _engine.find(id);
    if (item == null) return;

    final at = _clock();

    if (item.kind == ItemKind.routine) {
      _engine.recordOccurrence(id, at: at);

      if (item.state.condition == Condition.active) {
        _engine.setCondition(id, Condition.ready);
      }

      if (item.progress is ChecklistProgress) {
        final old = item.progress as ChecklistProgress;

        _engine.setProgress(
          id,
          ChecklistProgress([
            for (final entry in old.items)
              ChecklistItem(
                id: entry.id,
                text: entry.text,
                done: false,
                note: entry.note,
              ),
          ]),
        );
      }
    } else {
      _engine.complete(id);
      _meta(id)['lastCompletedAt'] = at.toIso8601String();
    }

    _log(id, KosmosEventType.completed, 'Completed', at: at);
    _commit();
  }

  /// Reverses the latest V2 completion for this item.
  void undoComplete(String id) {
    final item = _engine.find(id);
    if (item == null) return;

    final metadata = _meta(id);
    final rawEvents = metadata['legacyEvents'] as List;

    var eventIndex = -1;

    for (var i = rawEvents.length - 1; i >= 0; i--) {
      final event = KosmosEvent.fromJson(
        Map<String, dynamic>.from(rawEvents[i] as Map),
      );

      if (event.type == KosmosEventType.completed) {
        eventIndex = i;
        break;
      }
    }

    if (eventIndex == -1) return;

    rawEvents.removeAt(eventIndex);

    if (item.kind == ItemKind.routine) {
      final occurrences = _engine
          .occurrencesFor(id)
          .where((occurrence) => !occurrence.skipped)
          .toList();

      if (occurrences.isNotEmpty) {
        _engine.removeLastOccurrence(id);
      }
    } else if (item.state.intention == Intention.completed) {
      _engine.resume(id);
    }

    if (item.kind == ItemKind.routine) {
      final remaining = _engine
          .occurrencesFor(id)
          .where((occurrence) => !occurrence.skipped)
          .toList();

      if (remaining.isEmpty) {
        metadata.remove('lastCompletedAt');
      } else {
        metadata['lastCompletedAt'] = remaining.last.at.toIso8601String();
      }
    } else {
      DateTime? previous;

      for (final raw in rawEvents.reversed) {
        final event = KosmosEvent.fromJson(
          Map<String, dynamic>.from(raw as Map),
        );

        if (event.type == KosmosEventType.completed) {
          previous = event.timestamp;
          break;
        }
      }

      if (previous == null) {
        metadata.remove('lastCompletedAt');
      } else {
        metadata['lastCompletedAt'] = previous.toIso8601String();
      }
    }

    _commit();
  }

  void setProgress(String id, double value) {
    final task = taskById(id);
    if (task == null) return;

    final clamped = value < 0 ? 0.0 : value;
    final item = _engine.get(id);

    if (item.progress is QuantifiedProgress) {
      final old = item.progress as QuantifiedProgress;

      _engine.setProgress(
        id,
        QuantifiedProgress(
          current: clamped,
          target: old.target,
          unit: old.unit,
        ),
      );
    } else {
      _meta(id)['rawProgress'] = clamped;
    }

    _log(
      id,
      KosmosEventType.progressLogged,
      'Progress ${formatNumber(clamped)}'
      '${task.unit == null ? '' : ' ${task.unit}'}',
      value: clamped,
    );

    _commit();
  }

  void toggleChecklist(String id, int index) {
    final task = taskById(id);
    if (task == null || index < 0 || index >= task.checklist.length) {
      return;
    }

    final item = _engine.get(id);
    if (item.progress is! ChecklistProgress) return;

    final progress = item.progress as ChecklistProgress;
    final step = progress.items[index];

    _engine.setChecklistDone(id, step.id, !step.done);

    _log(
      id,
      KosmosEventType.checklistToggled,
      '${step.done ? 'Unchecked' : 'Checked'}: ${step.text}',
    );

    _commit();
  }

  void addNote(String id, String note) {
    final text = note.trim();
    if (text.isEmpty || _engine.find(id) == null) return;

    (_meta(id)['notes'] as List).add(text);
    _log(id, KosmosEventType.noteAdded, text);
    _commit();
  }

  // -------------------------------------------------------------------------
  // First run
  // -------------------------------------------------------------------------

  void seedExamplesOnce() {
    if (_seeded) return;

    _seeded = true;

    if (_engine.items.isEmpty) {
      createTask(
        title: 'Morning workout',
        area: Area.workout,
        description:
            'Tick it off each day and Kosmos learns when you '
            'usually train.',
        repeat: Repeat.daily,
      );

      createTask(
        title: 'Push-ups this week',
        area: Area.workout,
        target: 100,
        unit: 'reps',
      );

      createTask(
        title: 'Reach out to a potential client',
        area: Area.business,
        repeat: Repeat.weekly,
        weekdays: const [1, 3, 5],
      );

      createTask(
        title: 'Add three projects to my portfolio',
        area: Area.portfolio,
        checklist: const [
          'Pick the projects',
          'Write short descriptions',
          'Add screenshots',
        ],
      );

      _commit();
      return;
    }

    _commit();
  }
}
