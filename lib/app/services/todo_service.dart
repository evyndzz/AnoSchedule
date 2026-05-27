import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/app/data/repositories/todo_repository.dart';
import 'package:anoschedule/app/services/notification_service.dart';
import 'package:anoschedule/app/utils/show_snack_bar.dart';
import 'package:anoschedule/main.dart';

class TodoService {
  final TodoRepository _todoRepo;
  final NotificationService _notificationService;

  TodoService({
    required TodoRepository todoRepo,
    required NotificationService notificationService,
  }) : _todoRepo = todoRepo,
       _notificationService = notificationService;

  // ==================== CREATE ====================

  Future<Todos> createTodo({
    required Tasks task,
    required String title,
    required String description,
    required String timeString,
    required bool pinned,
    required Priority priority,
    required List<String> tags,
    required int currentTodoCount,
    Todos? parent,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    final date = _parseDate(timeString);

    final todo = await _todoRepo.create(
      name: title,
      description: description,
      completedTime: date,
      fix: pinned,
      priority: priority,
      tags: tags,
      index: currentTodoCount,
      task: task,
      parent: parent,
      type: type,
      room: room,
      lecturer: lecturer,
    );

    if (date != null) {
      await _notificationService.scheduleForTodo(todo);
    }

    showSnackBar('todoCreate'.tr);
    return todo;
  }

  Future<List<Todos>> createTodoBatch(List<Map<String, dynamic>> todoDataList) async {
    final List<Map<String, dynamic>> processedList = [];

    for (final data in todoDataList) {
      final dynamic timeData = data['time'];
      final DateTime? date = timeData is DateTime
          ? timeData
          : (timeData is String ? _parseDate(timeData) : null);

      processedList.add({
        'task': data['task'],
        'name': data['name'],
        'description': data['description'],
        'completedTime': date,
        'fix': data['fix'],
        'priority': data['priority'],
        'tags': data['tags'],
        'index': data['index'],
        'parent': data['parent'],
        'type': data['type'],
        'room': data['room'],
        'lecturer': data['lecturer'],
      });
    }

    final todos = await _todoRepo.createBatch(processedList);

    for (final todo in todos) {
      if (todo.todoCompletedTime != null && todo.type != TodoType.meeting) {
        await _notificationService.scheduleForTodo(todo);
      }
    }

    showSnackBar('todoCreate'.tr);
    return todos;
  }

  // ==================== UPDATE ====================

  Future<void> updateTodo({
    required Todos todo,
    required Tasks task,
    required String title,
    required String description,
    required String timeString,
    required bool pinned,
    required Priority priority,
    required List<String> tags,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    final date = _parseDate(timeString);

    await _todoRepo.updateFields(
      todo: todo,
      name: title,
      description: description,
      completedTime: date,
      fix: pinned,
      priority: priority,
      tags: tags,
      task: task,
      type: type,
      room: room,
      lecturer: lecturer,
    );

    if (date != null) {
      await _notificationService.reschedule(todo);
    } else {
      await _notificationService.cancel(todo.id);
    }

    showSnackBar('updateTodo'.tr);
  }

  Future<void> updateTodoStatus(Todos todo) async {
    await _todoRepo.update(todo);

    final completedTime = todo.todoCompletedTime;

    if (todo.status == TodoStatus.done || todo.status == TodoStatus.cancelled) {
      await _notificationService.cancel(todo.id);
    } else if (completedTime != null) {
      await _notificationService.scheduleForTodo(todo);
    } else {
      await _notificationService.cancel(todo.id);
    }
  }

  Future<void> updateStatusWithSubtasks(Todos todo, TodoStatus status) async {
    await _todoRepo.updateStatusWithSubtasks(parentTodo: todo, status: status);

    final allIds = await _collectSubtreeIds(todo);

    if (status.isCompleted) {
      await _notificationService.cancelBatch(allIds.toList());
    } else {
      for (final id in allIds) {
        final todoItem = await _todoRepo.getById(id);
        if (todoItem != null && todoItem.todoCompletedTime != null) {
          await _notificationService.scheduleForTodo(todoItem);
        }
      }
    }
  }

  // ==================== MOVE ====================

  Future<void> moveTodos({
    required List<Todos> todos,
    required Tasks task,
  }) async {
    if (todos.isEmpty) return;

    final todosCopy = List<Todos>.from(todos);
    final allIds = <int>{};

    for (final root in todosCopy) {
      final subtreeIds = await _collectSubtreeIds(root);
      allIds.addAll(subtreeIds);
    }

    if (allIds.isEmpty) return;

    await _todoRepo.moveToTask(todoIds: allIds, task: task);
    showSnackBar('updateTodo'.tr);
  }

  Future<void> moveTodosToParent({
    required List<Todos> rootTodos,
    required Todos? newParent,
  }) async {
    if (rootTodos.isEmpty) return;

    final rootTodosCopy = List<Todos>.from(rootTodos);
    final allIds = <int>{};
    final newTask = newParent?.task.value;

    for (final root in rootTodosCopy) {
      final subtreeIds = await _collectSubtreeIds(root);
      allIds.addAll(subtreeIds);
    }

    if (allIds.isEmpty) return;

    await _todoRepo.moveToParent(
      todoIds: allIds,
      newParent: newParent,
      newTask: newTask,
    );

    showSnackBar('updateTodo'.tr);
  }

  // ==================== DELETE ====================

  Future<void> deleteTodos(List<Todos> todos) async {
    if (todos.isEmpty) return;

    final todosCopy = List<Todos>.from(todos);
    final allIds = <int>{};

    for (final root in todosCopy) {
      final subtreeIds = await _collectSubtreeIds(root);
      allIds.addAll(subtreeIds);
    }

    if (allIds.isEmpty) return;

    await _notificationService.cancelBatch(allIds.toList());
    await _todoRepo.deleteBatch(allIds);

    showSnackBar('todoDelete'.tr);
  }

  // ==================== HELPERS ====================

  DateTime? _parseDate(String timeString) {
    if (timeString.isEmpty) return null;

    try {
      return timeformat.value == '12'
          ? DateFormat.yMMMEd(locale.languageCode).add_jm().parse(timeString)
          : DateFormat.yMMMEd(locale.languageCode).add_Hm().parse(timeString);
    } catch (e) {
      debugPrint('Error parsing date: $e');
      return null;
    }
  }

  Future<Set<int>> _collectSubtreeIds(Todos root) async {
    final ids = <int>{};
    final stack = <Todos>[root];

    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (!ids.add(node.id)) continue;

      final children = await _todoRepo.getChildren(node.id);
      for (final child in children) {
        if (!ids.contains(child.id)) {
          stack.add(child);
        }
      }
    }

    return ids;
  }

  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }

