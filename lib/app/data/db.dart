import 'package:flutter/material.dart';
import 'package:isar_community/isar.dart';

part 'db.g.dart';

@collection
class Settings {
  Id id = Isar.autoIncrement;
  bool onboard = false;
  String? theme = 'system';
  String timeformat = '24';
  bool materialColor = true;
  bool amoledTheme = false;
  bool? isImage = false;
  bool? screenPrivacy = false;
  String? language;
  String firstDay = 'monday';
  String calendarFormat = 'week';
  String defaultScreen = 'categories';
  int snoozeDuration = 10;
  @enumerated
  SortOption allTodosSortOption = SortOption.none;
  @enumerated
  SortOption calendarSortOption = SortOption.none;
  bool autoBackupEnabled = false;
  @enumerated
  AutoBackupFrequency autoBackupFrequency = AutoBackupFrequency.daily;
  DateTime? lastAutoBackupTime;
  int maxAutoBackups = 5;
  String? autoBackupPath;
}

enum SortOption {
  none,
  alphaAsc,
  alphaDesc,
  dateAsc,
  dateDesc,
  dateNotifAsc,
  dateNotifDesc,
  priorityAsc,
  priorityDesc,
  random,
}

enum AutoBackupFrequency { daily, weekly, monthly }

@collection
class Tasks {
  Id id;
  String title;
  String description;
  int taskColor;
  bool archive;
  int? index;
  @enumerated
  SortOption sortOption = SortOption.none;
  String? lecturers;
  String? courseType;
  String? classDay;
  String? classTime;
  String? room;
  String? startDate;

  @Backlink(to: 'task')
  final todos = IsarLinks<Todos>();

  Tasks({
    this.id = Isar.autoIncrement,
    required this.title,
    this.description = '',
    this.archive = false,
    required this.taskColor,
    this.index,
    this.sortOption = SortOption.none,
    this.lecturers = '',
    this.courseType = 'Teori',
    this.classDay = 'Monday',
    this.classTime = '08:00',
    this.room = '',
    this.startDate = '',
  });
}

enum TodoType { assignment, meeting }

enum AttendanceStatus {
  notYet, // belum ditandai
  present, // hadir
  absent, // tidak hadir (alpha)
  excused, // izin/sakit
}

/// Pilihan pengingat deadline sebelum tenggat waktu
enum DeadlineReminder {
  sevenDays, // 7 hari sebelum
  fiveDays, // 5 hari sebelum
  threeDays, // 3 hari sebelum
  oneDay, // 1 hari sebelum
}

@collection
class Todos {
  Id id;
  String name;
  String description;
  DateTime? todoCompletedTime;
  DateTime createdTime;
  DateTime? todoCompletionTime;
  @Deprecated('Use status field instead')
  bool done;
  bool fix;
  @enumerated
  Priority priority;
  @enumerated
  TodoStatus status;
  List<String> tags = [];
  int? index;
  @enumerated
  SortOption childrenSortOption = SortOption.none;
  @enumerated
  TodoType type;
  String? room;
  String? lecturer;
  @enumerated
  AttendanceStatus attendanceStatus;
  List<int> deadlineReminderIndexes;

  final parent = IsarLink<Todos>();

  @Backlink(to: 'parent')
  final children = IsarLinks<Todos>();

  final task = IsarLink<Tasks>();

  Todos({
    this.id = Isar.autoIncrement,
    required this.name,
    this.description = '',
    this.todoCompletedTime,
    this.todoCompletionTime,
    required this.createdTime,
    this.done = false,
    this.fix = false,
    this.priority = Priority.none,
    this.status = TodoStatus.active,
    this.tags = const [],
    this.index,
    this.type = TodoType.assignment,
    this.room = '',
    this.lecturer = '',
    this.attendanceStatus = AttendanceStatus.notYet,
    this.deadlineReminderIndexes = const [],
  });

  /// Helper: konversi indexes ke list enum (ignored by Isar)
  @ignore
  List<DeadlineReminder> get deadlineReminders =>
      deadlineReminderIndexes.map((i) => DeadlineReminder.values[i]).toList();

  @ignore
  set deadlineReminders(List<DeadlineReminder> reminders) {
    deadlineReminderIndexes = reminders.map((r) => r.index).toList();
  }
}

enum Priority {
  high(name: 'highPriority', color: Colors.red),
  medium(name: 'mediumPriority', color: Colors.orange),
  low(name: 'lowPriority', color: Colors.green),
  none(name: 'noPriority');

  const Priority({required this.name, this.color});

  final String name;
  final Color? color;
}

enum TodoStatus {
  active,
  done,
  cancelled;

  bool get isCompleted =>
      this == TodoStatus.done || this == TodoStatus.cancelled;
}
