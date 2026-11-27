import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos/data/storage.dart';
import 'package:kosmos/data/store.dart';
import 'package:kosmos/models/enums.dart';
import 'package:kosmos/models/kosmos_event.dart';

void main() {
  late MemoryStorage storage;
  late DateTime current;
  late KosmosStore store;

  setUp(() {
    storage = MemoryStorage();
    current = DateTime(2026, 11, 27, 8, 0);
    store = KosmosStore(storage: storage, clock: () => current);
  });

  test('data survives a restart', () async {
    store.createTask(
      title: 'Run',
      area: Area.workout,
      repeat: Repeat.weekly,
      weekdays: const [1, 3],
      target: 5,
      unit: 'km',
      checklist: const ['Warm up', 'Run'],
    );
    await store.flush();

    final reopened = KosmosStore(storage: storage, clock: () => current);
    await reopened.load();

    final task = reopened.tasks.single;
    expect(task.title, 'Run');
    expect(task.area, Area.workout);
    expect(task.weekdays, [1, 3]);
    expect(task.target, 5);
    expect(task.checklist.map((c) => c.text), ['Warm up', 'Run']);
    expect(reopened.events.single.type, KosmosEventType.created);
  });

  test('completing a one-off task finishes it, and undo reopens it', () {
    final task = store.createTask(title: 'Write invoice');
    store.completeTask(task.id);
    expect(store.taskById(task.id)!.intent, TaskIntent.completed);

    store.undoComplete(task.id);
    final reopened = store.taskById(task.id)!;
    expect(reopened.intent, TaskIntent.pursuing);
    expect(reopened.lastCompletedAt, isNull);
  });

  test('completing a recurring task keeps it alive and resets its checklist', () {
    final task = store.createTask(
      title: 'Stretch',
      repeat: Repeat.daily,
      checklist: const ['Legs', 'Back'],
    );
    store.toggleChecklist(task.id, 0);
    store.completeTask(task.id);

    final done = store.taskById(task.id)!;
    expect(done.intent, TaskIntent.pursuing);
    expect(done.isDoneOn(current), isTrue);
    expect(done.checklist.every((c) => !c.done), isTrue);
    expect(store.assess().ranked, isEmpty);

    store.undoComplete(task.id);
    expect(store.taskById(task.id)!.isDoneOn(current), isFalse);
    expect(store.assess().ranked.single.task.id, task.id);
  });

  test('editing one field does not wipe the target (original repo bug)', () {
    final task = store.createTask(title: 'Push-ups', target: 100, unit: 'reps');
    store.editTask(task.copyWith(title: 'Push-ups this week'));

    final edited = store.taskById(task.id)!;
    expect(edited.title, 'Push-ups this week');
    expect(edited.target, 100);
    expect(edited.unit, 'reps');
  });

  test('copyWith can still clear nullable fields on purpose', () {
    final task = store.createTask(title: 'Push-ups', target: 100);
    expect(task.copyWith(target: null).target, isNull);
  });

  test('progress and notes are recorded in the history', () {
    final task = store.createTask(title: 'Push-ups', target: 100, unit: 'reps');
    store.setProgress(task.id, 25);
    store.addNote(task.id, 'Felt strong');

    expect(store.taskById(task.id)!.progressFraction, 0.25);
    final types = store.historyFor(task.id).map((e) => e.type).toList();
    expect(types, contains(KosmosEventType.progressLogged));
    expect(types, contains(KosmosEventType.noteAdded));
  });

  test('deleting a task removes its history too', () {
    final task = store.createTask(title: 'Temp');
    store.startTask(task.id);
    store.deleteTask(task.id);

    expect(store.tasks, isEmpty);
    expect(store.events, isEmpty);
  });

  test('ids stay unique even when the clock does not move', () {
    final a = store.createTask(title: 'A');
    final b = store.createTask(title: 'B');
    expect(a.id, isNot(b.id));
  });

  test('examples are seeded once and never come back', () async {
    store.seedExamplesOnce();
    final count = store.tasks.length;
    expect(count, greaterThan(0));
    for (final task in List.of(store.tasks)) {
      store.deleteTask(task.id);
    }
    await store.flush();

    final reopened = KosmosStore(storage: storage, clock: () => current);
    await reopened.load();
    reopened.seedExamplesOnce();
    expect(reopened.tasks, isEmpty);
  });
}
