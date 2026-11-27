import 'package:flutter/foundation.dart';

import '../logic/attention_engine.dart';
import '../logic/habit_stats.dart';
import '../models/enums.dart';
import '../models/kosmos_event.dart';
import '../models/kosmos_task.dart';
import '../util/format.dart';
import 'storage.dart';

/// The single source of truth. Every change is applied in memory, written to
/// the event history, saved to [storage], and announced to listeners.
class KosmosStore extends ChangeNotifier {
  KosmosStore({required this.storage, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final KosmosStorage storage;
  final DateTime Function() _clock;

  final List<KosmosTask> _tasks = [];
  final List<KosmosEvent> _events = [];
  bool _seeded = false;
  int _sequence = 0;
  Future<void> _saveChain = Future<void>.value();

  /// Set when the last save failed; cleared by the next successful save.
  String? saveError;

  List<KosmosTask> get tasks => List.unmodifiable(_tasks);
  List<KosmosEvent> get events => List.unmodifiable(_events);
  DateTime get now => _clock();

  KosmosTask? taskById(String id) {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  /// Newest first.
  List<KosmosEvent> historyFor(String taskId) => [
        for (final e in _events.reversed)
          if (e.taskId == taskId) e,
      ];

  HabitStats get habits => HabitStats(_events);

  AttentionResult assess() =>
      const AttentionEngine().assess(_tasks, HabitStats(_events), _clock());

  // ---- loading and saving -------------------------------------------------

  Future<void> load() async {
    final data = await storage.load();
    _tasks.clear();
    _events.clear();
    if (data != null) {
      for (final t in (data['tasks'] as List? ?? const [])) {
        _tasks.add(KosmosTask.fromJson(Map<String, dynamic>.from(t as Map)));
      }
      for (final e in (data['events'] as List? ?? const [])) {
        _events.add(KosmosEvent.fromJson(Map<String, dynamic>.from(e as Map)));
      }
      _seeded = data['seeded'] as bool? ?? false;
    }
    notifyListeners();
  }

  /// Completes when every change made so far has been written.
  Future<void> flush() => _saveChain;

  Map<String, dynamic> _snapshot() => {
        'version': 1,
        'seeded': _seeded,
        'tasks': [for (final t in _tasks) t.toJson()],
        'events': [for (final e in _events) e.toJson()],
      };

  void _commit() {
    final snapshot = _snapshot();
    _saveChain = _saveChain
        .then((_) => storage.save(snapshot))
        .then<void>((_) => saveError = null, onError: (Object error) {
      saveError = error.toString();
    });
    notifyListeners();
  }

  String _newId(String prefix) {
    final stamp = _clock().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix$stamp${(_sequence++).toRadixString(36)}';
  }

  void _log(
    String taskId,
    KosmosEventType type,
    String description, {
    double? value,
    DateTime? at,
  }) {
    _events.add(KosmosEvent(
      id: _newId('e'),
      taskId: taskId,
      type: type,
      timestamp: at ?? _clock(),
      description: description,
      value: value,
    ));
  }

  void _mutate(
    String id,
    KosmosTask Function(KosmosTask task) change,
    KosmosEventType type,
    String description, {
    double? value,
  }) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final at = _clock();
    _tasks[index] = change(_tasks[index]).copyWith(updatedAt: at);
    _log(id, type, description, value: value, at: at);
    _commit();
  }

  // ---- creating, editing, deleting ----------------------------------------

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
    final task = KosmosTask(
      id: _newId('t'),
      title: title.trim(),
      description: description,
      area: area,
      createdAt: at,
      updatedAt: at,
      repeat: repeat,
      weekdays: weekdays,
      dueAt: dueAt,
      target: target,
      unit: unit,
      checklist: [for (final text in checklist) ChecklistEntry(text: text)],
    );
    _tasks.add(task);
    _log(task.id, KosmosEventType.created, 'Created', at: at);
    _commit();
    return task;
  }

  /// Replaces a task with an edited copy (build it with `task.copyWith`).
  void editTask(KosmosTask edited) {
    _mutate(edited.id, (_) => edited, KosmosEventType.changed, 'Edited');
  }

  void deleteTask(String id) {
    final before = _tasks.length;
    _tasks.removeWhere((t) => t.id == id);
    if (_tasks.length == before) return;
    _events.removeWhere((e) => e.taskId == id);
    _commit();
  }

  // ---- state changes ------------------------------------------------------

  void startTask(String id) => _mutate(
      id,
      (t) => t.copyWith(condition: TaskCondition.active),
      KosmosEventType.started,
      'Started');

  void pauseTask(String id) => _mutate(
      id,
      (t) => t.copyWith(condition: TaskCondition.waiting),
      KosmosEventType.paused,
      'Paused');

  void resumeTask(String id) => _mutate(
      id,
      (t) => t.copyWith(condition: TaskCondition.active),
      KosmosEventType.resumed,
      'Resumed');

  void parkTask(String id) => _mutate(
      id,
      (t) => t.copyWith(intent: TaskIntent.parked),
      KosmosEventType.parked,
      'Parked');

  void unparkTask(String id) => _mutate(
      id,
      (t) => t.copyWith(intent: TaskIntent.pursuing),
      KosmosEventType.unparked,
      'Unparked');

  /// One-off tasks become completed. Recurring tasks stay in play: they are
  /// marked done for today and their checklist resets for the next round.
  void completeTask(String id) {
    final at = _clock();
    _mutate(
      id,
      (t) => t.isRecurring
          ? t.copyWith(
              lastCompletedAt: at,
              condition: TaskCondition.ready,
              checklist: [
                for (final c in t.checklist) c.copyWith(done: false),
              ],
            )
          : t.copyWith(intent: TaskIntent.completed, lastCompletedAt: at),
      KosmosEventType.completed,
      'Completed',
    );
  }

  /// Reverses the most recent completion (also used to reopen a task).
  void undoComplete(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final task = _tasks[index];

    final lastCompleted = _events.lastIndexWhere(
        (e) => e.taskId == id && e.type == KosmosEventType.completed);
    if (lastCompleted != -1) _events.removeAt(lastCompleted);

    DateTime? previous;
    for (final e in _events.reversed) {
      if (e.taskId == id && e.type == KosmosEventType.completed) {
        previous = e.timestamp;
        break;
      }
    }

    _tasks[index] = task.copyWith(
      intent: task.intent == TaskIntent.completed
          ? TaskIntent.pursuing
          : task.intent,
      lastCompletedAt: previous,
      updatedAt: _clock(),
    );
    _commit();
  }

  void setProgress(String id, double value) {
    final clamped = value < 0 ? 0.0 : value;
    final unit = taskById(id)?.unit;
    _mutate(
      id,
      (t) => t.copyWith(progress: clamped),
      KosmosEventType.progressLogged,
      'Progress ${formatNumber(clamped)}${unit == null ? '' : ' $unit'}',
      value: clamped,
    );
  }

  void toggleChecklist(String id, int index) {
    final task = taskById(id);
    if (task == null || index < 0 || index >= task.checklist.length) return;
    final entry = task.checklist[index];
    _mutate(
      id,
      (t) => t.copyWith(checklist: [
        for (final (i, c) in t.checklist.indexed)
          i == index ? c.copyWith(done: !c.done) : c,
      ]),
      KosmosEventType.checklistToggled,
      '${entry.done ? 'Unchecked' : 'Checked'}: ${entry.text}',
    );
  }

  void addNote(String id, String note) {
    final text = note.trim();
    if (text.isEmpty) return;
    _mutate(
      id,
      (t) => t.copyWith(notes: [...t.notes, text]),
      KosmosEventType.noteAdded,
      text,
    );
  }

  // ---- first run ----------------------------------------------------------

  /// Adds a few example tasks on the very first launch only.
  void seedExamplesOnce() {
    if (_seeded) return;
    _seeded = true;
    if (_tasks.isEmpty) {
      createTask(
        title: 'Morning workout',
        area: Area.workout,
        description: 'Tick it off each day and Kosmos learns when you '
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
      return; // createTask already saved and notified
    }
    _commit();
  }
}
