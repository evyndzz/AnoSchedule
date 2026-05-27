import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/app/ui/tasks/widgets/tasks_action.dart';
import 'package:anoschedule/app/ui/todos/widgets/deadline_countdown_widget.dart';
import 'package:anoschedule/app/ui/todos/widgets/selection_action_bar.dart';
import 'package:anoschedule/app/ui/todos/widgets/sort_menu.dart';
import 'package:anoschedule/app/ui/todos/widgets/todos_action.dart';
import 'package:anoschedule/app/ui/todos/widgets/todos_list.dart';
import 'package:anoschedule/app/ui/todos/widgets/todos_screen_mixin.dart';
import 'package:anoschedule/app/ui/widgets/my_delegate.dart';
import 'package:anoschedule/app/ui/widgets/text_form.dart';
import 'package:anoschedule/app/constants/app_constants.dart';
import 'package:anoschedule/app/utils/navigation_helper.dart';
import 'package:anoschedule/app/utils/responsive_utils.dart';
import 'package:anoschedule/app/utils/scroll_fab_handler.dart';
import 'package:anoschedule/main.dart';

class TaskTodos extends StatefulWidget {
  const TaskTodos({super.key, required this.task});

  final Tasks task;

  @override
  State<TaskTodos> createState() => _TaskTodosState();
}

