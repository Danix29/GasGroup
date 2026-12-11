import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/trip_models.dart';

const List<String> _monthsShortEs = [
  'Ene',
  'Feb',
  'Mar',
  'Abr',
  'May',
  'Jun',
  'Jul',
  'Ago',
  'Sep',
  'Oct',
  'Nov',
  'Dic',
];

class _MonthAggregate {
  const _MonthAggregate({
    required this.yearMonth,
    required this.totalSpend,
    required this.tripCount,
    required this.avgCostPerTrip,
  });

  final String yearMonth;
  final double totalSpend;
  final int tripCount;
  final double avgCostPerTrip;
}

/// Interactive grouped bar chart comparing total monthly car spend and
/// average cost per trip across months in the selected period.
class MonthlyTrendChart extends StatelessWidget {
  const MonthlyTrendChart({
    super.key,
    required this.periodTrips,
  });

  final List<Trip> periodTrips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final buckets = _aggregateMonths();
    final totalColor = colorScheme.primary;
    final avgColor = colorScheme.tertiary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.trending_up_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Evolución mensual',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Gasto total del coche vs media por viaje',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (buckets.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      buckets.length == 1
                          ? '1 mes'
                          : '${buckets.length} meses',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (buckets.isEmpty)
              _buildEmptyState(theme, colorScheme)
            else ...[
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _TrendLegendItem(
                    label: 'Gasto total',
                    color: totalColor,
                    theme: theme,
                  ),
                  _TrendLegendItem(
                    label: 'Media / viaje',
                    color: avgColor,
                    theme: theme,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 200,
                child: _buildBarChart(
                  buckets,
                  theme: theme,
                  colorScheme: colorScheme,
                  ext: ext,
                  totalColor: totalColor,
                  avgColor: avgColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<_MonthAggregate> _aggregateMonths() {
    if (periodTrips.isEmpty) return const [];

    final byMonth = <String, ({double sum, int count})>{};
    for (final trip in periodTrips) {
      if (trip.isNoTrip) continue;
      final ym = trip.yearMonth;
      final prev = byMonth[ym];
      byMonth[ym] = prev == null
          ? (sum: trip.totalCost, count: 1)
          : (sum: prev.sum + trip.totalCost, count: prev.count + 1);
    }

    final sortedKeys = byMonth.keys.toList()..sort();
    // Cap to the most recent 12 months so bars remain readable on mobile.
    final visibleKeys = sortedKeys.length > 12
        ? sortedKeys.sublist(sortedKeys.length - 12)
        : sortedKeys;

    return [
      for (final ym in visibleKeys)
        _MonthAggregate(
          yearMonth: ym,
          totalSpend: CurrencyFormat.round2(byMonth[ym]!.sum),
          tripCount: byMonth[ym]!.count,
          avgCostPerTrip:
              CurrencyFormat.round2(byMonth[ym]!.sum / byMonth[ym]!.count),
        ),
    ];
  }

  Widget _buildBarChart(
    List<_MonthAggregate> buckets, {
    required ThemeData theme,
    required ColorScheme colorScheme,
    required GasGroupThemeExtension ext,
    required Color totalColor,
    required Color avgColor,
  }) {
    final maxYVal = buckets.fold<double>(
      0.0,
      (m, b) => math.max(m, math.max(b.totalSpend, b.avgCostPerTrip)),
    );
    final chartMaxY = maxYVal <= 0 ? 10.0 : maxYVal * 1.24;
    final yInterval = math.max(chartMaxY / 4, 0.5);
    final multiYear =
        buckets.map((b) => b.yearMonth.substring(0, 4)).toSet().length > 1;
    final rodWidth = switch (buckets.length) {
      <= 4 => 14.0,
      <= 7 => 9.0,
      8 => 8.0,
      _ => 6.0,
    };
    final barsSpace = switch (buckets.length) {
      <= 7 => 4.0,
      8 => 3.0,
      _ => 2.0,
    };
    final rodCornerRadius = Radius.circular(rodWidth >= 9 ? 5 : 3);

    return BarChart(
      BarChartData(
        minY: 0,
        maxY: chartMaxY,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: ext.subtleBorderColor.withValues(alpha: 0.7),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              interval: yInterval,
              maxIncluded: false,
              getTitlesWidget: (value, meta) {
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    '${value.toStringAsFixed(value >= 10 ? 0 : 1).replaceAll('.', ',')} €',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if ((value - idx).abs() > 0.05 ||
                    idx < 0 ||
                    idx >= buckets.length ||
                    !_shouldShowBottomLabel(
                      idx,
                      buckets.length,
                      multiYear: multiYear,
                    )) {
                  return const SizedBox.shrink();
                }
                final label = _shortMonthLabel(
                  buckets[idx].yearMonth,
                  includeYear: multiYear,
                );
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: BarTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => colorScheme.inverseSurface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (groupIndex < 0 || groupIndex >= buckets.length) return null;
              final b = buckets[groupIndex];
              final tripsText =
                  b.tripCount == 1 ? '1 viaje' : '${b.tripCount} viajes';
              return BarTooltipItem(
                '${CurrencyFormat.monthYearEs(b.yearMonth)} ($tripsText)\nTotal: ${CurrencyFormat.euros(b.totalSpend)}\nMedia/viaje: ${CurrencyFormat.euros(b.avgCostPerTrip)}',
                TextStyle(
                  color: colorScheme.onInverseSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: barsSpace,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].totalSpend,
                  color: totalColor,
                  width: rodWidth,
                  borderRadius: BorderRadius.vertical(
                    top: rodCornerRadius,
                  ),
                ),
                BarChartRodData(
                  toY: buckets[i].avgCostPerTrip,
                  color: avgColor,
                  width: rodWidth,
                  borderRadius: BorderRadius.vertical(
                    top: rodCornerRadius,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  bool _shouldShowBottomLabel(
    int index,
    int total, {
    required bool multiYear,
  }) {
    if (total <= 6) return true;
    final last = total - 1;
    if (multiYear) {
      return index == 0 || index == last || index == (last / 2).round();
    }
    return index == 0 ||
        index == last ||
        index == (last / 3).round() ||
        index == (last * 2 / 3).round();
  }

  String _shortMonthLabel(String yearMonth, {required bool includeYear}) {
    final parts = yearMonth.split('-');
    if (parts.length != 2) return yearMonth;
    final month = int.tryParse(parts[1]) ?? 1;
    final shortName = _monthsShortEs[(month - 1).clamp(0, 11)];
    if (!includeYear) return shortName;
    final yy = parts[0].length >= 4 ? parts[0].substring(2) : parts[0];
    return '$shortName $yy';
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(
            Icons.calendar_view_month_rounded,
            size: 28,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            'Sin viajes para comparar meses',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Cambia el periodo a "3 meses" o "Todo el curso" para ver la tendencia mensual.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _TrendLegendItem extends StatelessWidget {
  const _TrendLegendItem({
    required this.label,
    required this.color,
    required this.theme,
  });

  final String label;
  final Color color;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
