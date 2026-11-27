import 'package:flutter/material.dart';

import '../data/store.dart';
import '../logic/attention_engine.dart';
import '../models/enums.dart';
import '../models/kosmos_task.dart';
import '../util/format.dart';
import 'theme.dart';

IconData areaIcon(Area area) => switch (area) {
      Area.general => Icons.inbox_outlined,
      Area.workout => Icons.fitness_center,
      Area.business => Icons.work_outline,
      Area.portfolio => Icons.folder_special_outlined,
      Area.notebook => Icons.edit_note,
    };

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          color: kMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.6,
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color = kMuted});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.fraction, {super.key});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: fraction,
        minHeight: 8,
        backgroundColor: kBorder,
        color: kGreen,
      ),
    );
  }
}

/// Shows the strongest reasons behind a ranking, so the choice is never a
/// black box.
class ReasonList extends StatelessWidget {
  const ReasonList(this.factors, {super.key, this.max = 3});

  final List<ScoreFactor> factors;
  final int max;

  @override
  Widget build(BuildContext context) {
    if (factors.isEmpty) {
      return const Text(
        'Nothing pressing. Pick it up whenever you like.',
        style: TextStyle(color: kMuted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final factor in factors.take(max))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2, right: 8),
                  child: Icon(Icons.arrow_right, size: 18, color: kBlue),
                ),
                Expanded(child: Text(factor.reason)),
              ],
            ),
          ),
      ],
    );
  }
}

class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.subtitle,
    required this.onTap,
    this.leading,
  });

  final KosmosTask task;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: leading ?? Icon(areaIcon(task.area), color: kMuted),
        title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: kMuted),
        ),
        trailing: const Icon(Icons.chevron_right, color: kMuted),
      ),
    );
  }
}

/// One line describing a task's state, used in lists.
String taskSummaryLine(KosmosTask task, DateTime now) {
  final parts = <String>[];

  if (task.intent == TaskIntent.completed) {
    parts.add('Completed');
  } else if (task.intent == TaskIntent.parked) {
    parts.add('Parked');
  } else if (task.condition != TaskCondition.ready) {
    parts.add(task.condition.name);
  }

  switch (task.repeat) {
    case Repeat.none:
      break;
    case Repeat.daily:
      parts.add('Daily');
    case Repeat.weekly:
      final days = [...task.weekdays]..sort();
      parts.add('Weekly ${days.map(weekdayShort).join(' ')}'.trim());
  }

  if (task.checklist.isNotEmpty) {
    final done = task.checklist.where((c) => c.done).length;
    parts.add('$done/${task.checklist.length} steps');
  } else if (task.target != null) {
    final unit = task.unit == null ? '' : ' ${task.unit}';
    parts.add(
        '${formatNumber(task.progress)} / ${formatNumber(task.target!)}$unit');
  }

  final due = task.dueAt;
  if (due != null) parts.add('Due ${formatDay(due)}');

  return parts.isEmpty ? task.area.label : parts.join(' · ');
}

/// Completes a task and offers an undo, since taps on a phone are easy to
/// get wrong.
void completeWithUndo(BuildContext context, KosmosStore store, KosmosTask task) {
  store.completeTask(task.id);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text('Completed “${task.title}”'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => store.undoComplete(task.id),
      ),
    ),
  );
}
