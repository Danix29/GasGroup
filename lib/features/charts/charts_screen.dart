import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../today/today_shared_widgets.dart';
import 'attendance_chart.dart';
import 'fuel_history_chart.dart';
import 'member_spend_chart.dart';
import 'monthly_trend_chart.dart';
import 'settlement_panel.dart';

/// Selectable time horizon for the 4 analytics charts on [ChartsScreen].
enum ChartPeriod {
  currentMonth('Mes actual', 32),
  lastThreeMonths('3 meses', 95),
  allTime('Todo el curso', 365);

  const ChartPeriod(this.label, this.fuelLimitDays);

  final String label;
  final int fuelLimitDays;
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

Set<String> _recentThreeMonthKeys(int year, int month) {
  return {
    formatYearMonth(DateTime(year, month - 2, 1)),
    formatYearMonth(DateTime(year, month - 1, 1)),
    formatYearMonth(DateTime(year, month, 1)),
  };
}

List<Trip> _mergeAndFilterTrips({
  required List<Trip> allTrips,
  required List<Trip> monthTrips,
  required ChartPeriod period,
  required String selectedYearMonth,
  required Set<String> threeMonthKeys,
}) {
  final merged = <Trip>[];
  final seenIds = <String>{};

  for (final trip in monthTrips) {
    if (trip.id.isNotEmpty) {
      seenIds.add(trip.id);
    }
    merged.add(trip);
  }
  for (final trip in allTrips) {
    if (trip.id.isNotEmpty) {
      if (seenIds.contains(trip.id)) continue;
      seenIds.add(trip.id);
    } else if (merged.contains(trip)) {
      continue;
    }
    merged.add(trip);
  }

  final filtered = switch (period) {
    ChartPeriod.currentMonth => merged
        .where((t) => t.yearMonth == selectedYearMonth)
        .toList(growable: false),
    ChartPeriod.lastThreeMonths => merged
        .where((t) => threeMonthKeys.contains(t.yearMonth))
        .toList(growable: false),
    ChartPeriod.allTime => merged,
  };

  return List<Trip>.from(filtered)
    ..sort((a, b) => a.tripDate.compareTo(b.tripDate));
}

DateTime _earliestPeriodDate({
  required DateTime monthStart,
  required List<Trip> allTrips,
  required List<Trip> monthTrips,
}) {
  var earliest = monthStart;
  for (final trip in allTrips) {
    final day = normalizeCalendarDate(trip.tripDate);
    if (day.isBefore(earliest)) earliest = day;
  }
  for (final trip in monthTrips) {
    final day = normalizeCalendarDate(trip.tripDate);
    if (day.isBefore(earliest)) earliest = day;
  }
  return earliest;
}

int _computeFuelLookbackDays({
  required ChartPeriod period,
  required int year,
  required int month,
  required DateTime today,
  required List<Trip> allTrips,
  required List<Trip> monthTrips,
}) {
  final monthStart = DateTime(year, month, 1);
  final periodStart = switch (period) {
    ChartPeriod.currentMonth => monthStart,
    ChartPeriod.lastThreeMonths => DateTime(year, month - 2, 1),
    ChartPeriod.allTime => _earliestPeriodDate(
        monthStart: monthStart,
        allTrips: allTrips,
        monthTrips: monthTrips,
      ),
  };

  final utcToday = DateTime.utc(today.year, today.month, today.day);
  final utcPeriodStart =
      DateTime.utc(periodStart.year, periodStart.month, periodStart.day);
  final lookbackToPeriodStart = utcToday.isAfter(utcPeriodStart)
      ? utcToday.difference(utcPeriodStart).inDays + 2
      : 0;

  return math.max(period.fuelLimitDays, lookbackToPeriodStart);
}

List<FuelPriceSnapshot> _filterFuelSnapshots({
  required List<FuelPriceSnapshot> snapshots,
  required ChartPeriod period,
  required String selectedYearMonth,
  required Set<String> threeMonthKeys,
}) {
  return switch (period) {
    ChartPeriod.currentMonth => snapshots
        .where((s) => formatYearMonth(s.recordedDate) == selectedYearMonth)
        .toList(growable: false),
    ChartPeriod.lastThreeMonths => snapshots
        .where((s) => threeMonthKeys.contains(formatYearMonth(s.recordedDate)))
        .toList(growable: false),
    ChartPeriod.allTime => snapshots,
  };
}

/// "Gráficas y Balance" tab screen: 4 interactive `fl_chart` analytics cards
/// across configurable periods and the monthly Bizum/WhatsApp settlement panel.
class ChartsScreen extends ConsumerStatefulWidget {
  const ChartsScreen({
    super.key,
    this.onShareText,
  });

  final ShareTextCallback? onShareText;

