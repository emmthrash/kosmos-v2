import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos/logic/attention_engine.dart';
import 'package:kosmos/logic/habit_stats.dart';
import 'package:kosmos/models/enums.dart';
import 'package:kosmos/models/kosmos_event.dart';
import 'package:kosmos/models/kosmos_task.dart';

// Friday 27 Nov 2026, 08:00 (DateTime.weekday == 5).
final now = DateTime(2026, 11, 27, 8, 0);

KosmosTask task(
  String id, {
  DateTime? updatedAt,
  TaskIntent intent = TaskIntent.pursuing,
  TaskCondition condition = TaskCondition.ready,
  Repeat repeat = Repeat.none,
  List<int> weekdays = const [],
  DateTime? dueAt,
  DateTime? lastCompletedAt,
}) {
  final updated = updatedAt ?? now;
  return KosmosTask(
    id: id,
    title: id,
    createdAt: updated,
    updatedAt: updated,
    intent: intent,
    condition: condition,
    repeat: repeat,
    weekdays: weekdays,
    dueAt: dueAt,
    lastCompletedAt: lastCompletedAt,
  );
}

KosmosEvent completed(String taskId, DateTime at) => KosmosEvent(
      id: 'e-$taskId-${at.toIso8601String()}',
      taskId: taskId,
      type: KosmosEventType.completed,
      timestamp: at,
    );

AttentionResult assess(List<KosmosTask> tasks, [List<KosmosEvent> events = const []]) =>
    const AttentionEngine().assess(tasks, HabitStats(events), now);

void main() {
  group('eligibility', () {
    test('keeps the original intent and condition rules', () {
      final result = assess([
        task('ready'),
        task('active', condition: TaskCondition.active),
        task('parked', intent: TaskIntent.parked),
        task('blocked', condition: TaskCondition.blocked),
        task('waiting', condition: TaskCondition.waiting),
      ]);
      expect(result.ranked.map((a) => a.task.id).toSet(), {'ready', 'active'});
      expect(result.excluded.length, 3);
    });

    test('recurring task done today is excluded', () {
      final result = assess([
        task('habit', repeat: Repeat.daily, lastCompletedAt: now),
      ]);
      expect(result.ranked, isEmpty);
      expect(result.excluded.single.exclusion, 'Done for today.');
    });

    test('weekly task is excluded on days it is not scheduled', () {
      final result = assess([
        task('mon-wed', repeat: Repeat.weekly, weekdays: const [1, 3]),
        task('fri', repeat: Repeat.weekly, weekdays: const [5]),
      ]);
      expect(result.ranked.single.task.id, 'fri');
      expect(result.excluded.single.exclusion, 'Not scheduled today.');
    });
  });

  group('ranking', () {
    test('overdue work outranks merely stale work', () {
      final result = assess([
        task('stale', updatedAt: now.subtract(const Duration(days: 10))),
        task('overdue', dueAt: DateTime(2026, 11, 25)),
      ]);
      expect(result.next!.task.id, 'overdue');
      expect(result.next!.factors.first.reason, contains('Overdue'));
    });

    test('in-progress work gets momentum', () {
      final result = assess([
        task('idle'),
        task('going', condition: TaskCondition.active),
      ]);
      expect(result.next!.task.id, 'going');
    });

    test('ties fall back to oldest update, then id', () {
      final result = assess([
        task('b', updatedAt: now),
        task('a', updatedAt: now),
        task('older', updatedAt: now),
      ]);
      expect(result.ranked.map((a) => a.task.id).toList(), ['a', 'b', 'older']);
    });
  });

  group('habits', () {
    test('learns the usual time and boosts the task near it', () {
      final habit = task('run', repeat: Repeat.daily);
      final events = [
        for (final day in [24, 25, 26]) completed('run', DateTime(2026, 11, day, 8, 10)),
      ];
      final result = assess([habit], events);
      final reasons = result.next!.factors.map((f) => f.reason);
      expect(reasons, contains('You usually do this around 08:10.'));
    });

    test('needs at least three completions before assuming a habit', () {
      final stats = HabitStats([
        completed('run', DateTime(2026, 11, 25, 8)),
        completed('run', DateTime(2026, 11, 26, 8)),
      ]);
      expect(stats.usualHour('run'), isNull);
    });

    test('streak counts consecutive scheduled days and survives an open today', () {
      final habit = task('run', repeat: Repeat.daily);
      final stats = HabitStats([
        for (final day in [23, 24, 25, 26]) completed('run', DateTime(2026, 11, day, 8)),
      ]);
      expect(stats.streak(habit, now), 4);
    });

    test('a missed scheduled day breaks the streak', () {
      final habit = task('run', repeat: Repeat.daily);
      final stats = HabitStats([
        completed('run', DateTime(2026, 11, 22, 8)),
        completed('run', DateTime(2026, 11, 24, 8)),
        completed('run', DateTime(2026, 11, 25, 8)),
        completed('run', DateTime(2026, 11, 26, 8)),
      ]);
      expect(stats.streak(habit, now), 3);
    });

    test('weekly streaks skip days that are not scheduled', () {
      // Scheduled Mon/Wed/Fri. Fri 27 is open, so count Wed 25 and Mon 23.
      final habit = task('gym', repeat: Repeat.weekly, weekdays: const [1, 3, 5]);
      final stats = HabitStats([
        completed('gym', DateTime(2026, 11, 23, 18)),
        completed('gym', DateTime(2026, 11, 25, 18)),
      ]);
      expect(stats.streak(habit, now), 2);
    });
  });
}
