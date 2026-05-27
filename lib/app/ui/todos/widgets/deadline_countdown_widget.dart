import 'dart:async';
import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:anoschedule/app/data/db.dart';
import 'package:anoschedule/app/utils/responsive_utils.dart';

/// Widget yang menampilkan countdown deadline tugas kuliah (assignment only).
/// Hanya menampilkan tugas yang:
/// - Bertipe [TodoType.assignment]
/// - Statusnya masih [TodoStatus.active]
/// - Memiliki deadline ([todoCompletedTime] tidak null)
///
/// [taskColor] bersifat opsional. Jika null, menggunakan warna primary tema.
class DeadlineCountdownWidget extends StatefulWidget {
  const DeadlineCountdownWidget({
    super.key,
    required this.todos,
    this.taskColor,
  });

  /// List semua todos yang akan disaring untuk tugas yang punya deadline
  final List<Todos> todos;

  /// Warna aksen. Jika null, memakai [ColorScheme.primary] dari tema.
  final Color? taskColor;

  @override
  State<DeadlineCountdownWidget> createState() =>
      _DeadlineCountdownWidgetState();
}

class _DeadlineCountdownWidgetState extends State<DeadlineCountdownWidget> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Refresh setiap menit agar countdown selalu up-to-date
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Ambil tugas assignment yang aktif dan punya deadline, urutkan dari
  /// yang paling dekat deadlinenya
  List<Todos> get _pendingAssignments {
    final now = DateTime.now();
    return widget.todos
        .where(
          (t) =>
              t.type == TodoType.assignment &&
              t.status == TodoStatus.active &&
              t.todoCompletedTime != null,
        )
        .toList()
      ..sort((a, b) {
        final aDeadline = a.todoCompletedTime!;
        final bDeadline = b.todoCompletedTime!;
        // Expired dulu (sudah lewat), lalu yang akan datang dari yg paling dekat
        final aExpired = aDeadline.isBefore(now);
        final bExpired = bDeadline.isBefore(now);
        if (aExpired && !bExpired) return -1;
        if (!aExpired && bExpired) return 1;
        return aDeadline.compareTo(bDeadline);
      });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pendingAssignments;
    if (pending.isEmpty) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveUtils.isMobile(context);
    final accentColor = widget.taskColor ?? colorScheme.primary;

    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 24,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
          width: 1.2,
        ),
        color: colorScheme.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header panel
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    IconsaxPlusBold.timer_1,
                    size: 16,
                    color: accentColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Deadline Tugas Kuliah',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${pending.length} tugas',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // List item tugas dengan deadline
          ...pending.asMap().entries.map((entry) {
            final idx = entry.key;
            final todo = entry.value;
            final isLast = idx == pending.length - 1;

            return _DeadlineItem(
              todo: todo,
              isLast: isLast,
            );
          }),
        ],
      ),
    );
  }
}

class _DeadlineItem extends StatelessWidget {
  const _DeadlineItem({
    required this.todo,
    required this.isLast,
  });

  final Todos todo;
  final bool isLast;

  /// Menghitung sisa waktu dari sekarang ke deadline
  _CountdownResult _calculateCountdown() {
    final now = DateTime.now();
    final deadline = todo.todoCompletedTime!;
    final diff = deadline.difference(now);

    if (diff.isNegative) {
      // Sudah melewati deadline
      final overDiff = now.difference(deadline);
      final overDays = overDiff.inDays;
      final overHours = overDiff.inHours % 24;
      return _CountdownResult(
        isExpired: true,
        days: overDays,
        hours: overHours,
        minutes: overDiff.inMinutes % 60,
        deadline: deadline,
      );
    }

    return _CountdownResult(
      isExpired: false,
      days: diff.inDays,
      hours: diff.inHours % 24,
      minutes: diff.inMinutes % 60,
      deadline: deadline,
    );
  }