  // ==================== COUNTERS ====================

  int countForTask(Tasks task, List<Todos> allTodos) {
    return allTodos
        .where((t) => t.task.value?.id == task.id && t.parent.value == null)
        .length;
  }

  int countCompletedForTask(Tasks task, List<Todos> allTodos) {
    return allTodos
        .where(
          (t) =>
              t.task.value?.id == task.id &&
              t.status.isCompleted &&
              t.parent.value == null,
        )
        .length;
  }

  int countAll(List<Todos> allTodos) {
    return allTodos
        .where((t) => t.task.value?.archive == false && t.parent.value == null)
        .length;
  }

  int countAllCompleted(List<Todos> allTodos) {
    return allTodos
        .where(
          (t) =>
              t.task.value?.archive == false &&
              t.status.isCompleted &&
              t.parent.value == null,
        )
        .length;
  }

  int countForCalendar(DateTime date, List<Todos> allTodos) {
    return allTodos.where((todo) {
      final completedTime = todo.todoCompletedTime;
      return todo.status == TodoStatus.active &&
          completedTime != null &&
          todo.task.value?.archive == false &&
          todo.parent.value == null &&
          _isSameDay(date, completedTime);
    }).length;
  }

  int countForParent(Todos parent, List<Todos> allTodos) {
    return allTodos.where((t) => t.parent.value?.id == parent.id).length;
  }

  int countCompletedForParent(Todos parent, List<Todos> allTodos) {
    return allTodos
        .where((t) => t.parent.value?.id == parent.id && t.status.isCompleted)
        .length;
  }

  // ==================== FILTERS ====================

  List<Todos> filterTodos({
    required List<Todos> allTodos,
    required TodoStatus? statusFilter,
    String searchQuery = '',
    DateTime? selectedDay,
    Tasks? task,
    Todos? parent,
    TodoType? type,
  }) {
    final contextCount = [
      selectedDay,
      task,
      parent,
    ].where((c) => c != null).length;

    if (contextCount > 1) {
      throw ArgumentError(
        'Specify only one context: selectedDay, task, or parent.',
      );
    }

    final isRootMode = contextCount == 0;
    final lowerQuery = searchQuery.trim().toLowerCase();

    return allTodos.where((todo) {
      if (statusFilter != null && todo.status != statusFilter) {
        return false;
      }

      if (type != null && todo.type != type) {
        return false;
      }

      if (lowerQuery.isNotEmpty) {
        final nameMatch = todo.name.toLowerCase().contains(lowerQuery);
        final descMatch = todo.description.toLowerCase().contains(lowerQuery);
        final tagsMatch = todo.tags.any(
          (tag) => tag.toLowerCase().contains(lowerQuery),
        );

        if (!nameMatch && !descMatch && !tagsMatch) return false;
      }

      if (isRootMode) {
        return todo.parent.value == null;
      } else if (selectedDay != null) {
        final time = todo.todoCompletedTime;
        if (todo.task.value?.archive == true || time == null) return false;

        final startOfDay = DateTime(
          selectedDay.year,
          selectedDay.month,
          selectedDay.day,
        );
        final endOfDay = startOfDay.add(const Duration(days: 1));

        return time.isAfter(startOfDay) && time.isBefore(endOfDay);
      } else if (task != null) {
        return todo.task.value?.id == task.id && todo.parent.value == null;
      } else if (parent != null) {
        return todo.parent.value?.id == parent.id;
      }

      return false;
    }).toList();
  }
}
