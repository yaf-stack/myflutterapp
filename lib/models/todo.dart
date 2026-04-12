enum TodoPriority { low, medium, high }

class Todo {
  Todo({
    String? id,
    int? notificationId,
    required this.title,
    required this.dueDateTime,
    this.priority = TodoPriority.medium,
    this.isCompleted = false,
    this.alarmTriggered = false,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        notificationId =
            notificationId ?? DateTime.now().microsecondsSinceEpoch.remainder(1 << 31);

  final String id;
  final int notificationId;
  final String title;
  DateTime dueDateTime;
  TodoPriority priority;
  bool isCompleted;
  bool alarmTriggered;

  factory Todo.fromJson(Map<String, dynamic> json) {
    final priorityIndex = (json['priority'] as int?) ?? 1;
    final safePriorityIndex = priorityIndex.clamp(0, TodoPriority.values.length - 1);
    return Todo(
      id: json['id'] as String?,
      notificationId: (json['notificationId'] as num?)?.toInt(),
      title: json['title'] as String? ?? '',
      dueDateTime: DateTime.parse(json['dueDateTime'] as String),
      priority: TodoPriority.values[safePriorityIndex],
      isCompleted: json['isCompleted'] as bool? ?? false,
      alarmTriggered: json['alarmTriggered'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'notificationId': notificationId,
      'title': title,
      'dueDateTime': dueDateTime.toIso8601String(),
      'priority': priority.index,
      'isCompleted': isCompleted,
      'alarmTriggered': alarmTriggered,
    };
  }

  String get priorityLabel {
    switch (priority) {
      case TodoPriority.low:
        return 'Low';
      case TodoPriority.medium:
        return 'Medium';
      case TodoPriority.high:
        return 'High';
    }
  }
}
