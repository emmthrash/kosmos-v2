import 'enums.dart';

enum KosmosEventType {
  created,
  changed,
  started,
  paused,
  resumed,
  completed,
  parked,
  unparked,
  noteAdded,
  progressLogged,
  checklistToggled,
}

/// One entry in the append-only history. The habit engine learns from the
/// `completed` events.
class KosmosEvent {
  const KosmosEvent({
    required this.id,
    required this.taskId,
    required this.type,
    required this.timestamp,
    this.description,
    this.value,
  });

  final String id;
  final String taskId;
  final KosmosEventType type;
  final DateTime timestamp;
  final String? description;

  /// Numeric payload, e.g. the progress value for `progressLogged`.
  final double? value;

  Map<String, dynamic> toJson() => {
        'id': id,
        'taskId': taskId,
        'type': type.name,
        'timestamp': timestamp.toIso8601String(),
        'description': description,
        'value': value,
      };

  factory KosmosEvent.fromJson(Map<String, dynamic> json) => KosmosEvent(
        id: json['id'] as String,
        taskId: json['taskId'] as String,
        type: enumByName(
            KosmosEventType.values, json['type'], KosmosEventType.changed),
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
            DateTime.now(),
        description: json['description'] as String?,
        value: (json['value'] as num?)?.toDouble(),
      );
}
