String dayKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

DateTime daysAgo(DateTime date, int count) =>
    DateTime(date.year, date.month, date.day - count);

class Habit {
  Habit({
    required this.id,
    required this.title,
    required this.createdAt,
    this.reminderMinute,
    Set<String> completed = const {},
  }) : completed = Set.unmodifiable(completed);

  final String id;
  final String title;
  final int createdAt;
  final int? reminderMinute;
  final Set<String> completed;

  bool doneOn(DateTime date) => completed.contains(dayKey(date));

  int streak(DateTime today) {
    // Незавершённый сегодняшний день не обрывает вчерашнюю серию.
    var offset = doneOn(today) ? 0 : 1;
    final start = offset;
    while (doneOn(daysAgo(today, offset))) {
      offset++;
    }
    return offset - start;
  }

  Habit edit(String title, int? minute) => Habit(
        id: id,
        title: title,
        createdAt: createdAt,
        reminderMinute: minute,
        completed: completed,
      );

  Habit toggle(DateTime date) {
    final dates = {...completed};
    final key = dayKey(date);
    if (!dates.remove(key)) dates.add(key);
    return Habit(
      id: id,
      title: title,
      createdAt: createdAt,
      reminderMinute: reminderMinute,
      completed: dates,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt,
        'reminderMinute': reminderMinute,
        'completed': completed.toList()..sort(),
      };

  factory Habit.fromJson(Map<String, dynamic> json) => Habit(
        id: json['id'] as String,
        title: json['title'] as String,
        createdAt: json['createdAt'] as int,
        reminderMinute: json['reminderMinute'] as int?,
        completed: (json['completed'] as List<dynamic>? ?? const [])
            .cast<String>()
            .toSet(),
      );
}
