import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/trip_models.dart';

class _DailyFuelPoint {
  const _DailyFuelPoint({
    required this.date,
    required this.price,
  });

  final DateTime date;
  final double price;
}

/// Interactive line chart showing daily fuel price evolution (`€/L`) from
/// station snapshots with automatic fallback to historical trip prices.
class FuelHistoryChart extends StatelessWidget {
  const FuelHistoryChart({
    super.key,
    required this.snapshots,
    required this.periodTrips,
    required this.fuelType,
    this.stationName,
    this.isLoading = false,
  });

  final List<FuelPriceSnapshot> snapshots;
  final List<Trip> periodTrips;
  final FuelType fuelType;
  final String? stationName;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final (:points, :usedTripFallback) = _resolveDailyPoints();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_gas_station_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Evolución de la gasolina',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _buildSubtitle(usedTripFallback),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isLoading && points.isEmpty)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (points.isEmpty)
              _buildEmptyState(theme, colorScheme)
            else ...[
              _buildStatsChips(points, theme, colorScheme, ext),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: _buildLineChart(points, theme, colorScheme, ext),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _buildSubtitle(bool usedTripFallback) {
    final station = stationName?.trim();
    final source = usedTripFallback
        ? 'Precios de viajes registrados'
        : (station != null && station.isNotEmpty
            ? station
            : 'Historial de estación');
    return '${fuelType.label} · $source';
  }

  ({List<_DailyFuelPoint> points, bool usedTripFallback}) _resolveDailyPoints() {
    final stationByDay = <DateTime, double>{};
    for (final snapshot in snapshots) {
      if (snapshot.price <= 0) continue;
      final day = DateTime(
        snapshot.recordedDate.year,
        snapshot.recordedDate.month,
        snapshot.recordedDate.day,
      );
      stationByDay[day] = snapshot.price;
    }

    final tripSumsByDay = <DateTime, ({double sum, int count})>{};
    for (final trip in periodTrips) {
      if (trip.fuelPricePerL <= 0) continue;
      final day = DateTime(
        trip.tripDate.year,
        trip.tripDate.month,
        trip.tripDate.day,
      );
      final prev = tripSumsByDay[day];
      tripSumsByDay[day] = prev == null
          ? (sum: trip.fuelPricePerL, count: 1)
          : (sum: prev.sum + trip.fuelPricePerL, count: prev.count + 1);
    }

    final tripByDay = <DateTime, double>{
      for (final entry in tripSumsByDay.entries)
        entry.key: CurrencyFormat.round3(entry.value.sum / entry.value.count),
    };

    final Map<DateTime, double> merged;
    var usedTripFallback = false;
    if (stationByDay.length >= 2) {
      merged = stationByDay;
    } else if (tripByDay.isNotEmpty) {
      merged = {...tripByDay, ...stationByDay};
      usedTripFallback = stationByDay.isEmpty;
    } else {
      merged = stationByDay;
    }

    final sortedDays = merged.keys.toList()..sort();
    final points = [
      for (final day in sortedDays)
        _DailyFuelPoint(date: day, price: merged[day]!),
    ];
    return (points: points, usedTripFallback: usedTripFallback);
  }

  Widget _buildStatsChips(
    List<_DailyFuelPoint> points,
    ThemeData theme,
    ColorScheme colorScheme,
    GasGroupThemeExtension ext,
  ) {
    var minPrice = points.first.price;
    var maxPrice = points.first.price;
    var sum = 0.0;
    for (final point in points) {
      minPrice = math.min(minPrice, point.price);
      maxPrice = math.max(maxPrice, point.price);
      sum += point.price;
    }
    final avgPrice = sum / points.length;

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _FuelStatChip(
          label: 'Mín: ${CurrencyFormat.pricePerLiter(minPrice)}',
          color: ext.fuelDownColor,
          theme: theme,
        ),
        _FuelStatChip(
          label: 'Máx: ${CurrencyFormat.pricePerLiter(maxPrice)}',
          color: ext.fuelUpColor,
          theme: theme,
        ),
        _FuelStatChip(
          label: 'Media: ${CurrencyFormat.pricePerLiter(avgPrice)}',
          color: colorScheme.primary,
          theme: theme,
        ),
      ],
    );
  }

  Widget _buildLineChart(
    List<_DailyFuelPoint> points,
    ThemeData theme,
    ColorScheme colorScheme,
    GasGroupThemeExtension ext,
  ) {
    var minPrice = points.first.price;
    var maxPrice = points.first.price;
    for (final p in points) {
      minPrice = math.min(minPrice, p.price);
      maxPrice = math.max(maxPrice, p.price);
    }

    final range = maxPrice - minPrice;
    final pad = range < 0.01 ? 0.03 : range * 0.2;
    final chartMinY = math.max(0.0, minPrice - pad);
    final chartMaxY = maxPrice + pad;
    final yInterval = math.max((chartMaxY - chartMinY) / 3, 0.005);

    final isSinglePoint = points.length == 1;
    final minX = isSinglePoint ? -0.5 : 0.0;
    final maxX = isSinglePoint ? 0.5 : (points.length - 1).toDouble();
    final xInterval =
        points.length <= 5 ? 1.0 : ((points.length - 1) / 4).ceilToDouble();

    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].price),
    ];

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: chartMinY,
        maxY: chartMaxY,
        clipData: const FlClipData.all(),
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
              reservedSize: 56,
              interval: yInterval,
              minIncluded: false,
              maxIncluded: false,
              getTitlesWidget: (value, meta) {
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    CurrencyFormat.round3(value)
                        .toStringAsFixed(3)
                        .replaceAll('.', ','),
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
              reservedSize: 26,
              interval: xInterval,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if ((value - idx).abs() > 0.05 ||
                    idx < 0 ||
                    idx >= points.length) {
                  return const SizedBox.shrink();
                }
                final date = points[idx].date;
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    '${date.day}/${date.month}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => colorScheme.inverseSurface,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.x.round();
                if (idx < 0 || idx >= points.length) return null;
                final point = points[idx];
                return LineTooltipItem(
                  '${point.date.day}/${point.date.month}\n${CurrencyFormat.pricePerLiter(point.price)}',
                  TextStyle(
                    color: colorScheme.onInverseSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                );
              }).toList(growable: false);
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: points.length >= 2,
            preventCurveOverShooting: true,
            curveSmoothness: 0.28,
            color: colorScheme.primary,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: points.length <= 16,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: points.length == 1 ? 5 : 3.5,
                color: colorScheme.primary,
                strokeWidth: 1.5,
                strokeColor: colorScheme.surface,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colorScheme.primary.withValues(alpha: 0.24),
                  colorScheme.primary.withValues(alpha: 0.02),
                ],
              ),
            ),
          ),
        ],
      ),
    );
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
            Icons.show_chart_rounded,
            size: 28,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            'Sin historial de precios',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Registra viajes o selecciona una gasolinera para ver la evolución diaria.',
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

class _FuelStatChip extends StatelessWidget {
  const _FuelStatChip({
    required this.label,
    required this.color,
    required this.theme,
  });

  final String label;
  final Color color;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
