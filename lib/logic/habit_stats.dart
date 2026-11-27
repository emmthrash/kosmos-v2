import '../models/enums.dart';
import '../models/kosmos_event.dart';
import '../models/kosmos_task.dart';
import '../util/dates.dart';

/// Learns simple habits from the event history: when a task is usually
/// completed and how many scheduled days in a row it was kept up.
class HabitStats {
  HabitStats(Iterable<KosmosEvent> events) {
    for (final event in events) {
      if (event.type == KosmosEventType.completed) {
        (_completions[event.taskId] ??= <DateTime>[]).add(event.timestamp);
      }
    }
  }

  final Map<String, List<DateTime>> _completions = {};

  int completionCount(String taskId) => _completions[taskId]?.length ?? 0;

  /// Median time of day (hours since midnight) of the most recent
  /// completions, or null until there are at least [minSamples] of them.
  double? usualHour(String taskId, {int minSamples = 3, int window = 14}) {
    final all = _completions[taskId];
    if (all == null || all.length < minSamples) return null;
    final newestFirst = [...all]..sort((a, b) => b.compareTo(a));
    final hours = [
      for (final t in newestFirst.take(window)) t.hour + t.minute / 60,
    ]..sort();
    final mid = hours.length ~/ 2;
    return hours.length.isOdd ? hours[mid] : (hours[mid - 1] + hours[mid]) / 2;
  }

  /// Consecutive scheduled days completed, counting back from today. Today
  /// being unfinished does not break the streak; days the task is not
  /// scheduled on are skipped.
  int streak(KosmosTask task, DateTime now) {
    if (!task.isRecurring) return 0;
    final completedDays = <int>{
      for (final t in _completions[task.id] ?? const <DateTime>[]) dayKey(t),
    };
    if (completedDays.isEmpty) return 0;

    var cursor = startOfDay(now);
    var count = 0;
    for (var i = 0; i < 400; i++) {
      if (task.isScheduledOn(cursor)) {
        if (completedDays.contains(dayKey(cursor))) {
          count++;
        } else if (i > 0) {
          break;
        }
      }
      cursor = addDays(cursor, -1);
    }
    return count;
  }
}
