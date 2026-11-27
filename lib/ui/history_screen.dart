import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/kosmos_event.dart';
import '../util/format.dart';
import 'theme.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.store});

  final KosmosStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = store.now;
        final titles = {for (final t in store.tasks) t.id: t.title};
        final events = store.events.reversed.take(200).toList();

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                Text(
                  'History',
                  style: Theme.of(context)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Everything Kosmos learns your habits from.',
                  style: TextStyle(color: kMuted),
                ),
                const SizedBox(height: 16),
                if (events.isEmpty)
                  const Text('Nothing yet.', style: TextStyle(color: kMuted)),
                for (final e in events)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(_icon(e.type), color: kMuted),
                    title: Text(titles[e.taskId] ?? 'Task'),
                    subtitle: Text(
                      e.description ?? e.type.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kMuted),
                    ),
                    trailing: Text(
                      '${relativeDay(e.timestamp, now)}\n${formatTime(e.timestamp)}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static IconData _icon(KosmosEventType type) => switch (type) {
        KosmosEventType.created => Icons.add_circle_outline,
        KosmosEventType.changed => Icons.edit_outlined,
        KosmosEventType.started => Icons.play_arrow_outlined,
        KosmosEventType.paused => Icons.pause_circle_outline,
        KosmosEventType.resumed => Icons.play_circle_outline,
        KosmosEventType.completed => Icons.check_circle_outline,
        KosmosEventType.parked => Icons.bookmark_border,
        KosmosEventType.unparked => Icons.bookmark_remove_outlined,
        KosmosEventType.noteAdded => Icons.sticky_note_2_outlined,
        KosmosEventType.progressLogged => Icons.trending_up,
        KosmosEventType.checklistToggled => Icons.checklist,
      };
}
