import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../today/today_shared_widgets.dart';

class _MemberSpendStat {
  const _MemberSpendStat({
    required this.member,
    required this.spend,
    required this.savings,
  });

  final Member member;
  final double spend;
  final double savings;
}

/// Interactive bar chart comparing cumulative carpool spend per member plus
/// prominent "Ahorro por compartir" summary chips for both driver and friends.
class MemberSpendChart extends StatelessWidget {
  const MemberSpendChart({
    super.key,
    required this.allMembers,
    required this.periodTrips,
  });

  final List<Member> allMembers;
  final List<Trip> periodTrips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final activeTrips =
        periodTrips.where((t) => !t.isNoTrip).toList(growable: false);
    final stats = _computeStats(activeTrips);
    final totalPeriodSpend = activeTrips.fold<double>(
      0.0,
      (sum, trip) => sum + trip.totalCost,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gasto y ahorro',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Parte proporcional por persona',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (activeTrips.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      CurrencyFormat.euros(totalPeriodSpend),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (activeTrips.isEmpty || stats.isEmpty)
              _buildEmptyState(theme, colorScheme)
            else ...[
              SizedBox(
                height: 195,
                child: _buildBarChart(stats, theme, colorScheme, ext),
              ),
              const SizedBox(height: 14),
              _buildSavingsSection(stats, theme, colorScheme, ext),
            ],
          ],
        ),
      ),
    );
  }

  List<_MemberSpendStat> _computeStats(List<Trip> activeTrips) {
    if (activeTrips.isEmpty) return const [];

    final spendByMember = <String, double>{};
    final savingsByMember = <String, double>{};
    final tripCountByMember = <String, int>{};

    for (final trip in activeTrips) {
      final sharesInTrip = <String, double>{};
      for (final participant in trip.participants) {
        sharesInTrip[participant.memberId] =
            (sharesInTrip[participant.memberId] ?? 0.0) +
                participant.shareAmount;
      }

      for (final entry in sharesInTrip.entries) {
        final memberId = entry.key;
        final share = entry.value;
        tripCountByMember[memberId] = (tripCountByMember[memberId] ?? 0) + 1;
        spendByMember[memberId] = (spendByMember[memberId] ?? 0.0) + share;
        savingsByMember[memberId] =
            (savingsByMember[memberId] ?? 0.0) + (trip.totalCost - share);
      }
    }

    final stats = <_MemberSpendStat>[];
    final includedIds = <String>{};

    for (final member in allMembers) {
      final hasTrips = (tripCountByMember[member.id] ?? 0) > 0;
      if (!member.isActive && !hasTrips) continue;
      includedIds.add(member.id);
      stats.add(
        _MemberSpendStat(
          member: member,
          spend: CurrencyFormat.round2(spendByMember[member.id] ?? 0.0),
          savings: CurrencyFormat.round2(savingsByMember[member.id] ?? 0.0),
        ),
      );
    }

    // Preserve historical participant records even if member profile is missing.
    for (final memberId in tripCountByMember.keys) {
      if (includedIds.contains(memberId)) continue;
      stats.add(
        _MemberSpendStat(
          member: Member(
            id: memberId,
            groupId: activeTrips.first.groupId,
            name: 'Miembro',
            role: MemberRole.passenger,
            colorHex: '#64748B',
            avatarIcon: 'person',
            isActive: false,
          ),
          spend: CurrencyFormat.round2(spendByMember[memberId] ?? 0.0),
          savings: CurrencyFormat.round2(savingsByMember[memberId] ?? 0.0),
        ),
      );
    }

    return stats;
  }

  Widget _buildBarChart(
    List<_MemberSpendStat> stats,
    ThemeData theme,
    ColorScheme colorScheme,
    GasGroupThemeExtension ext,
  ) {
    final maxSpend = stats.fold<double>(0.0, (m, s) => math.max(m, s.spend));
    final chartMaxY = maxSpend <= 0 ? 10.0 : maxSpend * 1.24;
    final yInterval = math.max(chartMaxY / 4, 0.5);
    final barWidth = stats.length <= 4 ? 26.0 : 18.0;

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
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= stats.length) {
                  return const SizedBox.shrink();
                }
                final member = stats[idx].member;
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: SizedBox(
                    width: 62,
                    child: Text(
                      member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: member.isActive
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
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
              if (groupIndex < 0 || groupIndex >= stats.length) return null;
              final stat = stats[groupIndex];
              return BarTooltipItem(
                '${stat.member.name}\nGasto: ${CurrencyFormat.euros(stat.spend)}\nAhorro: ${CurrencyFormat.euros(stat.savings)}',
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
          for (var i = 0; i < stats.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: stats[i].spend,
                  color: parseMemberColor(
                    stats[i].member.colorHex,
                    colorScheme.primary,
                  ),
                  width: barWidth,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildSavingsSection(
    List<_MemberSpendStat> stats,
    ThemeData theme,
    ColorScheme colorScheme,
    GasGroupThemeExtension ext,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ext.savingsColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ext.savingsColor.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.savings_rounded,
                size: 17,
                color: ext.savingsColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Ahorro por compartir',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: ext.savingsColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'vs ir solo',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final stat in stats)
                _SavingsChip(
                  stat: stat,
                  theme: theme,
                  colorScheme: colorScheme,
                  ext: ext,
                ),
            ],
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
            Icons.account_balance_wallet_outlined,
            size: 28,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            'Sin gastos registrados en este periodo',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Cuando añadas viajes verás aquí el reparto de gasto y el ahorro frente a ir solo.',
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

class _SavingsChip extends StatelessWidget {
  const _SavingsChip({
    required this.stat,
    required this.theme,
    required this.colorScheme,
    required this.ext,
  });

  final _MemberSpendStat stat;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GasGroupThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    final memberColor =
        parseMemberColor(stat.member.colorHex, colorScheme.primary);
    final suffix = stat.member.isDriver
        ? ' · Conductor'
        : (!stat.member.isActive ? ' · arch.' : '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: memberColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${stat.member.name}$suffix',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            CurrencyFormat.euros(stat.savings),
            style: theme.textTheme.labelMedium?.copyWith(
              color: ext.savingsColor,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