  /// Tentukan level urgensi berdasarkan sisa hari
  _UrgencyLevel _getUrgencyLevel(_CountdownResult result) {
    if (result.isExpired) return _UrgencyLevel.expired;
    if (result.days == 0 && result.hours < 6) return _UrgencyLevel.critical;
    if (result.days == 0) return _UrgencyLevel.urgent;
    if (result.days <= 2) return _UrgencyLevel.warning;
    if (result.days <= 7) return _UrgencyLevel.moderate;
    return _UrgencyLevel.safe;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final countdown = _calculateCountdown();
    final urgency = _getUrgencyLevel(countdown);

    final urgencyColor = _urgencyColor(urgency, colorScheme);
    final urgencyBg = urgencyColor.withValues(alpha: 0.08);

    return Container(
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
        borderRadius: isLast
            ? const BorderRadius.vertical(bottom: Radius.circular(15))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Indikator urgency
            Container(
              width: 4,
              height: 44,
              decoration: BoxDecoration(
                color: urgencyColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 10),

            // Nama tugas & deadline date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    todo.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        IconsaxPlusLinear.calendar_1,
                        size: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _formatDeadlineDate(countdown.deadline),
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Countdown badge
            _CountdownBadge(
              countdown: countdown,
              urgency: urgency,
              urgencyColor: urgencyColor,
              urgencyBg: urgencyBg,
            ),
          ],
        ),
      ),
    );
  }

  Color _urgencyColor(_UrgencyLevel urgency, ColorScheme colorScheme) {
    switch (urgency) {
      case _UrgencyLevel.expired:
        return colorScheme.error;
      case _UrgencyLevel.critical:
        return colorScheme.error;
      case _UrgencyLevel.urgent:
        return Colors.deepOrange;
      case _UrgencyLevel.warning:
        return Colors.orange;
      case _UrgencyLevel.moderate:
        return Colors.amber.shade700;
      case _UrgencyLevel.safe:
        return Colors.green.shade600;
    }
  }

  String _formatDeadlineDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final day = dt.day.toString().padLeft(2, '0');
    final month = months[dt.month - 1];
    final year = dt.year;
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month $year • $hour:$minute';
  }
}

class _CountdownBadge extends StatelessWidget {
  const _CountdownBadge({
    required this.countdown,
    required this.urgency,
    required this.urgencyColor,
    required this.urgencyBg,
  });

  final _CountdownResult countdown;
  final _UrgencyLevel urgency;
  final Color urgencyColor;
  final Color urgencyBg;

  @override
  Widget build(BuildContext context) {
    if (countdown.isExpired) {
      return _buildExpiredBadge(context);
    }

    if (countdown.days == 0) {
      return _buildHoursBadge(context);
    }

    return _buildDaysBadge(context);
  }

  Widget _buildExpiredBadge(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: urgencyBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: urgencyColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(IconsaxPlusBold.warning_2, size: 16, color: urgencyColor),
          const SizedBox(height: 3),
          Text(
            'Lewat!',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: urgencyColor,
            ),
          ),
          if (countdown.days > 0) ...[
            Text(
              '${countdown.days}h',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: urgencyColor,
              ),
            ),
          ] else if (countdown.hours > 0) ...[
            Text(
              '${countdown.hours}j',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: urgencyColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHoursBadge(BuildContext context) {
    final hoursLeft = countdown.hours;
    final minsLeft = countdown.minutes;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: urgencyBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: urgencyColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hoursLeft > 0 ? '${hoursLeft}j ${minsLeft}m' : '${minsLeft}m',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: urgencyColor,
              letterSpacing: -0.5,
            ),
          ),
          Text(
            'tersisa',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: urgencyColor.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDaysBadge(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: urgencyBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: urgencyColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${countdown.days}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: urgencyColor,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                'hari',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: urgencyColor.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          if (countdown.hours > 0)
            Text(
              '${countdown.hours} jam',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: urgencyColor.withValues(alpha: 0.75),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// Data classes & enums
// ============================================================

class _CountdownResult {
  const _CountdownResult({
    required this.isExpired,
    required this.days,
    required this.hours,
    required this.minutes,
    required this.deadline,
  });

  final bool isExpired;
  final int days;
  final int hours;
  final int minutes;
  final DateTime deadline;
}

enum _UrgencyLevel {
  expired, // sudah lewat deadline
  critical, // < 6 jam
  urgent, // hari yang sama, >= 6 jam
  warning, // 1-2 hari lagi
  moderate, // 3-7 hari lagi
  safe, // > 7 hari lagi
}
