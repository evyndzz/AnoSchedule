import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/app/data/repositories/task_repository.dart';
import 'package:anoschedule/app/data/repositories/todo_repository.dart';
import 'package:anoschedule/app/services/task_service.dart';
import 'package:anoschedule/app/services/todo_service.dart';
import 'package:anoschedule/app/services/notification_service.dart';
import 'package:anoschedule/app/constants/app_constants.dart';
import 'package:anoschedule/main.dart';

extension FirstWhereOrNull<E> on Iterable<E> {
  E? firstWhereOrNull(bool Function(E) test) {
    for (final e in this) {
      if (test(e)) return e;
    }
    return null;
  }
}

class TodoController extends GetxController {
  // ==================== Stream Subscriptions ====================
  StreamSubscription<void>? _taskWatcherSubscription;
  StreamSubscription<void>? _todoWatcherSubscription;

  // ==================== Repositories ====================
  late final TaskRepository _taskRepo;
  late final TodoRepository _todoRepo;

  // ==================== Services ====================
  late final TaskService _taskService;
  late final TodoService _todoService;

  // ==================== Observable State ====================
  final tasks = <Tasks>[].obs;
  final todos = <Todos>[].obs;

  // Multi-selection Tasks
  final selectedTask = <Tasks>[].obs;
  final isMultiSelectionTask = false.obs;

  // Multi-selection Todos
  final selectedTodo = <Todos>[].obs;
  final selectedTodoIds = <int>{}.obs;
  final isMultiSelectionTodo = false.obs;

  // PopScope control
  final isPop = true.obs;

  // ==================== Private ====================
  Timer? _loadDebounce;

  // ==================== Lifecycle ====================

  @override
  void onInit() {
    super.onInit();
    _initializeRepositories();
    _initializeServices();
    _initializeAsync();
    _setupWatchers();
  }

  Future<void> _initializeAsync() async {
    await _loadTasksAndTodos();
  }

  @override
  void onClose() {
    _loadDebounce?.cancel();
    _taskWatcherSubscription?.cancel();
    _todoWatcherSubscription?.cancel();
    super.onClose();
  }

  void _initializeRepositories() {
    _taskRepo = TaskRepository();
    _todoRepo = TodoRepository();
  }

  void _initializeServices() {
    final notificationService = NotificationService();

    _taskService = TaskService(
      taskRepo: _taskRepo,
      todoRepo: _todoRepo,
      notificationService: notificationService,
    );

    _todoService = TodoService(
      todoRepo: _todoRepo,
      notificationService: notificationService,
    );
  }

  void _setupWatchers() {
    _taskWatcherSubscription = _taskRepo.watchLazy().listen((_) {
      _debounceLoad();
    });

    _todoWatcherSubscription = _todoRepo.watchLazy().listen((_) {
      _debounceLoad();
    });
  }

  void _debounceLoad() {
    _loadDebounce?.cancel();
    _loadDebounce = Timer(AppConstants.debounceDelay, () async {
      await _loadTasksAndTodos();
    });
  }

  // ==================== Load Data ====================

  Future<void> _loadTasksAndTodos() async {
    final preservedSelectedIds = selectedTodoIds.toSet();

    final newTasks = await _taskRepo.getAll();
    final newTodos = await _todoRepo.getAll();

    tasks.assignAll(newTasks);
    todos.assignAll(newTodos);

    _restoreSelectedTodos(preservedSelectedIds);
  }

  void _restoreSelectedTodos(Set<int> preservedIds) {
    if (preservedIds.isEmpty) {
      doMultiSelectionTodoClear();
      return;
    }

    final todosMap = {for (var todo in todos) todo.id: todo};
    final restored = preservedIds
        .map((id) => todosMap[id])
        .whereType<Todos>()
        .toList();

    selectedTodo.assignAll(restored);
    selectedTodoIds.assignAll(restored.map((e) => e.id));

    if (restored.isEmpty) {
      doMultiSelectionTodoClear();
    } else {
      isMultiSelectionTodo.value = true;
      isPop.value = false;
    }
  }

  // ==================== Tasks CRUD ====================

  Future<void> addTask(
    String title,
    String description,
    Color color, {
    String lecturers = '',
    String courseType = 'Teori',
    String classDay = 'Monday',
    String classTime = '08:00',
    String room = '',
    String startDate = '',
  }) async {
    debugPrint(
      '[TodoController] addTask called: title=$title, startDate=$startDate, classTime=$classTime',
    );
    final task = await _taskService.createTask(
      title: title,
      description: description,
      color: color,
      currentTaskCount: tasks.length,
      lecturers: lecturers,
      courseType: courseType,
      classDay: classDay,
      classTime: classTime,
      room: room,
      startDate: startDate,
    );

    debugPrint(
      '[TodoController] createTask result: ${task?.id} (null=${task == null})',
    );
    if (task != null) {
      await _generate16MeetingsForTask(task);
    }
  }

