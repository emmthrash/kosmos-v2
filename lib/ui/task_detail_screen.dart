import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/enums.dart';
import '../models/kosmos_task.dart';
import '../util/format.dart';
import 'task_editor.dart';
import 'theme.dart';
import 'widgets.dart';

void openTask(BuildContext context, KosmosStore store, String taskId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TaskDetailScreen(store: store, taskId: taskId),
    ),
  );
}

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({
    super.key,
    required this.store,
    required this.taskId,
  });

  final KosmosStore store;
  final String taskId;

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _noteController = TextEditingController();

  KosmosStore get store => widget.store;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _addNote() {
    final text = _noteController.text.trim();
    if (text.isEmpty) return;
    store.addNote(widget.taskId, text);
    _noteController.clear();
  }

  Future<void> _confirmDelete(KosmosTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('“${task.title}” and its history will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final navigator = Navigator.of(context);
      store.deleteTask(task.id);
      navigator.pop();
    }
  }

  static double _step(double target) {
    if (target <= 30) return 1;
    if (target <= 300) return 5;
    return 25;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final task = store.taskById(widget.taskId);
        if (task == null) {
          return const Scaffold(
            body: Center(child: Text('This task no longer exists.')),
          );
        }
        final now = store.now;
        final streak = store.habits.streak(task, now);
        final history = store.historyFor(task.id).take(12).toList();
        final description = task.description;

        return Scaffold(
          appBar: AppBar(
            title: Text(task.area.label),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () =>
                    showTaskEditor(context, store, existing: task),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmDelete(task),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    Text(
                      task.title,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      taskSummaryLine(task, now),
                      style: const TextStyle(color: kMuted),
                    ),
                    if (streak > 0) ...[
                      const SizedBox(height: 8),
                      Pill('Streak: $streak', color: kGreen),
                    ],
                    if (description != null && description.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(description),
                    ],
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _actions(context, task, now),
                    ),
                    if (task.checklist.isNotEmpty) ...[
                      const SectionLabel('CHECKLIST'),
                      for (final (i, entry) in task.checklist.indexed)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: entry.done,
                          onChanged: (_) => store.toggleChecklist(task.id, i),
                          title: Text(
                            entry.text,
                            style: TextStyle(
                              color: entry.done ? kMuted : null,
                              decoration:
                                  entry.done ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                    ],
                    if (task.target != null) ...[
                      const SectionLabel('PROGRESS'),
                      _quantity(context, task),
                    ],
                    const SectionLabel('NOTES'),
                    for (final note in task.notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('• $note'),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _noteController,
                            textCapitalization: TextCapitalization.sentences,
                            decoration:
                                const InputDecoration(hintText: 'Add a note'),
                            onSubmitted: (_) => _addNote(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Add note',
                          onPressed: _addNote,
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                    const SectionLabel('HISTORY'),
                    for (final e in history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${relativeDay(e.timestamp, now)} ${formatTime(e.timestamp)} · ${e.description ?? e.type.name}',
                          style: const TextStyle(color: kMuted, fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _actions(BuildContext context, KosmosTask task, DateTime now) {
    final buttons = <Widget>[];

    if (task.intent == TaskIntent.pursuing) {
      if (task.isDoneOn(now)) {
        buttons.add(const Pill('Done today', color: kGreen));
        buttons.add(OutlinedButton(
          onPressed: () => store.undoComplete(task.id),
          child: const Text('Undo'),
        ));
      } else {
        buttons.add(FilledButton.icon(
          onPressed: () => completeWithUndo(context, store, task),
          icon: const Icon(Icons.check),
          label: Text(task.isRecurring ? 'Done for today' : 'Mark done'),
        ));
        if (task.condition == TaskCondition.active) {
          buttons.add(OutlinedButton(
            onPressed: () => store.pauseTask(task.id),
            child: const Text('Pause'),
          ));
        } else if (task.condition == TaskCondition.waiting) {
          buttons.add(OutlinedButton(
            onPressed: () => store.resumeTask(task.id),
            child: const Text('Resume'),
          ));
        } else {
          buttons.add(OutlinedButton(
            onPressed: () => store.startTask(task.id),
            child: const Text('Start'),
          ));
        }
      }
      buttons.add(TextButton(
        onPressed: () => store.parkTask(task.id),
        child: const Text('Park'),
      ));
    } else if (task.intent == TaskIntent.parked) {
      buttons.add(FilledButton(
        onPressed: () => store.unparkTask(task.id),
        child: const Text('Unpark'),
      ));
    } else if (task.intent == TaskIntent.completed) {
      buttons.add(OutlinedButton(
        onPressed: () => store.undoComplete(task.id),
        child: const Text('Reopen'),
      ));
    }
    return buttons;
  }

  Widget _quantity(BuildContext context, KosmosTask task) {
    final target = task.target ?? 0;
    final step = _step(target);
    final unit = task.unit == null ? '' : ' ${task.unit}';
    final fraction = task.progressFraction;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Less',
                  onPressed: task.progress <= 0
                      ? null
                      : () => store.setProgress(
                          task.id, math.max(0, task.progress - step)),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${formatNumber(task.progress)} / ${formatNumber(target)}$unit',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'More',
                  onPressed: () =>
                      store.setProgress(task.id, task.progress + step),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (fraction != null) ...[
              const SizedBox(height: 12),
              ProgressBar(fraction),
            ],
          ],
        ),
      ),
    );
  }
}
