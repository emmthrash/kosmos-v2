import 'dart:math' as math;

import '../models/enums.dart';
import '../models/kosmos_task.dart';
import '../util/dates.dart';
import '../util/format.dart';
import 'habit_stats.dart';

/// One human-readable reason a task is ranked where it is.
class ScoreFactor {
  const ScoreFactor(this.reason, this.points);

  final String reason;
  final double points;
}

class TaskAssessment {
  const TaskAssessment.eligible(this.task, this.factors)
      : eligible = true,
        exclusion = null;

  const TaskAssessment.excluded(this.task, this.exclusion)
      : eligible = false,
        factors = const [];

  final KosmosTask task;
  final bool eligible;

  /// Why it ranks where it does, strongest reason first.
  final List<ScoreFactor> factors;

  /// Why the task is not up for attention right now (null when eligible).
  final String? exclusion;

  double get score => factors.fold(0.0, (sum, f) => sum + f.points);
}

class AttentionResult {
  AttentionResult({
    required List<TaskAssessment> ranked,
    required List<TaskAssessment> excluded,
  })  : ranked = List.unmodifiable(ranked),
        excluded = List.unmodifiable(excluded);

  /// Eligible tasks, best first.
  final List<TaskAssessment> ranked;
  final List<TaskAssessment> excluded;

  TaskAssessment? get next => ranked.isEmpty ? null : ranked.first;

  String get summary => ranked.isEmpty
      ? 'Nothing needs you right now.'
      : '${ranked.length} ready for you today.';
}

/// Decides what deserves attention. It keeps the original "explain every
/// decision" idea, but ranks with transparent score factors (due dates,
/// schedule, learned habits, streaks, staleness) instead of only picking the
/// least recently updated task.
class AttentionEngine {
  const AttentionEngine();

  AttentionResult assess(
    Iterable<KosmosTask> tasks,
    HabitStats stats,
    DateTime now,
  ) {
    final ranked = <TaskAssessment>[];
    final excluded = <TaskAssessment>[];

    for (final task in tasks) {
      final assessment = _assessOne(task, stats, now);
      (assessment.eligible ? ranked : excluded).add(assessment);
    }

    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byAge = a.task.updatedAt.compareTo(b.task.updatedAt);
      if (byAge != 0) return byAge;
      return a.task.id.compareTo(b.task.id);
    });

    return AttentionResult(ranked: ranked, excluded: excluded);
  }

  TaskAssessment _assessOne(KosmosTask task, HabitStats stats, DateTime now) {
    if (task.intent != TaskIntent.pursuing) {
      return TaskAssessment.excluded(
          task, 'Not eligible: it is ${task.intent.name}.');
    }
    if (task.condition != TaskCondition.ready &&
        task.condition != TaskCondition.active) {
      return TaskAssessment.excluded(
          task, 'Not eligible: it is ${task.condition.name}.');
    }
    if (task.isDoneOn(now)) {
      return TaskAssessment.excluded(task, 'Done for today.');
    }
    if (!task.isScheduledOn(now)) {
      return TaskAssessment.excluded(task, 'Not scheduled today.');
    }

    final factors = <ScoreFactor>[];
    void add(String reason, double points) =>
        factors.add(ScoreFactor(reason, points));

    if (task.condition == TaskCondition.active) {
      add('Already in progress.', 30);
    }

    final due = task.dueAt;
    if (due != null) {
      final daysUntil = daysBetween(now, due);
      if (daysUntil < 0) {
        final late = -daysUntil;
        add('Overdue by ${plural(late, 'day')}.', 40 + math.min(late, 5) * 4.0);
      } else if (daysUntil == 0) {
        add('Due today.', 30);
      } else if (daysUntil <= 2) {
        add('Due in ${plural(daysUntil, 'day')}.', 15);
      }
    }

    if (task.isRecurring) {
      add('Scheduled for today.', 20);

      final usual = stats.usualHour(task.id);
      if (usual != null) {
        final nowHour = now.hour + now.minute / 60;
        final label = formatClock(usual);
        if ((nowHour - usual).abs() <= 1.5) {
          add('You usually do this around $label.', 25);
        } else if (nowHour > usual + 1.5) {
          add('You usually do this by $label. It is still open.', 15);
        }
      }

      final streak = stats.streak(task, now);
      if (streak >= 3) {
        add('Protect your streak of $streak.', 15);
      }
    }

    final untouched = daysBetween(task.updatedAt, now);
    if (untouched >= 1) {
      add(
        untouched == 1
            ? 'Untouched since yesterday.'
            : 'Untouched for $untouched days.',
        math.min(untouched, 14) * 1.5,
      );
    }

    factors.sort((a, b) => b.points.compareTo(a.points));
    return TaskAssessment.eligible(task, factors);
  }
}
