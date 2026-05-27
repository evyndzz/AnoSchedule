// app/ui/tasks/widgets/tasks_action.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:intl/intl.dart';
import 'package:anoschedule/app/controller/todo_controller.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/app/ui/tasks/widgets/icon_container.dart';
import 'package:anoschedule/app/ui/widgets/confirmation_dialog.dart';
import 'package:anoschedule/app/ui/widgets/text_form.dart';
import 'package:anoschedule/app/constants/app_constants.dart';
import 'package:anoschedule/app/utils/color_extensions.dart';
import 'package:anoschedule/app/utils/navigation_helper.dart';
import 'package:anoschedule/app/utils/responsive_utils.dart';
import 'package:anoschedule/app/utils/text_utils.dart';
import 'package:anoschedule/main.dart';

class TasksAction extends StatefulWidget {
  const TasksAction({
    super.key,
    required this.text,
    required this.edit,
    this.task,
    this.updateTaskName,
  });

  final String text;
  final bool edit;
  final Tasks? task;
  final VoidCallback? updateTaskName;

  @override
  State<TasksAction> createState() => _TasksActionState();
}

class _TasksActionState extends State<TasksAction>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TodoController _todoController = Get.find<TodoController>();
  late final ValueNotifier<Color> _colorNotifier;
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late final TextEditingController _lecturersController;
  late final TextEditingController _roomController;
  late final TextEditingController _singleLecturerController;
  List<String> _lecturersList = [];
  String _courseType = 'Teori';
  String _classDay = 'Monday';
  String _classTime = '08:00';
  String _startDate = '';
  bool _isSaving = false;
  late final _EditingController _editingController;
  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _initializeEditMode();
    _initAnimations();
  }

  void _initializeControllers() {
    _titleController = TextEditingController();
    _descController = TextEditingController();
    _lecturersController = TextEditingController();
    _roomController = TextEditingController();
    _singleLecturerController = TextEditingController();
    _colorNotifier = ValueNotifier(
      widget.edit ? Color(widget.task!.taskColor) : const Color(0xFF2196F3),
    );
  }

  void _initializeEditMode() {
    if (widget.edit) {
      _titleController.text = widget.task!.title;
      _descController.text = widget.task!.description;
      _lecturersController.text = widget.task!.lecturers ?? '';
      _roomController.text = widget.task!.room ?? '';
      _courseType = widget.task!.courseType ?? 'Teori';
      _classDay = _translateDayToId(widget.task!.classDay ?? 'Senin');
      _classTime = widget.task!.classTime ?? '08:00';
      _startDate = widget.task!.startDate ?? '';
      if (_lecturersController.text.isNotEmpty) {
        _lecturersList = _lecturersController.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }

    if (_startDate.isEmpty) {
      final now = DateTime.now();
      _startDate = DateFormat('yyyy-MM-dd').format(now);
    }

    _editingController = _EditingController(
      _titleController.text,
      _descController.text,
      _colorNotifier.value,
      _lecturersController.text,
      _courseType,
      _classDay,
      _classTime,
      _roomController.text,
      _startDate,
    );
  }

  void _initAnimations() {
    _animationController = AnimationController(
      vsync: this,
      duration: AppConstants.shortAnimation,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    _animationController.forward();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _lecturersController.dispose();
    _roomController.dispose();
    _singleLecturerController.dispose();
    _colorNotifier.dispose();
    _editingController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _closeSheet({dynamic result}) {
    if (!mounted) return;
    // Coba tutup dengan rootNavigator dulu (untuk dialog),
    // fallback ke navigator biasa (untuk bottom sheet)
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) {
      nav.pop(result);
    } else {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _onPopInvokedWithResult(bool didPop, dynamic result) async {
    if (didPop) return;

    if (!_editingController.canCompose.value) {
      _closeSheet();
      return;
    }

    final shouldPop = await showClearTextConfirmation(
      context: context,
      onConfirm: () {
        _titleController.clear();
        _descController.clear();
        _lecturersController.clear();
        _roomController.clear();
        _singleLecturerController.clear();
        _closeSheet(result: true);
      },
    );

    if (shouldPop == true && mounted) {
      _closeSheet();
    }
  }

  Future<void> _onSavePressed() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    debugPrint('[TasksAction] _onSavePressed called, edit=${widget.edit}');
    setState(() => _isSaving = true);

    TextUtils.trimController(_titleController);
    TextUtils.trimController(_descController);
    TextUtils.trimController(_lecturersController);
    TextUtils.trimController(_roomController);

    try {
      if (widget.edit) {
        await _updateTask();
      } else {
        await _addTask();
      }
      debugPrint('[TasksAction] task saved, closing sheet');
      _closeSheet();
    } catch (e, st) {
      debugPrint('[TasksAction] ERROR saving task: $e\n$st');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _updateTask() async {
    await _todoController.updateTask(
      widget.task!,
      _titleController.text,
      _descController.text,
      _colorNotifier.value,
      lecturers: _lecturersController.text,
      courseType: _courseType,
      classDay: _classDay,
      classTime: _classTime,
      room: _roomController.text,
      startDate: _startDate,
    );
    widget.updateTaskName?.call();
  }

  Future<void> _addTask() async {
    await _todoController.addTask(
      _titleController.text,
      _descController.text,
      _colorNotifier.value,
      lecturers: _lecturersController.text,
      courseType: _courseType,
      classDay: _classDay,
      classTime: _classTime,
      room: _roomController.text,
      startDate: _startDate,
    );
    _titleController.clear();
    _descController.clear();
    _lecturersController.clear();
    _roomController.clear();
    _singleLecturerController.clear();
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
    final padding = ResponsiveUtils.getResponsivePadding(context);
    final isMobile = ResponsiveUtils.isMobile(context);
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPopInvokedWithResult,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: isMobile ? double.infinity : AppConstants.maxModalWidth,
          maxHeight:
              MediaQuery.of(context).size.height * (isMobile ? 0.95 : 0.85),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDragHandle(colorScheme, isMobile),
            _buildHeader(colorScheme, padding),
            Divider(
              height: 1,
              thickness: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            Flexible(
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: _slideAnimation,
                  child: _buildForm(context, padding),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle(ColorScheme colorScheme, bool isMobile) {
    if (!isMobile) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(
        top: AppConstants.spacingM,
        bottom: AppConstants.spacingS,
      ),
      width: 32,
      height: 4,
      decoration: BoxDecoration(
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _buildHeader(ColorScheme colorScheme, double padding) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: padding * 1.5,
        vertical: padding,
      ),
      child: Row(
        children: [
          Hero(
            tag: widget.edit ? 'task_icon_${widget.task!.id}' : 'task_icon_new',
            child: IconContainer(
              icon: widget.edit
                  ? IconsaxPlusBold.edit
                  : IconsaxPlusBold.folder_add,
              size: 44,
              iconSize: AppConstants.iconSizeLarge,
            ),
          ),
          SizedBox(width: padding * 1.2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.text,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                    fontSize: ResponsiveUtils.getResponsiveFontSize(
                      context,
                      20,
                    ),
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: AppConstants.spacingXS),
                Text(
                  widget.edit ? 'editCategoryHint'.tr : 'createCategoryHint'.tr,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: ResponsiveUtils.getResponsiveFontSize(
                      context,
                      12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: padding * 0.8),
          _buildSaveButton(colorScheme),
        ],
      ),
    );
  }

  Widget _buildSaveButton(ColorScheme colorScheme) {
    return ValueListenableBuilder<bool>(
      valueListenable: _editingController.canCompose,
      builder: (context, canCompose, _) {
        final isActive = canCompose && !_isSaving;
        return AnimatedScale(
          scale: isActive ? 1.0 : 0.92,
          duration: AppConstants.longAnimation,
          curve: Curves.easeOutCubic,
          child: Material(
            color: isActive
                ? colorScheme.primary
                : colorScheme.surfaceContainerHigh,
            elevation: isActive ? AppConstants.elevationLow : 0,
            shadowColor: colorScheme.primary.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(
              AppConstants.borderRadiusXLarge,
            ),
            child: InkWell(
              onTap: isActive ? _onSavePressed : null,
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusXLarge,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: AppConstants.spacingS,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isSaving)
                      SizedBox(
                        width: AppConstants.iconSizeSmall,
                        height: AppConstants.iconSizeSmall,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isActive
                              ? colorScheme.onPrimary
                              : colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Icon(
                        IconsaxPlusBold.tick_circle,
                        size: AppConstants.iconSizeSmall,
                        color: isActive
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                      ),
                    SizedBox(width: AppConstants.spacingXS + 2),
                    Text(
                      'ready'.tr,
                      style: TextStyle(
                        fontSize: ResponsiveUtils.getResponsiveFontSize(
                          context,
                          13,
                        ),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                        color: isActive
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildForm(BuildContext context, double padding) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(padding * 1.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildTitleInput(),
                    SizedBox(height: padding * 1.2),
                    _buildLecturersInput(),
                    SizedBox(height: padding * 1.2),
                    _buildCourseTypeToggle(),
                    SizedBox(height: padding * 1.2),
                    _buildSchedulePicker(padding),
                    SizedBox(height: padding * 1.2),
                    _buildRoomInput(),
                    SizedBox(height: padding * 1.2),
                    _buildDescriptionInput(),
                    SizedBox(height: padding * 1.5),
                    _buildColorPicker(),
                    SizedBox(height: padding * 2),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomInput() {
    final colorScheme = Theme.of(context).colorScheme;

    return MyTextForm(
      elevation: 0,
      margin: EdgeInsets.zero,
      controller: _roomController,
      labelText: 'Ruangan Default (misal: Lab Robotika, Ruang 302)',
      type: TextInputType.text,
      icon: Icon(IconsaxPlusLinear.location, color: colorScheme.primary),
      onChanged: (value) => _editingController.room.value = value,
    );
  }

  Widget _buildLecturersInput() {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: MyTextForm(
                elevation: 0,
                margin: EdgeInsets.zero,
                controller: _singleLecturerController,
                labelText: 'Tambah Nama Dosen',
                type: TextInputType.text,
                icon: Icon(
                  IconsaxPlusLinear.teacher,
                  color: colorScheme.primary,
                ),
                onFieldSubmitted: (val) {
                  _addLecturer();
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: _addLecturer,
              icon: const Icon(IconsaxPlusLinear.add, size: 20),
              style: IconButton.styleFrom(
                padding: const EdgeInsets.all(12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        if (_lecturersList.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _lecturersList.map((lecturer) {
              return Chip(
                avatar: Icon(
                  IconsaxPlusBold.teacher,
                  size: 14,
                  color: colorScheme.primary,
                ),
                label: Text(
                  lecturer,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                deleteIcon: Icon(
                  IconsaxPlusLinear.close_circle,
                  size: 16,
                  color: colorScheme.error,
                ),
                onDeleted: () {
                  setState(() {
                    _lecturersList.remove(lecturer);
                    _lecturersController.text = _lecturersList.join(', ');
                    _editingController.lecturers.value =
                        _lecturersController.text;
                  });
                },
                backgroundColor: colorScheme.surfaceContainerHigh,
                side: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  void _addLecturer() {
    final text = _singleLecturerController.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        if (!_lecturersList.contains(text)) {
          _lecturersList.add(text);
          _lecturersController.text = _lecturersList.join(', ');
          _editingController.lecturers.value = _lecturersController.text;
        }
        _singleLecturerController.clear();
      });
    }
  }

  Widget _buildCourseTypeToggle() {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _courseType = 'Teori';
                  _editingController.courseType.value = 'Teori';
                });
              },
              child: AnimatedContainer(
                duration: AppConstants.shortAnimation,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _courseType == 'Teori'
                      ? colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    'Kelas Teori',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: _courseType == 'Teori'
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _courseType = 'Praktikum';
                  _editingController.courseType.value = 'Praktikum';
                });
              },
              child: AnimatedContainer(
                duration: AppConstants.shortAnimation,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _courseType == 'Praktikum'
                      ? colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    'Kelas Praktikum',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: _courseType == 'Praktikum'
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchedulePicker(double padding) {
    final colorScheme = Theme.of(context).colorScheme;

    DateTime currentStartDate;
    if (_startDate.isNotEmpty) {
      try {
        final parts = _startDate.split('-');
        currentStartDate = DateTime(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
      } catch (_) {
        currentStartDate = DateTime.now();
      }
    } else {
      currentStartDate = DateTime.now();
    }

    final formattedDate = DateFormat(
      'EEEE, d MMM yyyy',
      locale.languageCode,
    ).format(currentStartDate);

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: FilledButton.tonalIcon(
            onPressed: () async {
              final pickedDate = await showDatePicker(
                context: context,
                initialDate: currentStartDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );

              if (pickedDate != null) {
                const weekdaysId = [
                  'Senin',
                  'Selasa',
                  'Rabu',
                  'Kamis',
                  'Jumat',
                  'Sabtu',
                  'Minggu',
                ];
                final weekdayName = weekdaysId[pickedDate.weekday - 1];
                final formattedDateStr = DateFormat(
                  'yyyy-MM-dd',
                ).format(pickedDate);

                setState(() {
                  _startDate = formattedDateStr;
                  _classDay = weekdayName;
                  _editingController.startDate.value = formattedDateStr;
                  _editingController.classDay.value = weekdayName;
                });
              }
            },
            icon: Icon(
              IconsaxPlusLinear.calendar,
              size: 18,
              color: colorScheme.primary,
            ),
            label: Text(
              formattedDate,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        SizedBox(width: padding),
        Expanded(
          flex: 3,
          child: FilledButton.tonalIcon(
            onPressed: () async {
              final initialTimeParts = _classTime.split(':');
              final initialHour = initialTimeParts.isNotEmpty
                  ? (int.tryParse(initialTimeParts[0]) ?? 8)
                  : 8;
              final initialMin = initialTimeParts.length > 1
                  ? (int.tryParse(initialTimeParts[1]) ?? 0)
                  : 0;

              final pickedTime = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: initialHour, minute: initialMin),
              );

              if (pickedTime != null) {
                final formattedHour = pickedTime.hour.toString().padLeft(
                  2,
                  '0',
                );
                final formattedMin = pickedTime.minute.toString().padLeft(
                  2,
                  '0',
                );
                setState(() {
                  _classTime = '$formattedHour:$formattedMin';
                  _editingController.classTime.value = _classTime;
                });
              }
            },
            icon: Icon(
              IconsaxPlusLinear.clock,
              size: 18,
              color: colorScheme.primary,
            ),
            label: Text(
              _classTime,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTitleInput() {
    final colorScheme = Theme.of(context).colorScheme;

    return MyTextForm(
      elevation: 0,
      margin: EdgeInsets.zero,
      controller: _titleController,
      labelText: 'enterCategoryName'.tr,
      type: TextInputType.text,
      icon: Icon(IconsaxPlusLinear.edit, color: colorScheme.primary),
      onChanged: (value) => _editingController.title.value = value,
      autofocus: !widget.edit,
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'validateName'.tr;
        }
        return null;
      },
    );
  }

  Widget _buildDescriptionInput() {
    final colorScheme = Theme.of(context).colorScheme;

    return MyTextForm(
      elevation: 0,
      margin: EdgeInsets.zero,
      controller: _descController,
      labelText: 'enterDescription'.tr,
      type: TextInputType.multiline,
      icon: Icon(IconsaxPlusLinear.note_text, color: colorScheme.primary),
      maxLine: null,
      onChanged: (value) => _editingController.description.value = value,
    );
  }

  Widget _buildColorPicker() {
    final colorScheme = Theme.of(context).colorScheme;

    return ValueListenableBuilder<Color>(
      valueListenable: _colorNotifier,
      builder: (context, color, child) {
        return AnimatedContainer(
          duration: AppConstants.shortAnimation,
          padding: const EdgeInsets.all(AppConstants.spacingM),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(
              AppConstants.borderRadiusMedium,
            ),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: AppConstants.borderWidthThin,
            ),
          ),
          child: Row(
            children: [
              _buildColorPreview(color, colorScheme),
              SizedBox(width: AppConstants.spacingM),
              Expanded(child: _buildColorInfo(color, colorScheme)),
              _buildChangeColorButton(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildColorPreview(Color color, ColorScheme colorScheme) {
    return AnimatedContainer(
      duration: AppConstants.shortAnimation,
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusSmall + 2),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 6,
            spreadRadius: 0,
          ),
        ],
      ),
    );
  }

  Widget _buildColorInfo(Color color, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'selectedColor'.tr,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontSize: ResponsiveUtils.getResponsiveFontSize(context, 12),
          ),
        ),
        SizedBox(height: AppConstants.spacingXS / 2),
        Text(
          color.toHexString(),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w600,
            fontSize: ResponsiveUtils.getResponsiveFontSize(context, 14),
          ),
        ),
      ],
    );
  }

  Widget _buildChangeColorButton() {
    return FilledButton.tonalIcon(
      onPressed: _showColorPickerDialog,
      icon: const Icon(
        IconsaxPlusLinear.colorfilter,
        size: AppConstants.iconSizeSmall,
      ),
      label: Text(
        'change'.tr,
        style: TextStyle(
          fontSize: ResponsiveUtils.getResponsiveFontSize(context, 13),
          fontWeight: FontWeight.w600,
        ),
      ),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingM,
          vertical: AppConstants.spacingS,
        ),
        minimumSize: const Size(0, 36),
      ),
    );
  }

  Future<void> _showColorPickerDialog() async {
    final colorScheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveUtils.isMobile(context);

    final Color? newColor = await showDialog<Color>(
      context: context,
      builder: (context) => _ColorPickerDialog(
        initialColor: _colorNotifier.value,
        colorScheme: colorScheme,
        isMobile: isMobile,
      ),
    );

    if (newColor != null) {
      _colorNotifier.value = newColor;
      if (widget.edit) {
        _editingController.color.value = newColor;
      }
    }
  }
}

// ==================== Color Picker Dialog ====================

class _ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final ColorScheme colorScheme;
  final bool isMobile;

  const _ColorPickerDialog({
    required this.initialColor,
    required this.colorScheme,
    required this.isMobile,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog>
    with SingleTickerProviderStateMixin {
  late Color _tempColor;
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _tempColor = widget.initialColor;
    _initAnimation();
  }

  void _initAnimation() {
    _animationController = AnimationController(
      vsync: this,
      duration: AppConstants.animationDuration,
    );

    _scaleAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: widget.isMobile
                ? double.infinity
                : AppConstants.maxModalWidth,
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusXXLarge,
              ),
              side: BorderSide(
                color: widget.colorScheme.outlineVariant.withValues(alpha: 0.3),
                width: AppConstants.borderWidthThin,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHeader(),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: widget.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
                Flexible(child: _buildColorPicker()),
                _buildActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(AppConstants.borderRadiusXLarge),
      child: Row(
        children: [
          IconContainer(
            icon: IconsaxPlusBold.colorfilter,
            size: 44,
            iconSize: AppConstants.iconSizeLarge,
          ),
          SizedBox(width: AppConstants.spacingM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'selectColor'.tr,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: widget.colorScheme.onSurface,
                    fontSize: ResponsiveUtils.getResponsiveFontSize(
                      context,
                      20,
                    ),
                  ),
                ),
                SizedBox(height: AppConstants.spacingXS / 2),
                Text(
                  'selectColorHint'.tr,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: widget.colorScheme.onSurfaceVariant,
                    fontSize: ResponsiveUtils.getResponsiveFontSize(
                      context,
                      12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPicker() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppConstants.borderRadiusXLarge),
      child: ColorPicker(
        color: _tempColor,
        onColorChanged: (color) => setState(() => _tempColor = color),
        borderRadius: AppConstants.borderRadiusMedium,
        padding: EdgeInsets.zero,
        spacing: AppConstants.spacingS,
        runSpacing: AppConstants.spacingS,
        wheelDiameter: widget.isMobile ? 180 : 220,
        wheelWidth: AppConstants.spacingL,
        wheelSquarePadding: AppConstants.spacingS,
        wheelSquareBorderRadius: AppConstants.spacingS,
        wheelHasBorder: false,
        enableShadesSelection: false,
        enableTonalPalette: true,
        tonalColorSameSize: true,
        enableOpacity: false,
        actionButtons: const ColorPickerActionButtons(
          visualDensity: VisualDensity.compact,
          dialogActionButtons: false,
        ),
        pickersEnabled: const {
          ColorPickerType.accent: false,
          ColorPickerType.primary: true,
          ColorPickerType.wheel: false,
          ColorPickerType.both: false,
          ColorPickerType.bw: false,
          ColorPickerType.custom: false,
        },
      ),
    );
  }

  Widget _buildActions() {
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingL),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: widget.colorScheme.outlineVariant.withValues(alpha: 0.5),
            width: AppConstants.borderWidthThin,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => NavigationHelper.back(),
            child: Text(
              'cancel'.tr,
              style: TextStyle(
                fontSize: ResponsiveUtils.getResponsiveFontSize(context, 14),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(width: AppConstants.spacingS),
          FilledButton(
            onPressed: () => NavigationHelper.back(result: _tempColor),
            child: Text(
              'select'.tr,
              style: TextStyle(
                fontSize: ResponsiveUtils.getResponsiveFontSize(context, 14),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== Editing Controller ====================

class _EditingController extends ChangeNotifier {
  _EditingController(
    this.initialTitle,
    this.initialDescription,
    this.initialColor,
    this.initialLecturers,
    this.initialCourseType,
    this.initialClassDay,
    this.initialClassTime,
    this.initialRoom,
    this.initialStartDate,
  ) {
    _initializeListeners();
  }

  final String? initialTitle;
  final String? initialDescription;
  final Color? initialColor;
  final String? initialLecturers;
  final String? initialCourseType;
  final String? initialClassDay;
  final String? initialClassTime;
  final String? initialRoom;
  final String? initialStartDate;

  final title = ValueNotifier<String?>(null);
  final description = ValueNotifier<String?>(null);
  final color = ValueNotifier<Color?>(null);
  final lecturers = ValueNotifier<String?>(null);
  final courseType = ValueNotifier<String?>(null);
  final classDay = ValueNotifier<String?>(null);
  final classTime = ValueNotifier<String?>(null);
  final room = ValueNotifier<String?>(null);
  final startDate = ValueNotifier<String?>(null);
  final _canCompose = ValueNotifier<bool>(false);

  ValueListenable<bool> get canCompose => _canCompose;

  void _initializeListeners() {
    title.value = initialTitle;
    description.value = initialDescription;
    color.value = initialColor;
    lecturers.value = initialLecturers;
    courseType.value = initialCourseType;
    classDay.value = initialClassDay;
    classTime.value = initialClassTime;
    room.value = initialRoom;
    startDate.value = initialStartDate;

    title.addListener(_updateCanCompose);
    description.addListener(_updateCanCompose);
    color.addListener(_updateCanCompose);
    lecturers.addListener(_updateCanCompose);
    courseType.addListener(_updateCanCompose);
    classDay.addListener(_updateCanCompose);
    classTime.addListener(_updateCanCompose);
    room.addListener(_updateCanCompose);
    startDate.addListener(_updateCanCompose);
  }

  void _updateCanCompose() {
    _canCompose.value =
        title.value != initialTitle ||
        description.value != initialDescription ||
        color.value != initialColor ||
        lecturers.value != initialLecturers ||
        courseType.value != initialCourseType ||
        classDay.value != initialClassDay ||
        classTime.value != initialClassTime ||
        room.value != initialRoom ||
        startDate.value != initialStartDate;
  }

  @override
  void dispose() {
    title.removeListener(_updateCanCompose);
    description.removeListener(_updateCanCompose);
    color.removeListener(_updateCanCompose);
    lecturers.removeListener(_updateCanCompose);
    courseType.removeListener(_updateCanCompose);
    classDay.removeListener(_updateCanCompose);
    classTime.removeListener(_updateCanCompose);
    room.removeListener(_updateCanCompose);
    startDate.removeListener(_updateCanCompose);

    title.dispose();
    description.dispose();
    color.dispose();
    lecturers.dispose();
    courseType.dispose();
    classDay.dispose();
    classTime.dispose();
    room.dispose();
    startDate.dispose();
    _canCompose.dispose();
    super.dispose();
  }
}
