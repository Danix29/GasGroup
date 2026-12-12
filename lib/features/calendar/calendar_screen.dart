import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../today/today_shared_widgets.dart';
import 'day_detail_sheet.dart';

const List<String> _weekdayHeadersEs = [
  'L',
  'M',
  'X',
  'J',
  'V',
  'S',
  'D',
];

String _formatIsoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

(int year, int month) _parseYearMonthSafe(String yearMonth) {
  final parts = yearMonth.split('-');
  if (parts.length == 2) {
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y != null && m != null && m >= 1 && m <= 12) {
      return (y, m);
    }
  }
  final now = DateTime.now();
  return (now.year, now.month);
}

/// "Calendario" tab screen: monthly carpool grid with member dots, daily totals,
/// special-trip indicators, legend summary, and day detail bottom sheet.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupAsync = ref.watch(currentGroupProvider);
    final membersAsync = ref.watch(groupMembersProvider);
    final selectedYearMonth = ref.watch(selectedYearMonthProvider);
    final tripsAsync = ref.watch(monthTripsProvider(selectedYearMonth));
    final closedMonths =
        ref.watch(closedMonthsProvider).value ?? const <String>{};

    final group = groupAsync.value;
    final members = membersAsync.value ?? const <Member>[];
    final monthTrips = tripsAsync.value ?? const <Trip>[];
    final isMonthClosed = closedMonths.contains(selectedYearMonth);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    if (group == null && groupAsync.isLoading) {
      return const Scaffold(
        body: SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (group == null) {
      return Scaffold(
        body: SafeArea(
          child: GroupLoadErrorCard(
            onRetry: () {
              ref.invalidate(currentGroupProvider);
              if (membersAsync.hasError) {
                ref.invalidate(groupMembersProvider);
              }
            },
            onBackToStart: () =>
                ref.read(sessionProvider.notifier).clearSession(),
          ),
        ),
      );
    }

    final (year, month) = _parseYearMonthSafe(selectedYearMonth);
    final normalizedYearMonth = formatYearMonth(DateTime(year, month, 1));
    final today = normalizeCalendarDate(DateTime.now());
    final currentYearMonth = formatYearMonth(today);

    final membersById = <String, Member>{
      for (final m in members) m.id: m,
    };

    final tripsByDay = <int, List<Trip>>{};
    final participantIdsInMonth = <String>{};
    var monthTotal = 0.0;
    var specialCount = 0;

    for (final trip in monthTrips) {
      final d = normalizeCalendarDate(trip.tripDate);
      if (d.year == year && d.month == month) {
        tripsByDay.putIfAbsent(d.day, () => <Trip>[]).add(trip);
      }
      monthTotal += trip.totalCost;
      if (trip.isSpecial) {
        specialCount++;
      }
      if (trip.driverMemberId != null &&
          trip.driverMemberId!.trim().isNotEmpty) {
        participantIdsInMonth.add(trip.driverMemberId!);
      }
      for (final p in trip.participants) {
        participantIdsInMonth.add(p.memberId);
      }
    }

    final legendMembers = members
        .where((m) => m.isActive || participantIdsInMonth.contains(m.id))
        .toList(growable: false);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CalendarHeader(
                groupName: group.name,
                isMonthClosed: isMonthClosed,
                showJumpToCurrentMonth: normalizedYearMonth != currentYearMonth,
                onJumpToCurrentMonth: () => ref
                    .read(selectedYearMonthProvider.notifier)
                    .setFromDate(today),
              ),
              const SizedBox(height: 10),
              _MonthStepperBar(
                yearMonth: normalizedYearMonth,
                onStepMonths: (delta) => ref
                    .read(selectedYearMonthProvider.notifier)
                    .stepMonths(delta),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (tripsAsync.isLoading && !tripsAsync.hasValue) ...[
                        const LinearProgressIndicator(minHeight: 2),
                        const SizedBox(height: 8),
                      ],
                      if (tripsAsync.hasError && !tripsAsync.hasValue)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer
                                  .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cloud_off_rounded,
                                  size: 16,
                                  color: colorScheme.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Error al cargar los viajes del mes.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => ref.invalidate(
                                    monthTripsProvider(selectedYearMonth),
                                  ),
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      _WeekdayHeaderRow(),
                      const SizedBox(height: 6),
                      _MonthCalendarGrid(
                        year: year,
                        month: month,
                        today: today,
                        tripsByDay: tripsByDay,
                        members: members,
                        membersById: membersById,
                        ext: ext,
                        onTapDay: (date) =>
                            showDayDetailSheet(context, date: date),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _LegendAndSummaryCard(
                tripCount: monthTrips.where((t) => !t.isNoTrip).length,
                specialCount: specialCount,
                monthTotal: monthTotal,
                legendMembers: legendMembers,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarHeader extends StatelessWidget {
  const _CalendarHeader({
    required this.groupName,
    required this.isMonthClosed,
    required this.showJumpToCurrentMonth,
    required this.onJumpToCurrentMonth,
  });

  final String? groupName;
  final bool isMonthClosed;
  final bool showJumpToCurrentMonth;
  final VoidCallback onJumpToCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final statusColor = isMonthClosed ? ext.pendingColor : ext.paidColor;
    final statusLabel = isMonthClosed ? 'Cerrado' : 'Abierto';
    final statusIcon = isMonthClosed
        ? Icons.lock_outline_rounded
        : Icons.event_available_rounded;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Calendario',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (groupName != null && groupName!.isNotEmpty)
                Text(
                  groupName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (showJumpToCurrentMonth) ...[
          TextButton(
            onPressed: onJumpToCurrentMonth,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: const Text('Este mes'),
          ),
          const SizedBox(width: 4),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: statusColor.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, size: 14, color: statusColor),
              const SizedBox(width: 5),
              Text(
                statusLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MonthStepperBar extends StatelessWidget {
  const _MonthStepperBar({
    required this.yearMonth,
    required this.onStepMonths,
  });

  final String yearMonth;
  final ValueChanged<int> onStepMonths;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Mes anterior',
            visualDensity: VisualDensity.compact,
            onPressed: () => onStepMonths(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Center(
              child: Text(
                CurrencyFormat.monthYearEs(yearMonth),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            visualDensity: VisualDensity.compact,
            onPressed: () => onStepMonths(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _WeekdayHeaderRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        for (var i = 0; i < _weekdayHeadersEs.length; i++)
          Expanded(
            child: Center(
              child: Text(
                _weekdayHeadersEs[i],
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: i >= 5
                      ? colorScheme.onSurfaceVariant.withValues(alpha: 0.75)
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MonthCalendarGrid extends StatelessWidget {
  const _MonthCalendarGrid({
    required this.year,
    required this.month,
    required this.today,
    required this.tripsByDay,
    required this.members,
    required this.membersById,
    required this.ext,
    required this.onTapDay,
  });

  final int year;
  final int month;
  final DateTime today;
  final Map<int, List<Trip>> tripsByDay;
  final List<Member> members;
  final Map<String, Member> membersById;
  final GasGroupThemeExtension ext;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(year, month, 1);
    final leadingEmpty = firstOfMonth.weekday - 1;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final totalSlots = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;
    final weekCount = totalSlots ~/ 7;

    return Column(
      children: [
        for (var week = 0; week < weekCount; week++) ...[
          if (week > 0) const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var col = 0; col < 7; col++) ...[
                if (col > 0) const SizedBox(width: 3),
                Expanded(
                  child: _buildSlotCell(
                    slotIndex: week * 7 + col,
                    leadingEmpty: leadingEmpty,
                    daysInMonth: daysInMonth,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSlotCell({
    required int slotIndex,
    required int leadingEmpty,
    required int daysInMonth,
  }) {
    final dayNumber = slotIndex - leadingEmpty + 1;
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 62);
    }

    final cellDate = DateTime(year, month, dayNumber);
    final dayTrips = tripsByDay[dayNumber] ?? const <Trip>[];
    final isToday = cellDate == today;
    final hasSpecial = dayTrips.any((t) => t.isSpecial);
    final hasOnlyNoTrips =
        dayTrips.isNotEmpty && dayTrips.every((t) => t.isNoTrip);
    final dayTotal = dayTrips.fold<double>(0.0, (sum, t) => sum + t.totalCost);
    final participantIds = _distinctOrderedParticipantIds(dayTrips);

    return _CalendarDayCell(
      date: cellDate,
      isToday: isToday,
      hasTrips: dayTrips.isNotEmpty,
      hasOnlyNoTrips: hasOnlyNoTrips,
      hasSpecial: hasSpecial,
      dayTotal: dayTotal,
      participantIds: participantIds,
      membersById: membersById,
      ext: ext,
      onTap: () => onTapDay(cellDate),
    );
  }

  List<String> _distinctOrderedParticipantIds(List<Trip> dayTrips) {
    if (dayTrips.isEmpty) return const <String>[];
    final presentIds = <String>{};
    for (final trip in dayTrips) {
      for (final p in trip.participants) {
        presentIds.add(p.memberId);
      }
    }
    if (presentIds.isEmpty) return const <String>[];

    final ordered = <String>[];
    for (final member in members) {
      if (presentIds.remove(member.id)) {
        ordered.add(member.id);
      }
    }
    ordered.addAll(presentIds);
    return ordered;
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.date,
    required this.isToday,
    required this.hasTrips,
    required this.hasOnlyNoTrips,
    required this.hasSpecial,
    required this.dayTotal,
    required this.participantIds,
    required this.membersById,
    required this.ext,
    required this.onTap,
  });

  final DateTime date;
  final bool isToday;
  final bool hasTrips;
  final bool hasOnlyNoTrips;
  final bool hasSpecial;
  final double dayTotal;
  final List<String> participantIds;
  final Map<String, Member> membersById;
  final GasGroupThemeExtension ext;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isoDate = _formatIsoDate(date);

    final bgColor = isToday
        ? colorScheme.primary.withValues(alpha: 0.12)
        : (hasOnlyNoTrips
            ? colorScheme.surfaceContainerLow.withValues(alpha: 0.5)
            : (hasTrips ? colorScheme.surfaceContainerLow : Colors.transparent));
    final borderColor = isToday
        ? colorScheme.primary
        : (hasOnlyNoTrips
            ? ext.subtleBorderColor.withValues(alpha: 0.65)
            : (hasTrips
                ? ext.subtleBorderColor
                : ext.subtleBorderColor.withValues(alpha: 0.35)));

    return Semantics(
      button: true,
      label: hasOnlyNoTrips
          ? 'Día ${date.day}, sin viaje'
          : (hasTrips
              ? 'Día ${date.day}, ${CurrencyFormat.euros(dayTotal)}'
              : 'Día ${date.day}'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('calendar_day_$isoDate'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: borderColor,
                width: isToday ? 1.4 : 0.85,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 21,
                        height: 21,
                        alignment: Alignment.center,
                        decoration: isToday
                            ? BoxDecoration(
                                color: colorScheme.primary,
                                shape: BoxShape.circle,
                              )
                            : null,
                        child: Text(
                          '${date.day}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isToday
                                ? colorScheme.onPrimary
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (participantIds.isNotEmpty)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 2,
                        runSpacing: 2,
                        children: [
                          for (final memberId in participantIds)
                            Container(
                              key: ValueKey('calendar_dot_${isoDate}_$memberId'),
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: parseMemberColor(
                                  membersById[memberId]?.colorHex ?? '',
                                  colorScheme.primary,
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      )
                    else if (hasOnlyNoTrips)
                      SizedBox(
                        height: 10,
                        child: Center(
                          child: Icon(
                            Icons.remove_rounded,
                            size: 10,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 6),
                    const SizedBox(height: 3),
                    if (hasOnlyNoTrips)
                      SizedBox(
                        height: 13,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Sin viaje',
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else if (hasTrips)
                      SizedBox(
                        height: 13,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            CurrencyFormat.euros(dayTotal),
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 13),
                  ],
                ),
                if (hasSpecial)
                  Positioned(
                    top: -1,
                    right: -1,
                    child: Tooltip(
                      message: 'Incluye viaje especial',
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.star_rounded,
                          size: 10,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendAndSummaryCard extends StatelessWidget {
  const _LegendAndSummaryCard({
    required this.tripCount,
    required this.specialCount,
    required this.monthTotal,
    required this.legendMembers,
  });

  final int tripCount;
  final int specialCount;
  final double monthTotal;
  final List<Member> legendMembers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final tripsLabel = tripCount == 1 ? '1 viaje' : '$tripCount viajes';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        tripsLabel,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (specialCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 12,
                                color: colorScheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                specialCount == 1
                                    ? '1 especial'
                                    : '$specialCount especiales',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Total del mes',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      CurrencyFormat.euros(monthTotal),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colorScheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (legendMembers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Divider(height: 1, color: ext.subtleBorderColor),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final member in legendMembers)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: parseMemberColor(
                              member.colorHex,
                              colorScheme.primary,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            member.isActive
                                ? member.name
                                : '${member.name} (archivado)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: member.isActive
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurfaceVariant,
                              fontStyle: member.isActive
                                  ? FontStyle.normal
                                  : FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