class _TaskTodosState extends State<TaskTodos>
    with SingleTickerProviderStateMixin, TodosScreenMixin {
  @override
  void initState() {
    super.initState();
    initializeTodosScreen(
      initialSortOption: widget.task.sortOption,
      vsync: this,
      tabLength: 2,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateFabVisibility();
      }
    });
  }

  void _updateFabVisibility() {
    if (!mounted) return;

    if (todoController.isMultiSelectionTodo.value) {
      fabController.setVisibility(false);
    } else if (tabController.index == 0) {
      fabController.setVisibility(true);
    } else {
      fabController.setVisibility(false);
    }
  }

  @override
  void dispose() {
    disposeTodosScreen();
    super.dispose();
  }

  String _translateDayToId(String day) {
    switch (day.toLowerCase()) {
      case 'monday': return 'Senin';
      case 'tuesday': return 'Selasa';
      case 'wednesday': return 'Rabu';
      case 'thursday': return 'Kamis';
      case 'friday': return 'Jumat';
      case 'saturday': return 'Sabtu';
      case 'sunday': return 'Minggu';
      default: return day;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => PopScope(
        canPop: todoController.isPop.value,
        onPopInvokedWithResult: handlePopInvoked,
        child: Scaffold(
          appBar: _buildAppBar(context),
          body: SafeArea(child: _buildBody(context)),
          floatingActionButton: _buildFloatingActionButton(context),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AppBar(
      leading: IconButton(
        icon: Icon(
          IconsaxPlusLinear.arrow_left_1,
          color: colorScheme.onSurface,
        ),
        onPressed: () => NavigationHelper.back(),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.task.title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: ResponsiveUtils.getResponsiveFontSize(context, 18),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          if (widget.task.description.isNotEmpty)
            Text(
              widget.task.description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: ResponsiveUtils.getResponsiveFontSize(context, 12),
              ),
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      actions: [
        if (todoController.selectedTodo.isEmpty)
          IconButton(
            onPressed: () => _showTasksActionBottomSheet(context, edit: true),
            icon: Icon(
              IconsaxPlusLinear.edit,
              size: 22,
              color: colorScheme.primary,
            ),
            tooltip: 'edit'.tr,
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    return Stack(
      children: [
        _buildScrollableContent(context),
        _buildSelectionActionBar(context),
      ],
    );
  }

  Widget _buildScrollableContent(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (todoController.isMultiSelectionTodo.value) {
          return true;
        }

        return ScrollFabHandler.handleScrollFabVisibility(
          notification: notification,
          tabController: tabController,
          fabController: fabController,
        );
      },
      child: DefaultTabController(
        length: 2,
        child: NestedScrollView(
          controller: ScrollController(),
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            _buildCourseHeaderInfo(context),
            _buildSearchTextField(context),
            _buildTabBar(context),
          ],
          body: _buildTabBarView(),
        ),
      ),
    );
  }

  Widget _buildCourseHeaderInfo(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveUtils.isMobile(context);
    final lecturersStr = widget.task.lecturers ?? '';
    final lecturersList = lecturersStr
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    // Hitung statistik kehadiran dari todos meeting milik task ini
    final meetings = todoController.todos
        .where(
          (t) =>
              t.task.value?.id == widget.task.id && t.type == TodoType.meeting,
        )
        .toList();

    final totalMeetings = meetings.length;
    final presentCount = meetings
        .where((t) => t.attendanceStatus == AttendanceStatus.present)
        .length;
    final absentCount = meetings
        .where((t) => t.attendanceStatus == AttendanceStatus.absent)
        .length;
    final excusedCount = meetings
        .where((t) => t.attendanceStatus == AttendanceStatus.excused)
        .length;
    final markedCount = presentCount + absentCount + excusedCount;
    final notYetCount = totalMeetings - markedCount;

    // Total tidak hadir = alpha + izin/sakit
    final totalAbsent = absentCount + excusedCount;

    // Peringatan: total tidak hadir (alpha + izin) >= 3
    final showAbsentWarning = totalAbsent >= 3;

    // Teks peringatan berbeda tergantung komposisi
    String warningMessage;
    if (absentCount >= 3 && excusedCount == 0) {
      warningMessage =
          'Kamu sudah tidak hadir $absentCount kali tanpa keterangan. Segera hubungi dosen!';
    } else if (absentCount == 0) {
      warningMessage =
          'Kamu sudah tidak hadir $excusedCount kali (izin/sakit). Perhatikan batas kehadiran!';
    } else {
      warningMessage =
          'Total tidak hadir $totalAbsent kali ($absentCount alpha, $excusedCount izin/sakit). Perhatikan batas kehadiran!';
    }

    return SliverToBoxAdapter(
      child: Column(
        children: [
          // Peringatan tidak hadir
          if (showAbsentWarning)
            Container(
              margin: EdgeInsets.symmetric(
                horizontal: isMobile
                    ? AppConstants.spacingS + 2
                    : AppConstants.spacingL,
                vertical: AppConstants.spacingXS,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.error.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    IconsaxPlusBold.warning_2,
                    color: colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Peringatan Kehadiran!',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                        Text(
                          warningMessage,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Info matakuliah
          Container(
            margin: EdgeInsets.symmetric(
              horizontal: isMobile
                  ? AppConstants.spacingS + 2
                  : AppConstants.spacingL,
              vertical: AppConstants.spacingS,
            ),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                width: AppConstants.borderWidthThin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      IconsaxPlusBold.location,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Ruangan: ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        widget.task.room?.isNotEmpty == true
                            ? widget.task.room!
                            : 'Belum ditentukan',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.task.courseType ?? 'Teori',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      IconsaxPlusBold.calendar_1,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Jadwal: ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${_translateDayToId(widget.task.classDay ?? 'Senin')} pukul ${widget.task.classTime ?? '08:00'}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                if (lecturersList.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Divider(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    height: 1,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          IconsaxPlusBold.teacher,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Dosen Pengampu:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: lecturersList.map((lecturer) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                lecturer,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],

                // Statistik kehadiran
                if (totalMeetings > 0) ...[
                  const SizedBox(height: 12),
                  Divider(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    height: 1,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        IconsaxPlusBold.chart_21,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Kehadiran:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$markedCount/$totalMeetings pertemuan',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _AttendanceStat(
                        icon: IconsaxPlusBold.calendar_tick,
                        label: 'Hadir',
                        count: presentCount,
                        color: colorScheme.primary,
                        bgColor: colorScheme.primaryContainer,
                      ),
                      const SizedBox(width: 6),
                      _AttendanceStat(
                        icon: IconsaxPlusBold.note_text,
                        label: 'Izin',
                        count: excusedCount,
                        color: colorScheme.tertiary,
                        bgColor: colorScheme.tertiaryContainer,
                        showWarning: totalAbsent >= 3 && excusedCount > 0,
                      ),
                      const SizedBox(width: 6),
                      _AttendanceStat(
                        icon: IconsaxPlusBold.close_circle,
                        label: 'Alpha',
                        count: absentCount,
                        color: colorScheme.error,
                        bgColor: colorScheme.errorContainer,
                        showWarning: totalAbsent >= 3 && absentCount > 0,
                      ),
                      const SizedBox(width: 6),
                      _AttendanceStat(
                        icon: IconsaxPlusLinear.calendar_1,
                        label: 'Belum',
                        count: notYetCount,
                        color: colorScheme.onSurfaceVariant,
                        bgColor: colorScheme.surfaceContainerHighest,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Deadline countdown untuk tugas kuliah aktif
          Obx(() {
            final assignments = todoController.todos
                .where((t) => t.task.value?.id == widget.task.id)
                .toList();
            return DeadlineCountdownWidget(
              todos: assignments,
              taskColor: Color(widget.task.taskColor),
            );
          }),

          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildSearchTextField(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveUtils.isMobile(context);

    return SliverToBoxAdapter(
      child: MyTextForm(
        labelText: 'searchTodo'.tr,
        variant: TextFieldVariant.card,
        type: TextInputType.text,
        icon: Icon(
          IconsaxPlusLinear.search_normal_1,
          size: AppConstants.iconSizeMedium,
          color: colorScheme.onSurfaceVariant,
        ),
        controller: searchController,
        margin: EdgeInsets.symmetric(
          horizontal: isMobile
              ? AppConstants.spacingS + 2
              : AppConstants.spacingL,
          vertical: isMobile
              ? AppConstants.spacingXS + 1
              : AppConstants.spacingS,
        ),
        onChanged: applySearchFilter,
        iconButton: searchController.text.isNotEmpty
            ? IconButton(
                onPressed: _clearSearch,
                icon: Icon(
                  IconsaxPlusLinear.close_circle,
                  color: colorScheme.onSurfaceVariant,
                  size: AppConstants.iconSizeMedium,
                ),
              )
            : null,
      ),
    );
  }

  void _clearSearch() {
    searchController.clear();
    applySearchFilter('');
  }

  Widget _buildTabBar(BuildContext context) {
    return SliverOverlapAbsorber(
      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      sliver: SliverPersistentHeader(
        delegate: MyDelegate(
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  tabAlignment: TabAlignment.start,
                  controller: tabController,
                  isScrollable: true,
                  dividerColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStateProperty.all(Colors.transparent),
                  tabs: const [
                    Tab(text: 'Tugas Kuliah'),
                    Tab(text: 'Pertemuan Kuliah'),
                  ],
                ),
              ),
              SortMenu(
                currentSortOption: sortOption,
                onSortChanged: _handleSortChanged,
              ),
              SizedBox(width: AppConstants.spacingS),
            ],
          ),
        ),
        floating: true,
        pinned: true,
      ),
    );
  }

  Future<void> _handleSortChanged(SortOption option) async {
    updateSortOption(option);
    widget.task.sortOption = option;
    await isar.writeTxn(() => isar.tasks.put(widget.task));
  }

  Widget _buildTabBarView() {
    return TabBarView(
      controller: tabController,
      children: [
        TodosList(
          calendar: false,
          allTodos: false,
          statusFilter: null,
          task: widget.task,
          searchTodo: searchFilter,
          sortOption: sortOption,
          typeFilter: TodoType.assignment,
        ),
        TodosList(
          calendar: false,
          allTodos: false,
          statusFilter: null,
          task: widget.task,
          searchTodo: searchFilter,
          sortOption: sortOption,
          typeFilter: TodoType.meeting,
        ),
      ],
    );
  }

  Widget _buildSelectionActionBar(BuildContext context) {
    return Obx(() {
      if (!todoController.isMultiSelectionTodo.isTrue) {
        return const SizedBox.shrink();
      }

      final selectedCount = todoController.selectedTodo.length;

      return SelectionActionBar(
        onTransfer: () => showTodosTransferSheet(context),
        onDelete: () => showDeleteDialog(context),
        onSelectAll: _toggleSelectAll,
        isAllSelected: _areAllSelectedInCurrentTab(),
        selectedCount: selectedCount,
      );
    });
  }

  Widget? _buildFloatingActionButton(BuildContext context) {
    if (!fabController.isVisible.value) return null;

    return FloatingActionButton(
      onPressed: () => _showTodosActionBottomSheet(context, edit: false),
      child: const Icon(IconsaxPlusLinear.add),
    );
  }

  void _showTasksActionBottomSheet(BuildContext context, {required bool edit}) {
    NavigationHelper.showModalSheet(
      context: context,
      enableDrag: false,
      child: TasksAction(
        text: 'editing'.tr,
        edit: edit,
        task: widget.task,
        updateTaskName: () => setState(() {}),
      ),
    );
  }

  void _showTodosActionBottomSheet(BuildContext context, {required bool edit}) {
    NavigationHelper.showModalSheet(
      context: context,
      enableDrag: false,
      child: TodosAction(
        text: 'create'.tr,
        edit: edit,
        task: widget.task,
        category: false,
      ),
    );
  }

  bool _areAllSelectedInCurrentTab() {
    final type = tabController.index == 0
        ? TodoType.assignment
        : TodoType.meeting;
    return todoController.areAllSelected(
      statusFilter: null,
      searchQuery: searchFilter,
      task: widget.task,
      type: type,
    );
  }

  void _toggleSelectAll() {
    final allSelected = _areAllSelectedInCurrentTab();
    final type = tabController.index == 0
        ? TodoType.assignment
        : TodoType.meeting;

    todoController.selectAll(
      select: !allSelected,
      statusFilter: null,
      searchQuery: searchFilter,
      task: widget.task,
      type: type,
    );
  }
}

class _AttendanceStat extends StatelessWidget {
  const _AttendanceStat({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.bgColor,
    this.showWarning = false,
  });

  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final Color bgColor;
  final bool showWarning;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: color),
                if (showWarning) ...[
                  const SizedBox(width: 2),
                  Icon(IconsaxPlusBold.warning_2, size: 12, color: color),
                ],
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '$count',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
