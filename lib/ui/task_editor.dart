import 'package:flutter/material.dart';

import '../data/store.dart';
import '../models/enums.dart';
import '../models/kosmos_task.dart';
import '../util/format.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> showTaskEditor(
  BuildContext context,
  KosmosStore store, {
  KosmosTask? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => TaskEditor(store: store, existing: existing),
  );
}

class TaskEditor extends StatefulWidget {
  const TaskEditor({super.key, required this.store, this.existing});

  final KosmosStore store;
  final KosmosTask? existing;

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _description =
      TextEditingController(text: widget.existing?.description ?? '');
  late final TextEditingController _target = TextEditingController(
      text: widget.existing?.target == null
          ? ''
          : formatNumber(widget.existing!.target!));
  late final TextEditingController _unit =
      TextEditingController(text: widget.existing?.unit ?? '');
  late final TextEditingController _checklist = TextEditingController(
      text: widget.existing?.checklist.map((c) => c.text).join('\n') ?? '');

  late Area _area = widget.existing?.area ?? Area.general;
  late Repeat _repeat = widget.existing?.repeat ?? Repeat.none;
  late Set<int> _weekdays = {...?widget.existing?.weekdays};
  late DateTime? _due = widget.existing?.dueAt;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _target.dispose();
    _unit.dispose();
    _checklist.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) setState(() => _due = picked);
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give it a title.');
      return;
    }
    if (_repeat == Repeat.weekly && _weekdays.isEmpty) {
      setState(() => _error = 'Pick at least one weekday.');
      return;
    }

    final description = _description.text.trim();
    final unit = _unit.text.trim();
    final target = double.tryParse(_target.text.trim().replaceAll(',', '.'));
    final lines = [
      for (final line in _checklist.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final weekdays = _repeat == Repeat.weekly ? (_weekdays.toList()..sort()) : <int>[];

    final existing = widget.existing;
    if (existing == null) {
      widget.store.createTask(
        title: title,
        area: _area,
        description: description.isEmpty ? null : description,
        repeat: _repeat,
        weekdays: weekdays,
        dueAt: _due,
        target: target,
        unit: unit.isEmpty ? null : unit,
        checklist: lines,
      );
    } else {
      // Keep the ticked state of checklist lines whose text did not change.
      final wasDone = {for (final c in existing.checklist) c.text: c.done};
      widget.store.editTask(existing.copyWith(
        title: title,
        area: _area,
        description: description.isEmpty ? null : description,
        repeat: _repeat,
        weekdays: weekdays,
        dueAt: _due,
        target: target,
        unit: unit.isEmpty ? null : unit,
        checklist: [
          for (final line in lines)
            ChecklistEntry(text: line, done: wasDone[line] ?? false),
        ],
      ));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.of(context).viewInsets.bottom;
    final editing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              editing ? 'Edit task' : 'New task',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: !editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final area in Area.values)
                  ChoiceChip(
                    avatar: Icon(areaIcon(area), size: 16),
                    label: Text(area.label),
                    selected: _area == area,
                    onSelected: (_) => setState(() => _area = area),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _description,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Description (optional)'),
            ),
            const SizedBox(height: 18),
            const Text('Repeats', style: TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            SegmentedButton<Repeat>(
              segments: const [
                ButtonSegment(value: Repeat.none, label: Text('Once')),
                ButtonSegment(value: Repeat.daily, label: Text('Daily')),
                ButtonSegment(value: Repeat.weekly, label: Text('Weekly')),
              ],
              selected: {_repeat},
              onSelectionChanged: (selection) =>
                  setState(() => _repeat = selection.first),
            ),
            if (_repeat == Repeat.weekly) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      label: Text(weekdayShort(day)),
                      selected: _weekdays.contains(day),
                      onSelected: (on) => setState(() {
                        if (on) {
                          _weekdays.add(day);
                        } else {
                          _weekdays.remove(day);
                        }
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDue,
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                        _due == null ? 'No due date' : 'Due ${formatDay(_due!)}'),
                  ),
                ),
                if (_due != null)
                  IconButton(
                    tooltip: 'Clear due date',
                    onPressed: () => setState(() => _due = null),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _target,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Target (optional)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: const InputDecoration(
                        labelText: 'Unit, e.g. reps, km'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _checklist,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Checklist (one item per line)',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