  Future<void> updateTask(
    Tasks task,
    String title,
    String description,
    Color color, {
    String lecturers = '',
    String courseType = 'Teori',
    String classDay = 'Monday',
    String classTime = '08:00',
    String room = '',
    String startDate = '',
  }) async {
    await _taskService.updateTask(
      task: task,
      title: title,
      description: description,
      color: color,
      lecturers: lecturers,
      courseType: courseType,
      classDay: classDay,
      classTime: classTime,
      room: room,
      startDate: startDate,
    );
  }

  DateTime _getFirstMeetingDate(String? startDateStr, String classTime) {
    final timeParts = classTime.split(':');
    final hour = timeParts.isNotEmpty ? (int.tryParse(timeParts[0]) ?? 8) : 8;
    final minute = timeParts.length > 1 ? (int.tryParse(timeParts[1]) ?? 0) : 0;

    if (startDateStr != null && startDateStr.isNotEmpty) {
      try {
        final dateParts = startDateStr.split('-');
        if (dateParts.length == 3) {
          final year = int.parse(dateParts[0]);
          final month = int.parse(dateParts[1]);
          final day = int.parse(dateParts[2]);
          return DateTime(year, month, day, hour, minute);
        }
      } catch (_) {
        // Fallback below
      }
    }

    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  String _formatDateTimeForTodo(DateTime dateTime) {
    return timeformat.value == '12'
        ? DateFormat.yMMMEd(locale.languageCode).add_jm().format(dateTime)
        : DateFormat.yMMMEd(locale.languageCode).add_Hm().format(dateTime);
  }

  Future<void> _generate16MeetingsForTask(Tasks task) async {
    debugPrint(
      '[TodoController] Generating 16 meetings for task: ${task.title}, startDate=${task.startDate}, classTime=${task.classTime}',
    );
    final firstMeeting = _getFirstMeetingDate(
      task.startDate,
      task.classTime ?? '08:00',
    );
    debugPrint('[TodoController] First meeting date: $firstMeeting');
    final List<Map<String, dynamic>> batchData = [];

    for (int i = 1; i <= 16; i++) {
      final meetingDate = firstMeeting.add(Duration(days: 7 * (i - 1)));

      batchData.add({
        'task': task,
        'name': 'Pertemuan $i',
        'description': 'Materi Kuliah Pertemuan $i',
        'time': meetingDate,
        'fix': false,
        'priority': Priority.none,
        'tags': ['Kuliah', task.courseType ?? 'Teori'],
        'index': todos.length + i - 1,
        'parent': null,
        'type': TodoType.meeting,
        'room': task.room ?? 'Ruang Kelas',
        'lecturer': task.lecturers ?? '',
      });
    }

    debugPrint(
      '[TodoController] Calling addTodoBatch with ${batchData.length} items',
    );
    await addTodoBatch(batchData);
    debugPrint('[TodoController] addTodoBatch done');
  }

  Future<void> deleteTask(List<Tasks> taskList) async {
    if (taskList.isEmpty) return;

    _loadDebounce?.cancel();

    await _taskService.deleteTasks(taskList);

    tasks.assignAll(await _taskRepo.getAll());
    await _reindexTasks();
  }

  Future<void> archiveTask(List<Tasks> taskList) async {
    if (taskList.isEmpty) return;

    _loadDebounce?.cancel();
    await _taskService.archiveTasks(taskList);
    tasks.assignAll(await _taskRepo.getAll());
    todos.assignAll(await _todoRepo.getAll());
    doMultiSelectionTaskClear();
    _resyncSelectedTodoFromIds();
  }

  Future<void> noArchiveTask(List<Tasks> taskList) async {
    if (taskList.isEmpty) return;

    _loadDebounce?.cancel();
    await _taskService.unarchiveTasks(taskList);
    tasks.assignAll(await _taskRepo.getAll());
    todos.assignAll(await _todoRepo.getAll());
    doMultiSelectionTaskClear();
    _resyncSelectedTodoFromIds();
  }

  Future<void> reorderTasks({
    required List<Tasks> filteredTasks,
    required bool archived,
  }) async {
    if (filteredTasks.isEmpty) return;

    await _taskService.reorderTasks(
      allTasks: tasks.toList(),
      filteredTasks: filteredTasks,
    );

    tasks.assignAll(await _taskRepo.getAll());
  }

  Future<void> _reindexTasks() async {
    final all = tasks.toList();

    for (int i = 0; i < all.length; i++) {
      all[i].index = i;
    }

    await _taskRepo.updateIndexes(all);
    tasks.assignAll(all);
  }

  // ==================== Todos CRUD ====================

  Future<Todos> addTodo({
    required Tasks task,
    required String title,
    required String description,
    required String time,
    required bool pinned,
    required Priority priority,
    required List<String> tags,
    Todos? parent,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    final todo = await _todoService.createTodo(
      task: task,
      title: title,
      description: description,
      timeString: time,
      pinned: pinned,
      priority: priority,
      tags: tags,
      currentTodoCount: todos.length,
      parent: parent,
      type: type,
      room: room,
      lecturer: lecturer,
    );
    return todo;
  }

  Future<List<Todos>> addTodoBatch(
    List<Map<String, dynamic>> todoDataList,
  ) async {
    return await _todoService.createTodoBatch(todoDataList);
  }

  Future<void> updateTodo({
    required Todos todo,
    required Tasks task,
    required String title,
    required String description,
    required String time,
    required bool pinned,
    required Priority priority,
    required List<String> tags,
    TodoType type = TodoType.assignment,
    String room = '',
    String lecturer = '',
  }) async {
    await _todoService.updateTodo(
      todo: todo,
      task: task,
      title: title,
      description: description,
      timeString: time,
      pinned: pinned,
      priority: priority,
      tags: tags,
      type: type,
      room: room,
      lecturer: lecturer,
    );
  }

  Future<void> updateTodoStatus(Todos todo) async {
    await _todoService.updateTodoStatus(todo);
    _resyncSelectedTodoFromIds();
  }

  Future<void> updateTodoStatusWithSubtasks(
    Todos todo,
    TodoStatus status,
  ) async {
    await _todoService.updateStatusWithSubtasks(todo, status);
    _resyncSelectedTodoFromIds();
  }

  Future<void> moveTodos(List<Todos> todoList, Tasks task) async {
    if (todoList.isEmpty) return;

    await _todoService.moveTodos(todos: todoList, task: task);
    await _loadTasksAndTodos();
  }

  Future<void> moveTodosToParent(List<Todos> rootList, Todos? newParent) async {
    if (rootList.isEmpty) return;

    await _todoService.moveTodosToParent(
      rootTodos: rootList,
      newParent: newParent,
    );
    await _loadTasksAndTodos();
  }

  Future<void> deleteTodo(List<Todos> todoList) async {
    if (todoList.isEmpty) return;

    _loadDebounce?.cancel();

    final todoListCopy = List<Todos>.from(todoList);

    await _todoService.deleteTodos(todoListCopy);

    final idsToRemove = todoListCopy.map((t) => t.id).toSet();
    selectedTodoIds.removeWhere((id) => idsToRemove.contains(id));

    todos.assignAll(await _todoRepo.getAll());
    _resyncSelectedTodoFromIds();
    await _reindexTodos();
  }

  Future<void> _reindexTodos() async {
    final all = todos.toList();

    for (int i = 0; i < all.length; i++) {
      all[i].index = i;
    }

    await _todoRepo.updateIndexes(all);
    todos.assignAll(all);
  }

  // ==================== Counters ====================

  int createdAllTodos() => _todoService.countAll(todos);

  int completedAllTodos() => _todoService.countAllCompleted(todos);

  int createdAllTodosTask(Tasks task) => _todoService.countForTask(task, todos);

  int completedAllTodosTask(Tasks task) =>
      _todoService.countCompletedForTask(task, todos);

  int countTotalTodosCalendar(DateTime date) =>
      _todoService.countForCalendar(date, todos);

  int createdAllTodosTodo(Todos parent) =>
      _todoService.countForParent(parent, todos);

  int completedAllTodosTodo(Todos parent) =>
      _todoService.countCompletedForParent(parent, todos);

  // ==================== Filters ====================

  List<Tasks> getFilteredTasks({
    required bool archived,
    String searchQuery = '',
  }) {
    return _taskService.filterTasks(
      tasks: tasks,
      archived: archived,
      searchQuery: searchQuery,
    );
  }

  List<Todos> getFilteredTodos({
    required TodoStatus? statusFilter,
    String searchQuery = '',
    DateTime? selectedDay,
    Tasks? task,
    Todos? parent,
    TodoType? type,
  }) {
    return _todoService.filterTodos(
      allTodos: todos,
      statusFilter: statusFilter,
      searchQuery: searchQuery,
      selectedDay: selectedDay,
      task: task,
      parent: parent,
      type: type,
    );
  }

  // ==================== Multi-Selection Tasks ====================

  void doMultiSelectionTask(Tasks task) {
    if (!isMultiSelectionTask.isTrue) return;

    isPop.value = false;

    if (selectedTask.contains(task)) {
      selectedTask.remove(task);
    } else {
      selectedTask.add(task);
    }

    if (selectedTask.isEmpty) {
      isMultiSelectionTask.value = false;
      isPop.value = true;
    }
  }

  void doMultiSelectionTaskClear() {
    selectedTask.clear();
    isMultiSelectionTask.value = false;
    isPop.value = true;
  }

  void toggleMultiSelectionTask() {
    isMultiSelectionTask.value = !isMultiSelectionTask.value;

    if (!isMultiSelectionTask.value) {
      doMultiSelectionTaskClear();
    } else {
      isPop.value = false;
    }
  }

  bool areAllTasksSelected({required bool archived, String searchQuery = ''}) {
    final filtered = getFilteredTasks(
      archived: archived,
      searchQuery: searchQuery,
    );

    return filtered.isNotEmpty &&
        filtered.every((task) => selectedTask.contains(task));
  }

  void selectAllTasks({
    required bool select,
    required bool archived,
    String searchQuery = '',
  }) {
    final filtered = getFilteredTasks(
      archived: archived,
      searchQuery: searchQuery,
    );

    if (select) {
      if (!isMultiSelectionTask.isTrue) {
        isMultiSelectionTask.value = true;
        isPop.value = false;
      }

      final tasksToAdd = filtered
          .where((t) => !selectedTask.contains(t))
          .toList();
      selectedTask.addAll(tasksToAdd);
    } else {
      selectedTask.removeWhere((t) => filtered.contains(t));

      if (selectedTask.isEmpty) {
        isMultiSelectionTask.value = false;
        isPop.value = true;
      }
    }
  }

  // ==================== Multi-Selection Todos ====================

  void doMultiSelectionTodo(Todos todo) {
    if (!isMultiSelectionTodo.isTrue) return;

    isPop.value = false;

    if (selectedTodoIds.contains(todo.id)) {
      selectedTodoIds.remove(todo.id);
    } else {
      selectedTodoIds.add(todo.id);
    }

    _resyncSelectedTodoFromIds();
  }

  void doMultiSelectionTodoClear() {
    selectedTodoIds.clear();
    selectedTodo.clear();
    isMultiSelectionTodo.value = false;
    isPop.value = true;
  }

  void toggleMultiSelectionTodo() {
    isMultiSelectionTodo.value = !isMultiSelectionTodo.value;

    if (!isMultiSelectionTodo.value) {
      doMultiSelectionTodoClear();
    } else {
      isPop.value = false;
    }
  }

  void _resyncSelectedTodoFromIds() {
    if (selectedTodoIds.isEmpty) {
      doMultiSelectionTodoClear();
      return;
    }

    final todosMap = {for (var todo in todos) todo.id: todo};
    final updated = selectedTodoIds
        .map((id) => todosMap[id])
        .whereType<Todos>()
        .toList();

    selectedTodo.assignAll(updated);

    if (updated.isEmpty) {
      doMultiSelectionTodoClear();
    } else {
      isMultiSelectionTodo.value = true;
      isPop.value = false;
      selectedTodoIds.assignAll(updated.map((e) => e.id));
    }
  }

  bool areAllSelected({
    required TodoStatus? statusFilter,
    String searchQuery = '',
    DateTime? selectedDay,
    Tasks? task,
    Todos? parent,
    TodoType? type,
  }) {
    final filtered = getFilteredTodos(
      statusFilter: statusFilter,
      searchQuery: searchQuery,
      selectedDay: selectedDay,
      task: task,
      parent: parent,
      type: type,
    );

    return filtered.isNotEmpty &&
        filtered.every((todo) => selectedTodoIds.contains(todo.id));
  }

  void selectAll({
    required bool select,
    required TodoStatus? statusFilter,
    String searchQuery = '',
    DateTime? selectedDay,
    Tasks? task,
    Todos? parent,
    TodoType? type,
  }) {
    final filtered = getFilteredTodos(
      statusFilter: statusFilter,
      searchQuery: searchQuery,
      selectedDay: selectedDay,
      task: task,
      parent: parent,
      type: type,
    );

    if (select) {
      if (!isMultiSelectionTodo.isTrue) {
        isMultiSelectionTodo.value = true;
        isPop.value = false;
      }

      final idsToAdd = filtered.map((todo) => todo.id).toSet();
      selectedTodoIds.addAll(idsToAdd);
    } else {
      final idsToRemove = filtered.map((todo) => todo.id).toSet();
      selectedTodoIds.removeWhere((id) => idsToRemove.contains(id));

      if (selectedTodoIds.isEmpty) {
        isMultiSelectionTodo.value = false;
        isPop.value = true;
      }
    }

    _resyncSelectedTodoFromIds();
  }
}
