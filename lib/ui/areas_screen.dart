import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/enums.dart';
import '../models/kosmos_task.dart';
import 'task_detail_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class AreasScreen extends StatelessWidget {
  const AreasScreen({super.key, required this.store});

  final KosmosStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = store.now;
        final sections = <Widget>[];

        for (final area in Area.values) {
          final tasks = [
            for (final t in store.tasks)
              if (t.area == area && t.intent != TaskIntent.dropped) t,
          ]..sort(_byStatusThenAge);
          if (tasks.isEmpty) continue;

          sections.add(SectionLabel('${area.label.toUpperCase()} · ${tasks.length}'));
          for (final task in tasks) {
            sections.add(TaskTile(
              task: task,
              subtitle: taskSummaryLine(task, now),
              onTap: () => openTask(context, store, task.id),
            ));
          }
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              children: [
                Text(
                  'Areas',
                  style: Theme.of(context)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (sections.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text(
                      'Everything you track will be grouped here by area.',
                      style: TextStyle(color: kMuted),
                    ),
                  )
                else
                  ...sections,
              ],
            ),
          ),
        );
      },
    );
  }

  static int _byStatusThenAge(KosmosTask a, KosmosTask b) {
    int rank(KosmosTask t) => switch (t.intent) {
          TaskIntent.pursuing => 0,
          TaskIntent.parked => 1,
          TaskIntent.completed => 2,
          TaskIntent.dropped => 3,
        };
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    return a.createdAt.compareTo(b.createdAt);
  }
}