  @override
  ConsumerState<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends ConsumerState<ChartsScreen> {
  ChartPeriod _period = ChartPeriod.currentMonth;

  @override
  Widget build(BuildContext context) {
    final groupAsync = ref.watch(currentGroupProvider);
    final membersAsync = ref.watch(groupMembersProvider);
    final selectedYearMonth = ref.watch(selectedYearMonthProvider);

    final (year, month) = _parseYearMonthSafe(selectedYearMonth);
    final normalizedYearMonth = formatYearMonth(DateTime(year, month, 1));
    final today = normalizeCalendarDate(DateTime.now());
    final currentYearMonth = formatYearMonth(today);
    final threeMonthKeys = _recentThreeMonthKeys(year, month);

    final allTripsAsync = ref.watch(allTripsProvider);
    final monthTripsAsync = ref.watch(monthTripsProvider(normalizedYearMonth));

    final group = groupAsync.value;
    final members = membersAsync.value ?? const <Member>[];
    final allTrips = allTripsAsync.value ?? const <Trip>[];
    final monthTrips = monthTripsAsync.value ?? const <Trip>[];

    final fuelLimitDays = _computeFuelLookbackDays(
      period: _period,
      year: year,
      month: month,
      today: today,
      allTrips: allTrips,
      monthTrips: monthTrips,
    );
    final fuelArgs = (
      stationId: group?.stationId ?? '',
      fuelType: group?.fuelType ?? FuelType.gasolina95,
      limitDays: fuelLimitDays,
    );
    final fuelHistoryAsync = ref.watch(fuelHistoryProvider(fuelArgs));

    final periodTrips = _mergeAndFilterTrips(
      allTrips: allTrips,
      monthTrips: monthTrips,
      period: _period,
      selectedYearMonth: normalizedYearMonth,
      threeMonthKeys: threeMonthKeys,
    );
    final periodSnapshots = _filterFuelSnapshots(
      snapshots: fuelHistoryAsync.value ?? const <FuelPriceSnapshot>[],
      period: _period,
      selectedYearMonth: normalizedYearMonth,
      threeMonthKeys: threeMonthKeys,
    );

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

    final hasTripsError = allTripsAsync.hasError || monthTripsAsync.hasError;
    final isTripsUnavailable =
        (allTripsAsync.hasError && !allTripsAsync.hasValue) ||
            (monthTripsAsync.hasError && !monthTripsAsync.hasValue);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gráficas y Balance',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (group.name.isNotEmpty)
                          Text(
                            group.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (normalizedYearMonth != currentYearMonth)
                    TextButton(
                      onPressed: () => ref
                          .read(selectedYearMonthProvider.notifier)
                          .setFromDate(today),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      child: const Text('Este mes'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _ChartsMonthStepperBar(
                yearMonth: normalizedYearMonth,
                ext: ext,
                theme: theme,
                onStepMonths: (delta) => ref
                    .read(selectedYearMonthProvider.notifier)
                    .stepMonths(delta),
              ),
              const SizedBox(height: 10),
              SegmentedButton<ChartPeriod>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                segments: [
                  for (final option in ChartPeriod.values)
                    ButtonSegment<ChartPeriod>(
                      value: option,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          option.label,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                ],
                selected: {_period},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty && selection.first != _period) {
                    setState(() => _period = selection.first);
                  }
                },
              ),
              const SizedBox(height: 12),
              if (hasTripsError) ...[
                TripsLoadErrorBanner(
                  message: 'No se pudieron cargar los viajes para las gráficas.',
                  onRetry: () {
                    ref.invalidate(allTripsProvider);
                    ref.invalidate(monthTripsProvider(normalizedYearMonth));
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (!isTripsUnavailable) ...[
                FuelHistoryChart(
                  snapshots: periodSnapshots,
                  periodTrips: periodTrips,
                  fuelType: group.fuelType,
                  stationName: group.stationName,
                  isLoading: fuelHistoryAsync.isLoading,
                ),
                const SizedBox(height: 12),
                MemberSpendChart(
                  allMembers: members,
                  periodTrips: periodTrips,
                ),
                const SizedBox(height: 12),
                AttendanceChart(
                  allMembers: members,
                  periodTrips: periodTrips,
                ),
                const SizedBox(height: 12),
                MonthlyTrendChart(
                  periodTrips: periodTrips,
                ),
                const SizedBox(height: 12),
              ],
              SettlementPanel(
                yearMonth: normalizedYearMonth,
                onShareText: widget.onShareText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChartsMonthStepperBar extends StatelessWidget {
  const _ChartsMonthStepperBar({
    required this.yearMonth,
    required this.ext,
    required this.theme,
    required this.onStepMonths,
  });

  final String yearMonth;
  final GasGroupThemeExtension ext;
  final ThemeData theme;
  final ValueChanged<int> onStepMonths;

  @override
  Widget build(BuildContext context) {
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
