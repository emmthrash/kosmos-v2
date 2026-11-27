import 'package:flutter/material.dart';

import '../data/store.dart';
import '../logic/attention_engine.dart';
import '../models/enums.dart';
import '../models/kosmos_task.dart';
import '../util/dates.dart';
import '../util/format.dart';
import 'task_detail_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.store});

  final KosmosStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = store.now;
        final result = store.assess();
        final next = result.next;
        final queue = result.ranked.skip(1).toList();
        final doneToday = [
          for (final t in store.tasks)
            if (t.lastCompletedAt != null && sameDay(t.lastCompletedAt!, now))
              t,
        ];
        final notNow = [
          for (final a in result.excluded)
            if (_showInNotNow(a.task, now)) a,
        ];

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              children: [
                const Text(
                  'KOSMOS',
                  style: TextStyle(
                    color: kCrimson,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  formatDay(now),
                  style: Theme.of(context)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(result.summary, style: const TextStyle(color: kMuted)),
                if (store.saveError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Could not save your latest changes: ${store.saveError}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SectionLabel('NEXT UP'),
                if (next == null)
                  _EmptyToday(hasTasks: store.tasks.isNotEmpty)
                else
                  _NextCard(assessment: next, store: store),
                if (queue.isNotEmpty) ...[
                  const SectionLabel('ALSO TODAY'),
                  for (final a in queue)
                    TaskTile(
                      task: a.task,
                      subtitle: a.factors.isEmpty
                          ? taskSummaryLine(a.task, now)
                          : a.factors.first.reason,
                      onTap: () => openTask(context, store, a.task.id),
                      leading: IconButton(
                        tooltip: 'Mark done',
                        icon: const Icon(Icons.radio_button_unchecked),
                        onPressed: () =>
                            completeWithUndo(context, store, a.task),
                      ),
                    ),
                ],
                if (doneToday.isNotEmpty) ...[
                  SectionLabel('DONE TODAY · ${doneToday.length}'),
                  for (final t in doneToday)
                    TaskTile(
                      task: t,
                      subtitle: taskSummaryLine(t, now),
                      onTap: () => openTask(context, store, t.id),
                      leading: const Icon(Icons.check_circle, color: kGreen),
                    ),
                ],
                if (notNow.isNotEmpty) ...[
                  const SectionLabel('NOT NOW'),
                  Card(
                    child: ExpansionTile(
                      shape: const Border(),
                      collapsedShape: const Border(),
                      title: Text('${notNow.length} set aside or not due'),
                      children: [
                        for (final a in notNow)
                          ListTile(
                            dense: true,
                            onTap: () => openTask(context, store, a.task.id),
                            title: Text(a.task.title),
                            subtitle: Text(
                              a.exclusion ?? '',
                              style: const TextStyle(color: kMuted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static bool _showInNotNow(KosmosTask task, DateTime now) {
    if (task.intent == TaskIntent.parked) return true;
    return task.intent == TaskIntent.pursuing && !task.isDoneOn(now);
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({required this.assessment, required this.store});

  final TaskAssessment assessment;
  final KosmosStore store;

  @override
  Widget build(BuildContext context) {
    final task = assessment.task;
    final fraction = task.progressFraction;
    final description = task.description;
    final active = task.condition == TaskCondition.active;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => openTask(context, store, task.id),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(areaIcon(task.area), size: 16, color: kMuted),
                  const SizedBox(width: 6),
                  Text(task.area.label,
                      style: const TextStyle(color: kMuted)),
                  const Spacer(),
                  Pill(active ? 'IN PROGRESS' : 'READY',
                      color: active ? kGreen : kBlue),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                task.title,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(description, style: const TextStyle(color: kMuted)),
              ],
              if (fraction != null) ...[
                const SizedBox(height: 14),
                ProgressBar(fraction),
              ],
              const SizedBox(height: 16),
              ReasonList(assessment.factors),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () => completeWithUndo(context, store, task),
                    icon: const Icon(Icons.check),
                    label: const Text('Done'),
                  ),
                  OutlinedButton(
                    onPressed: () => active
                        ? store.pauseTask(task.id)
                        : store.startTask(task.id),
                    child: Text(active ? 'Pause' : 'Start'),
                  ),
                  TextButton(
                    onPressed: () => store.parkTask(task.id),
                    child: const Text('Park'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.hasTasks});

  final bool hasTasks;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          hasTasks
              ? 'Nothing needs you right now. Enjoy the quiet, or add something new.'
              : 'Nothing here yet. Tap New to add your first task.',
          style: const TextStyle(color: kMuted),
        ),
      ),
    );
  }
}
