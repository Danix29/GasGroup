import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../data/repositories/trip_repository.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/settlement_models.dart';
import '../../domain/models/trip_models.dart';
import '../today/special_trip_sheet.dart';
import '../today/today_shared_widgets.dart';

const List<String> _fullWeekdaysEs = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

const List<String> _fullMonthsEs = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Formats [date] as `'Viernes, 11 de diciembre'` in Spanish.
String formatSpanishFullDate(DateTime date) {
  final weekday = _fullWeekdaysEs[date.weekday - 1];
  final month = _fullMonthsEs[date.month - 1];
  return '$weekday, ${date.day} de $month';
}

/// Opens the modal bottom sheet displaying trips, actions, and activity logs
/// for [date].
Future<void> showDayDetailSheet(
  BuildContext context, {
  required DateTime date,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DayDetailSheet(
      date: normalizeCalendarDate(date),
    ),
  );
}

/// Bottom sheet showing all trips, participant shares, CRUD actions, and day
/// activity logs for a selected calendar date.
class DayDetailSheet extends ConsumerStatefulWidget {
  const DayDetailSheet({
    super.key,
    required this.date,
  });

  final DateTime date;

  @override
  ConsumerState<DayDetailSheet> createState() => _DayDetailSheetState();
}

class _DayDetailSheetState extends ConsumerState<DayDetailSheet> {
  bool _isBusy = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  Widget build(BuildContext context) {
    final normalizedDate = normalizeCalendarDate(widget.date);
    final yearMonth = formatYearMonth(normalizedDate);

    final tripsAsync = ref.watch(monthTripsProvider(yearMonth));
    final closedMonths =
        ref.watch(closedMonthsProvider).value ?? const <String>{};
    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    final logsAsync = ref.watch(activityLogsProvider);

    final isMonthClosed = closedMonths.contains(yearMonth);
    final membersById = <String, Member>{
      for (final m in members) m.id: m,
    };

    final monthTrips = tripsAsync.value ?? const <Trip>[];
    final dayTrips = _sortedDayTrips(monthTrips, normalizedDate);
    final dayTripIds = dayTrips
        .map((t) => t.id)
        .where((id) => id.isNotEmpty)
        .toSet();

    final allLogs = logsAsync.value ?? const <ActivityLogEntry>[];
    final dayLogs = allLogs
        .where((entry) => entry.tripId != null && dayTripIds.contains(entry.tripId))
        .toList(growable: false);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DaySheetHeader(
              date: normalizedDate,
              isMonthClosed: isMonthClosed,
              dayTrips: dayTrips,
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              _StatusBanner(
                message: _statusMessage!,
                isError: _statusIsError,
              ),
            ],
            const SizedBox(height: 14),
            if (tripsAsync.isLoading && !tripsAsync.hasValue)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (tripsAsync.hasError && !tripsAsync.hasValue)
              _EmptyOrErrorCard(
                icon: Icons.cloud_off_rounded,
                message: 'No se pudieron cargar los viajes de este día.',
                action: TextButton.icon(
                  onPressed: () => ref.invalidate(monthTripsProvider(yearMonth)),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar'),
                ),
              )
            else if (dayTrips.isEmpty)
              _EmptyDayCard(
                isMonthClosed: isMonthClosed,
                onLogStandard: () => _openStandardTripInToday(normalizedDate),
                onAddSpecial: () => showSpecialTripSheet(
                  context,
                  date: normalizedDate,
                ),
              )
            else ...[
              for (var i = 0; i < dayTrips.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                _TripDetailCard(
                  trip: dayTrips[i],
                  membersById: membersById,
                  isMonthClosed: isMonthClosed,
                  isBusy: _isBusy,
                  onEdit: () => _editTrip(dayTrips[i]),
                  onDuplicate: () => _duplicateTrip(
                    dayTrips[i],
                    closedMonthsSnapshot: closedMonths,
                  ),
                  onDelete: () => _confirmAndDeleteTrip(dayTrips[i]),
                ),
              ],
            ],
            const SizedBox(height: 18),
            Divider(height: 1, color: ext.subtleBorderColor),
            const SizedBox(height: 14),
            _ActivityLogSection(
              dayLogs: dayLogs,
              membersById: membersById,
              isLoading: logsAsync.isLoading && !logsAsync.hasValue,
            ),
            if (dayTrips.isNotEmpty && !isMonthClosed) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _isBusy
                      ? null
                      : () => showSpecialTripSheet(
                            context,
                            date: normalizedDate,
                          ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('+ Viaje especial'),
                ),
              ),
            ],
            if (isMonthClosed) ...[
              const SizedBox(height: 6),
              Text(
                'Los viajes de un mes cerrado son de solo lectura.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Trip> _sortedDayTrips(List<Trip> monthTrips, DateTime normalizedDate) {
    final standard = <Trip>[];
    final special = <Trip>[];
    for (final trip in monthTrips) {
      if (normalizeCalendarDate(trip.tripDate) != normalizedDate) continue;
      if (trip.isSpecial) {
        special.add(trip);
      } else {
        standard.add(trip);
      }
    }
    return [...standard, ...special];
  }

  void _openStandardTripInToday(DateTime date) {
    final router = GoRouter.maybeOf(context);
    final todayNotifier = ref.read(selectedTodayDateProvider.notifier);
    final navigator = Navigator.of(context);
    todayNotifier.setDate(date);
    navigator.pop();
    router?.go('/today');
  }

  void _editTrip(Trip trip) {
    if (_isBusy) return;
    if (trip.isSpecial && !trip.isSplitCar) {
      showSpecialTripSheet(
        context,
        date: trip.tripDate,
        existingTrip: trip,
      );
      return;
    }
    _openStandardTripInToday(trip.tripDate);
  }

  Future<void> _duplicateTrip(
    Trip trip, {
    required Set<String> closedMonthsSnapshot,
  }) async {
    if (_isBusy) return;

    final sourceDate = normalizeCalendarDate(trip.tripDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: sourceDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      selectableDayPredicate: (day) {
        final ym = formatYearMonth(day);
        return !closedMonthsSnapshot.contains(ym) ||
            normalizeCalendarDate(day) == sourceDate;
      },
    );
    if (picked == null || !mounted) return;

    final targetDate = normalizeCalendarDate(picked);
    final targetYearMonth = formatYearMonth(targetDate);
    final latestClosed =
        ref.read(closedMonthsProvider).value ?? const <String>{};
    if (latestClosed.contains(targetYearMonth)) {
      _setStatus(
        'El mes de destino ($targetYearMonth) está cerrado y no permite duplicar viajes.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final activeMember = ref.read(activeMemberProvider);
    final actorId = activeMember?.id ?? '';
    final actorName = activeMember?.name ?? 'Un miembro';

    final copiedParticipants = trip.participants
        .map(
          (p) => TripParticipant(
            memberId: p.memberId,
            leg: p.leg,
            shareAmount: p.shareAmount,
          ),
        )
        .toList(growable: false);

    final copiedTrip = Trip(
      groupId: trip.groupId,
      tripDate: targetDate,
      isSpecial: trip.isSpecial,
      mode: trip.mode,
      distanceKm: trip.distanceKm,
      fuelPricePerL: trip.fuelPricePerL,
      fuelSourceLabel: trip.fuelSourceLabel,
      totalCost: trip.totalCost,
      driverMemberId: trip.driverMemberId,
      notes: trip.notes,
      createdBy: actorId.isEmpty ? null : actorId,
      updatedBy: actorId.isEmpty ? null : actorId,
    );

    try {
      final repo = ref.read(tripRepositoryProvider);
      if (trip.isSpecial) {
        await repo.createSpecialTrip(
          trip: copiedTrip,
          participants: copiedParticipants,
          actorMemberId: actorId,
          actorName: actorName,
        );
      } else {
        await repo.upsertStandardTrip(
          trip: copiedTrip,
          participants: copiedParticipants,
          actorMemberId: actorId,
          actorName: actorName,
        );
      }

      if (!mounted) return;
      final successText =
          'Viaje duplicado al ${formatSpanishShortDate(targetDate)}';
      setState(() {
        _isBusy = false;
        _statusMessage = successText;
        _statusIsError = false;
      });
      messenger?.showSnackBar(SnackBar(content: Text(successText)));
    } on MonthClosedException {
      if (!mounted) return;
      const errorText =
          'El mes de destino está cerrado y no permite duplicar viajes.';
      setState(() {
        _isBusy = false;
        _statusMessage = errorText;
        _statusIsError = true;
      });
      messenger?.showSnackBar(const SnackBar(content: Text(errorText)));
    } catch (_) {
      if (!mounted) return;
      const errorText = 'No se pudo duplicar el viaje. Inténtalo de nuevo.';
      setState(() {
        _isBusy = false;
        _statusMessage = errorText;
        _statusIsError = true;
      });
      messenger?.showSnackBar(const SnackBar(content: Text(errorText)));
    }
  }

  Future<void> _confirmAndDeleteTrip(Trip trip) async {
    if (_isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          trip.isSpecial ? 'Eliminar viaje especial' : 'Eliminar viaje',
        ),
        content: Text(
          '¿Seguro que quieres eliminar este viaje del ${formatSpanishShortDate(trip.tripDate)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final activeMember = ref.read(activeMemberProvider);
    final summary = trip.isSpecial
        ? (trip.notes?.trim().isNotEmpty == true
            ? 'viaje especial "${trip.notes!.trim()}"'
            : 'un viaje especial')
        : trip.isNoTrip
            ? 'registro sin viaje del ${formatSpanishShortDate(trip.tripDate)}'
            : 'viaje (${trip.mode.label}) del ${formatSpanishShortDate(trip.tripDate)}';

    try {
      await ref.read(tripRepositoryProvider).deleteTrip(
            groupId: trip.groupId,
            tripId: trip.id,
            yearMonth: trip.yearMonth,
            actorMemberId: activeMember?.id ?? '',
            actorName: activeMember?.name ?? 'Un miembro',
            tripSummary: summary,
          );

      if (!mounted) return;
      const deletedText = 'Viaje eliminado';
      setState(() {
        _isBusy = false;
        _statusMessage = deletedText;
        _statusIsError = false;
      });
      messenger?.showSnackBar(const SnackBar(content: Text(deletedText)));
    } on MonthClosedException {
      if (!mounted) return;
      const errorText = 'El mes está cerrado y no permite eliminar viajes.';
      setState(() {
        _isBusy = false;
        _statusMessage = errorText;
        _statusIsError = true;
      });
      messenger?.showSnackBar(const SnackBar(content: Text(errorText)));
    } catch (_) {
      if (!mounted) return;
      const errorText = 'No se pudo eliminar el viaje. Inténtalo de nuevo.';
      setState(() {
        _isBusy = false;
        _statusMessage = errorText;
        _statusIsError = true;
      });
      messenger?.showSnackBar(const SnackBar(content: Text(errorText)));
    }
  }

  void _setStatus(String message, {required bool isError}) {
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }
}

class _DaySheetHeader extends StatelessWidget {
  const _DaySheetHeader({
    required this.date,
    required this.isMonthClosed,
    required this.dayTrips,
  });

  final DateTime date;
  final bool isMonthClosed;
  final List<Trip> dayTrips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final dayTotal = dayTrips.fold<double>(0.0, (sum, t) => sum + t.totalCost);
    final hasOnlyNoTrips =
        dayTrips.isNotEmpty && dayTrips.every((t) => t.isNoTrip);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatSpanishFullDate(date),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dayTrips.isEmpty
                    ? '${date.year}'
                    : (hasOnlyNoTrips
                        ? '${date.year} · No fue nadie'
                        : '${date.year} · Total del día: ${CurrencyFormat.euros(dayTotal)}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (isMonthClosed) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: ext.pendingColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: ext.pendingColor.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: ext.pendingColor,
                ),
                const SizedBox(width: 5),
                Text(
                  'Mes cerrado',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ext.pendingColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final accentColor = isError ? colorScheme.error : ext.paidColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            size: 18,
            color: accentColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDayCard extends StatelessWidget {
  const _EmptyDayCard({
    required this.isMonthClosed,
    required this.onLogStandard,
    required this.onAddSpecial,
  });

  final bool isMonthClosed;
  final VoidCallback onLogStandard;
  final VoidCallback onAddSpecial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_outlined,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No hay viajes registrados este día.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (!isMonthClosed) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onLogStandard,
              icon: const Icon(Icons.edit_calendar_rounded, size: 18),
              label: const Text('Apuntar viaje estándar'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: onAddSpecial,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('+ Viaje especial'),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Este mes está cerrado y no admite nuevos viajes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyOrErrorCard extends StatelessWidget {
  const _EmptyOrErrorCard({
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        children: [
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          if (action != null) ...[
            const SizedBox(height: 6),
            action!,
          ],
        ],
      ),
    );
  }
}

class _TripDetailCard extends StatelessWidget {
  const _TripDetailCard({
    required this.trip,
    required this.membersById,
    required this.isMonthClosed,
    required this.isBusy,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  final Trip trip;
  final Map<String, Member> membersById;
  final bool isMonthClosed;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final actionsDisabled = isMonthClosed || isBusy;

    if (trip.isNoTrip) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.event_busy_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No fue nadie · ${CurrencyFormat.euros(0.0)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Día registrado sin desplazamientos en coche compartido.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: actionsDisabled ? null : onEdit,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar'),
                  ),
                  OutlinedButton.icon(
                    onPressed: actionsDisabled ? null : onDelete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          actionsDisabled ? null : colorScheme.error,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Eliminar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final distanceLabel = trip.distanceKm > 0
        ? '${trip.distanceKm.toStringAsFixed(1)} km'
        : 'Coste fijo';

    final fuelSnapshot = trip.fuelSourceLabel.trim().isNotEmpty
        ? '${CurrencyFormat.pricePerLiter(trip.fuelPricePerL)} · ${trip.fuelSourceLabel.trim()}'
        : CurrencyFormat.pricePerLiter(trip.fuelPricePerL);

    final notesText = trip.notes?.trim() ?? '';
    final rawDriverId = trip.driverMemberId?.trim();
    final hasCustomDriver = rawDriverId != null && rawDriverId.isNotEmpty;
    final customDriverName = hasCustomDriver
        ? (membersById[rawDriverId]?.name ?? 'otro miembro')
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (trip.isSpecial)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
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
                                size: 14,
                                color: colorScheme.onSecondaryContainer,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Especial',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.directions_car_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              trip.mode.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: ext.subtleBorderColor),
                        ),
                        child: Text(
                          distanceLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (customDriverName != null)
                        Container(
                          key: ValueKey('trip_driver_chip_${trip.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.directions_car_rounded,
                                size: 12,
                                color: colorScheme.onTertiaryContainer,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Conduce $customDriverName',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onTertiaryContainer,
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
                Text(
                  CurrencyFormat.euros(trip.totalCost),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (trip.isSpecial) ...[
              const SizedBox(height: 8),
              Text(
                notesText.isNotEmpty ? notesText : 'Viaje especial',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ] else if (notesText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                notesText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.local_gas_station_rounded,
                  size: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    fuelSnapshot,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: ext.subtleBorderColor),
            const SizedBox(height: 10),
            if (trip.participants.isEmpty)
              Text(
                'Sin participantes registrados.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < trip.participants.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    _ParticipantBreakdownRow(
                      participant: trip.participants[i],
                      member: membersById[trip.participants[i].memberId],
                    ),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: actionsDisabled ? null : onEdit,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Editar'),
                ),
                OutlinedButton.icon(
                  onPressed: actionsDisabled ? null : onDuplicate,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Duplicar'),
                ),
                OutlinedButton.icon(
                  onPressed: actionsDisabled ? null : onDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        actionsDisabled ? null : colorScheme.error,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Eliminar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ParticipantBreakdownRow extends StatelessWidget {
  const _ParticipantBreakdownRow({
    required this.participant,
    required this.member,
  });

  final TripParticipant participant;
  final Member? member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final memberName = member?.name ?? 'Miembro eliminado';
    final isArchived = member != null && !member!.isActive;

    return Row(
      children: [
        MemberAvatarBadge(
          colorHex: member?.colorHex ?? '#64748B',
          avatarIcon: member?.avatarIcon ?? 'person',
          radius: 13,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: memberName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    if (isArchived)
                      TextSpan(
                        text: ' (archivado)',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                participant.leg.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          CurrencyFormat.euros(participant.shareAmount),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ActivityLogSection extends StatelessWidget {
  const _ActivityLogSection({
    required this.dayLogs,
    required this.membersById,
    required this.isLoading,
  });

  final List<ActivityLogEntry> dayLogs;
  final Map<String, Member> membersById;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.history_rounded,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              'Actividad de este día',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else if (dayLogs.isEmpty)
          Text(
            'Sin actividad registrada para este día.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < dayLogs.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _ActivityLogRow(
                  entry: dayLogs[i],
                  actor: dayLogs[i].actorMemberId != null
                      ? membersById[dayLogs[i].actorMemberId!]
                      : null,
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _ActivityLogRow extends StatelessWidget {
  const _ActivityLogRow({
    required this.entry,
    required this.actor,
  });

  final ActivityLogEntry entry;
  final Member? actor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final actorColor = actor != null
        ? parseMemberColor(actor!.colorHex, colorScheme.primary)
        : colorScheme.onSurfaceVariant;

    final timeLabel = entry.createdAt != null
        ? _formatHourMinute(entry.createdAt!.toLocal())
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: actorColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            entry.summary,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
        ),
        if (timeLabel != null) ...[
          const SizedBox(width: 8),
          Text(
            timeLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }

  static String _formatHourMinute(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
