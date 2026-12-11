import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../today/today_shared_widgets.dart';

class _AttendanceEntry {
  const _AttendanceEntry({
    required this.member,
    required this.tripCount,
    required this.percentage,
  });

  final Member member;
  final int tripCount;
  final double percentage;
}

/// Interactive donut pie chart and legend showing shared trip count and share
/// percentage per member (preserving archived members with trips in period).
class AttendanceChart extends StatefulWidget {
  const AttendanceChart({
    super.key,
    required this.allMembers,
    required this.periodTrips,
  });

  final List<Member> allMembers;
  final List<Trip> periodTrips;

  @override
  State<AttendanceChart> createState() => _AttendanceChartState();
}

class _AttendanceChartState extends State<AttendanceChart> {
  static const double _donutBoxSize = 164;
  static const double _centerSpaceRadius = 36;
  static const double _sectionRadius = 33;
  static const double _touchedSectionRadius = 40;

  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final activeTrips =
        widget.periodTrips.where((t) => !t.isNoTrip).toList(growable: false);
    final (:entries, :totalParticipations) = _computeAttendance(activeTrips);
    final sliceEntries =
        entries.where((e) => e.tripCount > 0).toList(growable: false);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.pie_chart_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Asistencia',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Participación en los viajes del periodo',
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
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      activeTrips.length == 1
                          ? '1 viaje'
                          : '${activeTrips.length} viajes',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (totalParticipations == 0 || sliceEntries.isEmpty)
              _buildEmptyState(theme, colorScheme)
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final useColumn = constraints.maxWidth < 340;
                  final donut = SizedBox(
                    width: _donutBoxSize,
                    height: _donutBoxSize,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          PieChartData(
                            centerSpaceRadius: _centerSpaceRadius,
                            sectionsSpace: sliceEntries.length > 1 ? 2.5 : 0,
                            startDegreeOffset: -90,
                            pieTouchData: PieTouchData(
                              touchCallback: (event, response) {
                                if (!event.isInterestedForInteractions ||
                                    response == null ||
                                    response.touchedSection == null) {
                                  if (_touchedIndex != -1) {
                                    setState(() => _touchedIndex = -1);
                                  }
                                  return;
                                }
                                final idx =
                                    response.touchedSection!.touchedSectionIndex;
                                if (_touchedIndex != idx) {
                                  setState(() => _touchedIndex = idx);
                                }
                              },
                            ),
                            sections: [
                              for (var i = 0; i < sliceEntries.length; i++)
                                _buildSection(
                                  sliceEntries[i],
                                  isTouched: i == _touchedIndex,
                                  colorScheme: colorScheme,
                                ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${activeTrips.length}',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              activeTrips.length == 1 ? 'viaje' : 'viajes',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );

                  final legend = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < entries.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _AttendanceLegendRow(
                          entry: entries[i],
                          theme: theme,
                          colorScheme: colorScheme,
                          ext: ext,
                        ),
                      ],
                    ],
                  );

                  if (useColumn) {
                    return Column(
                      children: [
                        Center(child: donut),
                        const SizedBox(height: 16),
                        legend,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      donut,
                      const SizedBox(width: 16),
                      Expanded(child: legend),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  PieChartSectionData _buildSection(
    _AttendanceEntry entry, {
    required bool isTouched,
    required ColorScheme colorScheme,
  }) {
    final color = parseMemberColor(entry.member.colorHex, colorScheme.primary);
    final showPct = entry.percentage >= 8.0;
    return PieChartSectionData(
      value: entry.tripCount.toDouble(),
      color: color,
      radius: isTouched ? _touchedSectionRadius : _sectionRadius,
      showTitle: showPct,
      title: '${entry.percentage.round()}%',
      titleStyle: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  ({List<_AttendanceEntry> entries, int totalParticipations})
      _computeAttendance(List<Trip> activeTrips) {
    if (activeTrips.isEmpty) {
      return (entries: const [], totalParticipations: 0);
    }

    final tripCountByMember = <String, int>{};
    var totalParticipations = 0;

    for (final trip in activeTrips) {
      final uniqueMemberIds = <String>{};
      for (final participant in trip.participants) {
        uniqueMemberIds.add(participant.memberId);
      }
      for (final memberId in uniqueMemberIds) {
        tripCountByMember[memberId] = (tripCountByMember[memberId] ?? 0) + 1;
        totalParticipations++;
      }
    }

    if (totalParticipations == 0) {
      return (entries: const [], totalParticipations: 0);
    }

    final entries = <_AttendanceEntry>[];
    final includedIds = <String>{};

    for (final member in widget.allMembers) {
      final count = tripCountByMember[member.id] ?? 0;
      if (!member.isActive && count == 0) continue;
      includedIds.add(member.id);
      entries.add(
        _AttendanceEntry(
          member: member,
          tripCount: count,
          percentage: (count / totalParticipations) * 100.0,
        ),
      );
    }

    for (final entry in tripCountByMember.entries) {
      if (includedIds.contains(entry.key)) continue;
      entries.add(
        _AttendanceEntry(
          member: Member(
            id: entry.key,
            groupId: activeTrips.first.groupId,
            name: 'Miembro',
            role: MemberRole.passenger,
            colorHex: '#64748B',
            avatarIcon: 'person',
            isActive: false,
          ),
          tripCount: entry.value,
          percentage: (entry.value / totalParticipations) * 100.0,
        ),
      );
    }

    return (entries: entries, totalParticipations: totalParticipations);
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
            Icons.group_outlined,
            size: 28,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            'Sin asistencias registradas en este periodo',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Registra viajes compartidos para ver cuántas veces participa cada persona.',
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

class _AttendanceLegendRow extends StatelessWidget {
  const _AttendanceLegendRow({
    required this.entry,
    required this.theme,
    required this.colorScheme,
    required this.ext,
  });

  final _AttendanceEntry entry;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GasGroupThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    final member = entry.member;
    final color = parseMemberColor(member.colorHex, colorScheme.primary);
    final tripsLabel =
        entry.tripCount == 1 ? '1 viaje' : '${entry.tripCount} viajes';
    final pctLabel = '${entry.percentage.round()}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              member.isActive ? member.name : '${member.name} (archivado)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontStyle:
                    member.isActive ? FontStyle.normal : FontStyle.italic,
                color: member.isActive
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$tripsLabel · $pctLabel',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
