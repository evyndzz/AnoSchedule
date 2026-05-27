import 'package:isar_community/isar.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/main.dart';

class TodoRepository {
  final Isar _isar = isar;

  // ==================== CREATE ====================

  Future<Todos> create({
    required String name,
    required String description,
    required DateTime? completedTime,
    required bool fix,
    required Priority priority,
    required List<String> tags,
    required int index,
    required Tasks task,
    Todos? parent,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    final todo = Todos(
      name: name,
      description: description,
      todoCompletedTime: completedTime,
      fix: fix,
      createdTime: DateTime.now(),
      priority: priority,
      tags: tags,
      index: index,
      type: type,
      room: room,
      lecturer: lecturer,
    )..task.value = task;

    if (parent != null) {
      todo.parent.value = parent;
    }

    await _isar.writeTxn(() async {
      await _isar.todos.put(todo);
      await todo.task.save();
      if (parent != null) {
        await todo.parent.save();
      }
    });

    return todo;
  }

  Future<List<Todos>> createBatch(
    List<Map<String, dynamic>> todoDataList,
  ) async {
    if (todoDataList.isEmpty) return [];

    final List<Todos> todos = [];
    // Track which todos have a parent BEFORE entering writeTxn,
    // because accessing .value inside a write transaction triggers
    // a nested sync read transaction which Isar does not allow.
    final Set<int> indexesWithParent = {};

    for (int i = 0; i < todoDataList.length; i++) {
      final data = todoDataList[i];
      final Tasks task = data['task'] as Tasks;
      final Todos? parent = data['parent'] as Todos?;
      final todo = Todos(
        name: data['name'] as String,
        description: data['description'] as String? ?? '',
        todoCompletedTime: data['completedTime'] as DateTime?,
        fix: data['fix'] as bool? ?? false,
        createdTime: DateTime.now(),
        priority: data['priority'] as Priority? ?? Priority.none,
        tags: data['tags'] as List<String>? ?? const [],
        index: data['index'] as int,
        type: data['type'] as TodoType? ?? TodoType.assignment,
        room: data['room'] as String? ?? '',
        lecturer: data['lecturer'] as String? ?? '',
      )..task.value = task;

      if (parent != null) {
        todo.parent.value = parent;
        indexesWithParent.add(i);
      }

      todos.add(todo);
    }

    await _isar.writeTxn(() async {
      await _isar.todos.putAll(todos);
      for (int i = 0; i < todos.length; i++) {
        await todos[i].task.save();
        if (indexesWithParent.contains(i)) {
          await todos[i].parent.save();
        }
      }
    });

    return todos;
  }

  // ==================== READ ====================

  Future<List<Todos>> getAll() async {
    return await _isar.todos.where().sortByIndex().findAll();
  }

  Future<Todos?> getById(int id) async {
    return await _isar.todos.get(id);
  }

  Future<List<Todos>> getByTaskId(int taskId) async {
    return await _isar.todos
        .filter()
        .task((q) => q.idEqualTo(taskId))
        .sortByIndex()
        .findAll();
  }

  Future<List<Todos>> getChildren(int parentId) async {
    return await _isar.todos
        .filter()
        .parent((q) => q.idEqualTo(parentId))
        .sortByIndex()
        .findAll();
  }

  // ==================== UPDATE ====================

  Future<void> update(Todos todo) async {
    await _isar.writeTxn(() => _isar.todos.put(todo));
  }

  Future<void> updateStatusWithSubtasks({
    required Todos parentTodo,
    required TodoStatus status,
  }) async {
    final allIds = <int>{};
    final stack = <Todos>[parentTodo];

    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!allIds.add(current.id)) continue;

      final children = await getChildren(current.id);
      for (final child in children) {
        if (!allIds.contains(child.id)) {
          stack.add(child);
        }
      }
    }

    if (allIds.isEmpty) return;

    final todos = <Todos>[];
    for (final id in allIds) {
      final todo = await _isar.todos.get(id);
      if (todo != null) {
        todos.add(todo);
      }
    }

    if (todos.isEmpty) return;

    final now = DateTime.now();
    await _isar.writeTxn(() async {
      for (final todo in todos) {
        todo.status = status;
        todo.todoCompletionTime = status.isCompleted ? now : null;
      }
      await _isar.todos.putAll(todos);
    });
  }

  Future<void> updateFields({
    required Todos todo,
    required String name,
    required String description,
    required DateTime? completedTime,
    required bool fix,
    required Priority priority,
    required List<String> tags,
    required Tasks task,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    await _isar.writeTxn(() async {
      todo.name = name;
      todo.description = description;
      todo.todoCompletedTime = completedTime;
      todo.fix = fix;
      todo.priority = priority;
      todo.tags = tags;
      todo.task.value = task;
      todo.type = type;
      todo.room = room;
      todo.lecturer = lecturer;
      await _isar.todos.put(todo);
      await todo.task.save();
    });
  }

  Future moveToTask({required Set todoIds, required Tasks task}) async {
    if (todoIds.isEmpty) return;

    final List<Todos> todos = [];
    for (final id in todoIds) {
      final todo = await _isar.todos.get(id);
      if (todo != null) {
        todos.add(todo);
      }
    }

    if (todos.isEmpty) return;

    for (final todo in todos) {
      await todo.parent.load();
    }

    await _isar.writeTxn(() async {
      for (final todo in todos) {
        todo.task.value = task;

        final parent = todo.parent.value;

        if (parent != null && !todoIds.contains(parent.id)) {
          todo.parent.value = null;
        }
      }

      await _isar.todos.putAll(todos);

      for (final todo in todos) {
        await todo.task.save();
        await todo.parent.save();
      }
    });
  }

  Future<void> moveToParent({
    required Set<int> todoIds,
    required Todos? newParent,
    required Tasks? newTask,
  }) async {
    if (todoIds.isEmpty) return;

    final todos = <Todos>[];
    for (final id in todoIds) {
      final todo = await _isar.todos.get(id);
      if (todo != null) {
        todos.add(todo);
      }
    }

    if (todos.isEmpty) return;

    await _isar.writeTxn(() async {
      for (final todo in todos) {
        todo.parent.value = newParent;
        if (newTask != null) {
          todo.task.value = newTask;
        }
      }

      await _isar.todos.putAll(todos);

      for (final todo in todos) {
        await todo.task.save();
        if (todo.parent.value != null) {
          await todo.parent.save();
        }
      }
    });
  }

  Future<void> updateIndexes(List<Todos> todos) async {
    if (todos.isEmpty) return;

    await _isar.writeTxn(() async {
      for (int i = 0; i < todos.length; i++) {
        todos[i].index = i;
      }
      await _isar.todos.putAll(todos);
    });
  }

  // ==================== DELETE ====================

  Future<void> delete(int id) async {
    await _isar.writeTxn(() => _isar.todos.delete(id));
  }

  Future<void> deleteBatch(Set<int> ids) async {
    if (ids.isEmpty) return;

    await _isar.writeTxn(() async {
      await _isar.todos.deleteAll(ids.toList());
    });
  }

  // ==================== WATCH ====================

  Stream<void> watchLazy() {
    return _isar.todos.watchLazy();
  }
}
