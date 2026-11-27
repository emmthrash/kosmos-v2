import '../util/dates.dart';
import 'enums.dart';

class ChecklistEntry {
  const ChecklistEntry({required this.text, this.done = false});

  final String text;
  final bool done;

  ChecklistEntry copyWith({String? text, bool? done}) =>
      ChecklistEntry(text: text ?? this.text, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'text': text, 'done': done};

  factory ChecklistEntry.fromJson(Map<String, dynamic> json) => ChecklistEntry(
        text: json['text'] as String? ?? '',
        done: json['done'] as bool? ?? false,
      );
}

const _keep = Object();

class KosmosTask {
  const KosmosTask({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.area = Area.general,
    this.intent = TaskIntent.pursuing,
    this.condition = TaskCondition.ready,
    this.repeat = Repeat.none,
    this.weekdays = const [],
    this.dueAt,
    this.lastCompletedAt,
    this.unit,
    this.progress = 0,
    this.target,
    this.checklist = const [],
    this.notes = const [],
  });

  final String id;
  final String title;
  final String? description;
  final Area area;
  final DateTime createdAt;
  final DateTime updatedAt;
  final TaskIntent intent;
  final TaskCondition condition;

  /// Recurring tasks come back every day / on [weekdays] instead of being
  /// finished forever.
  final Repeat repeat;

  /// DateTime.weekday values (1 = Monday ... 7 = Sunday), used when weekly.
  final List<int> weekdays;
  final DateTime? dueAt;
  final DateTime? lastCompletedAt;

  /// Optional measurable goal, e.g. 100 "reps" or 5 "km".
  final String? unit;
  final double progress;
  final double? target;
  final List<ChecklistEntry> checklist;
  final List<String> notes;

  bool get isRecurring => repeat != Repeat.none;

  bool isScheduledOn(DateTime day) {
    switch (repeat) {
      case Repeat.none:
      case Repeat.daily:
        return true;
      case Repeat.weekly:
        return weekdays.isEmpty || weekdays.contains(day.weekday);
    }
  }

  /// True when a recurring task was already completed on [day].
  bool isDoneOn(DateTime day) {
    final last = lastCompletedAt;
    return isRecurring && last != null && sameDay(last, day);
  }

  /// 0..1 progress from the checklist or the numeric target, if either exists.
  double? get progressFraction {
    if (checklist.isNotEmpty) {
      return checklist.where((c) => c.done).length / checklist.length;
    }
    final goal = target;
    if (goal != null && goal > 0) {
      return (progress / goal).clamp(0.0, 1.0).toDouble();
    }
    return null;
  }

  /// Nullable fields use a sentinel: leave the argument out to keep the
  /// current value, pass null to clear it.
  KosmosTask copyWith({
    String? title,
    Object? description = _keep,
    Area? area,
    DateTime? updatedAt,
    TaskIntent? intent,
    TaskCondition? condition,
    Repeat? repeat,
    List<int>? weekdays,
    Object? dueAt = _keep,
    Object? lastCompletedAt = _keep,
    Object? unit = _keep,
    double? progress,
    Object? target = _keep,
    List<ChecklistEntry>? checklist,
    List<String>? notes,
  }) {
    return KosmosTask(
      id: id,
      title: title ?? this.title,
      description: identical(description, _keep)
          ? this.description
          : description as String?,
      area: area ?? this.area,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      intent: intent ?? this.intent,
      condition: condition ?? this.condition,
      repeat: repeat ?? this.repeat,
      weekdays: weekdays ?? this.weekdays,
      dueAt: identical(dueAt, _keep) ? this.dueAt : dueAt as DateTime?,
      lastCompletedAt: identical(lastCompletedAt, _keep)
          ? this.lastCompletedAt
          : lastCompletedAt as DateTime?,
      unit: identical(unit, _keep) ? this.unit : unit as String?,
      progress: progress ?? this.progress,
      target: identical(target, _keep) ? this.target : target as double?,
      checklist: checklist ?? this.checklist,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'area': area.name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'intent': intent.name,
        'condition': condition.name,
        'repeat': repeat.name,
        'weekdays': weekdays,
        'dueAt': dueAt?.toIso8601String(),
        'lastCompletedAt': lastCompletedAt?.toIso8601String(),
        'unit': unit,
        'progress': progress,
        'target': target,
        'checklist': [for (final c in checklist) c.toJson()],
        'notes': notes,
      };

  factory KosmosTask.fromJson(Map<String, dynamic> json) {
    DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final created = date(json['createdAt']) ?? DateTime.now();
    return KosmosTask(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled',
      description: json['description'] as String?,
      area: enumByName(Area.values, json['area'], Area.general),
      createdAt: created,
      updatedAt: date(json['updatedAt']) ?? created,
      intent:
          enumByName(TaskIntent.values, json['intent'], TaskIntent.pursuing),
      condition: enumByName(
          TaskCondition.values, json['condition'], TaskCondition.ready),
      repeat: enumByName(Repeat.values, json['repeat'], Repeat.none),
      weekdays: [
        for (final d in (json['weekdays'] as List? ?? const []))
          (d as num).toInt(),
      ],
      dueAt: date(json['dueAt']),
      lastCompletedAt: date(json['lastCompletedAt']),
      unit: json['unit'] as String?,
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      target: (json['target'] as num?)?.toDouble(),
      checklist: [
        for (final c in (json['checklist'] as List? ?? const []))
          ChecklistEntry.fromJson(Map<String, dynamic>.from(c as Map)),
      ],
      notes: [
        for (final n in (json['notes'] as List? ?? const [])) n.toString(),
      ],
    );
  }
}
