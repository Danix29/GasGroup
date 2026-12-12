import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../core/widgets/member_appearance_picker.dart';
import '../../domain/models/consumption_profile.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/services/trip_cost_calculator.dart';

export '../../core/widgets/member_appearance_picker.dart'
    show kMemberAvatarIcons, kMemberColorPalette, parseMemberColor, resolveMemberAvatarIcon;

const List<String> _weekdaysShortEs = [
  'Lun',
  'Mar',
  'Mié',
  'Jue',
  'Vie',
  'Sáb',
  'Dom',
];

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

/// Preset member badge hex colors shared across onboarding and member settings.
const List<String> kMemberPresetColors = kMemberColorPalette;

/// Resolves the Material icon matching a persisted `members.avatar_icon` key.
IconData iconForMemberAvatar(String key) => resolveMemberAvatarIcon(key);

/// Formats [date] as `'Jue 11 Dic'` in Spanish.
String formatSpanishShortDate(DateTime date) {
  final weekday = _weekdaysShortEs[date.weekday - 1];
  final month = _monthsShortEs[date.month - 1];
  return '$weekday ${date.day} $month';
}

/// Formats [date] for the Hoy date stepper, prefixing `Hoy`, `Ayer`, or `Mañana`
/// relative to [referenceNow] (defaults to `DateTime.now()`).
String formatTodayStepperLabel(DateTime date, {DateTime? referenceNow}) {
  final now = referenceNow ?? DateTime.now();
  final diffDays = DateTime.utc(date.year, date.month, date.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;

  final shortDate = formatSpanishShortDate(date);
  return switch (diffDays) {
    0 => 'Hoy · $shortDate',
    -1 => 'Ayer · $shortDate',
    1 => 'Mañana · $shortDate',
    _ => date.year == now.year ? shortDate : '$shortDate ${date.year}',
  };
}

/// Parses a Spanish or dot-decimal numeric input string (`12,5` or `12.5`).
double? parseFlexibleDecimal(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite) return null;
  return value;
}

/// Compact circular avatar badge colored with the member's `colorHex`.
class MemberAvatarBadge extends StatelessWidget {
  const MemberAvatarBadge({
    super.key,
    required this.colorHex,
    required this.avatarIcon,
    this.radius = 16,
  });

  final String colorHex;
  final String avatarIcon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color = parseMemberColor(
      colorHex,
      Theme.of(context).colorScheme.primary,
    );

    return CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.18),
      child: Icon(
        iconForMemberAvatar(avatarIcon),
        color: color,
        size: radius * 1.15,
      ),
    );
  }
}

/// Touch-friendly wrapping selector of active carpool member chips.
class MemberChipSelector extends StatelessWidget {
  const MemberChipSelector({
    super.key,
    required this.members,
    required this.selectedIds,
    required this.onToggle,
    this.enabled = true,
    this.lockedMemberId,
  });

  final List<Member> members;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggle;
  final bool enabled;
  final String? lockedMemberId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final member in members)
          _MemberSelectionChip(
            member: member,
            selected: selectedIds.contains(member.id),
            isLocked: lockedMemberId != null && lockedMemberId == member.id,
            enabled: enabled,
            isDark: isDark,
            ext: ext,
            colorScheme: colorScheme,
            textTheme: theme.textTheme,
            onTap: () => onToggle(member.id),
          ),
      ],
    );
  }
}

class _MemberSelectionChip extends StatelessWidget {
  const _MemberSelectionChip({
    required this.member,
    required this.selected,
    required this.isLocked,
    required this.enabled,
    required this.isDark,
    required this.ext,
    required this.colorScheme,
    required this.textTheme,
    required this.onTap,
  });

  final Member member;
  final bool selected;
  final bool isLocked;
  final bool enabled;
  final bool isDark;
  final GasGroupThemeExtension ext;
  final ColorScheme colorScheme;
  final TextTheme textTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final memberColor = parseMemberColor(member.colorHex, colorScheme.primary);
    final bgColor = selected
        ? memberColor.withValues(alpha: isDark ? 0.24 : 0.14)
        : ext.surfaceCardColor;
    final borderColor = selected ? memberColor : ext.subtleBorderColor;

    final semanticParts = <String>[
      member.name,
      if (!member.isActive) '(archivado)',
      if (isLocked) 'conductor del viaje',
    ];

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled && !isLocked,
      label: semanticParts.join(' '),
      child: Opacity(
        opacity: enabled ? 1.0 : 0.6,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: (enabled && !isLocked) ? onTap : null,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: selected ? 1.6 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MemberAvatarBadge(
                    colorHex: member.colorHex,
                    avatarIcon: member.avatarIcon,
                    radius: 14,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      member.name,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: member.isActive
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (!member.isActive) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '(archivado)',
                        style: textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  if (isLocked) ...[
                    const SizedBox(width: 5),
                    Tooltip(
                      message: 'Conductor del viaje',
                      child: Container(
                        key: ValueKey('member_driver_badge_${member.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: memberColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          Icons.directions_car_rounded,
                          size: 12,
                          color: memberColor,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: selected
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('selected'),
                            size: 18,
                            color: memberColor,
                          )
                        : Icon(
                            Icons.radio_button_unchecked_rounded,
                            key: const ValueKey('unselected'),
                            size: 18,
                            color: colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.45),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact driver selector row allowing any member to be chosen as trip driver.
class TripDriverSelector extends StatelessWidget {
  const TripDriverSelector({
    super.key,
    required this.members,
    required this.regularDriverId,
    required this.selectedDriverId,
    required this.onSelectDriver,
    this.enabled = true,
  });

  final List<Member> members;
  final String regularDriverId;
  final String? selectedDriverId;
  final ValueChanged<String> onSelectDriver;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveId =
        (selectedDriverId != null && selectedDriverId!.trim().isNotEmpty)
            ? selectedDriverId!
            : regularDriverId;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_rounded,
                size: 15,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Conductor',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final member in members)
                Builder(
                  builder: (context) {
                    final isRegular = member.id == regularDriverId ||
                        (regularDriverId.isEmpty && member.isDriver);
                    final isSelected = effectiveId == member.id ||
                        (effectiveId.isEmpty && isRegular);
                    final memberColor = parseMemberColor(
                      member.colorHex,
                      colorScheme.primary,
                    );
                    final label = isRegular
                        ? 'Habitual · ${member.name}'
                        : member.name;

                    return ChoiceChip(
                      key: ValueKey('trip_driver_chip_${member.id}'),
                      selected: isSelected,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: MemberAvatarBadge(
                        colorHex: member.colorHex,
                        avatarIcon: member.avatarIcon,
                        radius: 10,
                      ),
                      label: Text(
                        label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? colorScheme.onSurface
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      selectedColor: memberColor.withValues(
                        alpha: isDark ? 0.24 : 0.14,
                      ),
                      backgroundColor: ext.surfaceCardColor,
                      side: BorderSide(
                        color: isSelected ? memberColor : ext.subtleBorderColor,
                        width: isSelected ? 1.4 : 1.0,
                      ),
                      onSelected: enabled
                          ? (_) => onSelectDriver(member.id)
                          : null,
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared live cost and per-person split preview box for standard and special trips.
class TripCostPreviewBanner extends StatefulWidget {
  const TripCostPreviewBanner({
    super.key,
    required this.calculation,
    required this.membersById,
    required this.driverId,
    this.subtitle,
    this.customDriverName,
    this.consumptionProfile,
    this.effectivePeopleCount,
    this.showBreakdown = false,
  });

  final TripCalculationResult calculation;
  final Map<String, Member> membersById;
  final String driverId;
  final String? subtitle;
  final String? customDriverName;
  final ConsumptionProfile? consumptionProfile;
  final int? effectivePeopleCount;
  final bool showBreakdown;

  @override
  State<TripCostPreviewBanner> createState() => _TripCostPreviewBannerState();
}

class _TripCostPreviewBannerState extends State<TripCostPreviewBanner> {
  bool _breakdownExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final calculation = widget.calculation;
    final membersById = widget.membersById;
    final driverId = widget.driverId;
    final subtitle = widget.subtitle;
    final customDriverName = widget.customDriverName;

    if (!calculation.isValid) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                calculation.validationError ??
                    'Revisa los datos seleccionados.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final participantLegs = calculation.participantLegs;
    final isSoloDriver = participantLegs.length == 1 &&
        participantLegs.first.memberId == driverId;
    final uniqueRoundedShares = calculation.sharesByMemberId.values
        .map(CurrencyFormat.round4)
        .toSet();
    final isEqualSplit = uniqueRoundedShares.length <= 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Coste del viaje',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (customDriverName != null &&
                            customDriverName.trim().isNotEmpty &&
                            participantLegs.isNotEmpty)
                          Container(
                            key: const ValueKey('preview_custom_driver_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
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
                                  size: 11,
                                  color: colorScheme.onTertiaryContainer,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Conduce ${customDriverName.trim()}',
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
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (calculation.effectiveDistanceKm > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${calculation.effectiveDistanceKm.toStringAsFixed(1)} km',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                CurrencyFormat.euros(calculation.totalCost),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: ext.subtleBorderColor),
          const SizedBox(height: 10),
          if (participantLegs.isEmpty)
            Row(
              children: [
                Icon(
                  Icons.event_busy_rounded,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Sin viaje hoy · 0,00 € (no fue nadie)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else if (isSoloDriver)
            Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Solo conductor · 0,00 € a amigos',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else if (isEqualSplit && participantLegs.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reparto equitativo (${participantLegs.length} personas)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${CurrencyFormat.euros(uniqueRoundedShares.first)} / pers.',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reparto asimétrico por trayecto',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final entry in participantLegs)
                      _ParticipantSharePill(
                        name: membersById[entry.memberId]?.name ?? 'Miembro',
                        colorHex:
                            membersById[entry.memberId]?.colorHex ?? '#2563EB',
                        leg: entry.leg,
                        shareAmount: entry.shareAmount,
                      ),
                  ],
                ),
              ],
            ),
          if (widget.showBreakdown &&
              calculation.breakdown != null &&
              widget.consumptionProfile != null) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: ext.subtleBorderColor),
            const SizedBox(height: 6),
            InkWell(
              key: const ValueKey('consumption_breakdown_toggle'),
              borderRadius: BorderRadius.circular(10),
              onTap: () =>
                  setState(() => _breakdownExpanded = !_breakdownExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_gas_station_outlined,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Ver desglose',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      _breakdownExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _breakdownExpanded
                  ? _ConsumptionBreakdownPanel(
                      breakdown: calculation.breakdown!,
                      profile: widget.consumptionProfile!,
                      effectivePeopleCount: widget.effectivePeopleCount,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConsumptionBreakdownPanel extends StatelessWidget {
  const _ConsumptionBreakdownPanel({
    required this.breakdown,
    required this.profile,
    required this.effectivePeopleCount,
  });

  final ConsumptionBreakdown breakdown;
  final ConsumptionProfile profile;
  final int? effectivePeopleCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final people = profile.scaleWithRiders
        ? math.max(1, effectivePeopleCount ?? 1)
        : math.max(1, profile.basePeople);
    final peopleLabel = people == 1 ? '1 persona' : '$people personas';
    final kgLabel = CurrencyFormat.compactDecimal(breakdown.loadKg);
    final loadLabel = profile.backpackKg > 0
        ? 'Peso ($peopleLabel + mochilas ≈ $kgLabel kg)'
        : 'Peso ($peopleLabel ≈ $kgLabel kg)';

    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 2, right: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Consumo efectivo ${CurrencyFormat.consumptionPer100Km(breakdown.effectiveLPer100Km)}',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          _BreakdownRow(
            label: 'Base',
            value: CurrencyFormat.liters(breakdown.baseLiters),
          ),
          if (profile.loadEnabled)
            _BreakdownRow(
              label: loadLabel,
              value: CurrencyFormat.signedPercent(breakdown.loadPercent),
            ),
          if (profile.airConditioningEnabled)
            _BreakdownRow(
              label: 'Aire acondicionado',
              value: CurrencyFormat.signedPercent(breakdown.acPercent),
            ),
          if (profile.headlightsEnabled)
            _BreakdownRow(
              label: 'Luces de cruce',
              value: CurrencyFormat.signedPercent(breakdown.headlightsPercent),
            ),
          if (profile.windowsDownEnabled)
            _BreakdownRow(
              label: 'Ventanillas bajadas',
              value: CurrencyFormat.signedPercent(breakdown.windowsPercent),
            ),
          if (profile.trafficEnabled)
            _BreakdownRow(
              label:
                  'Tráfico (${CurrencyFormat.compactDecimal(profile.trafficMinutesPerLeg)} min/trayecto)',
              value: CurrencyFormat.signedLiters(breakdown.trafficLiters),
            ),
          const SizedBox(height: 4),
          Divider(height: 1, color: ext.subtleBorderColor),
          const SizedBox(height: 4),
          _BreakdownRow(
            label: 'Total',
            value: CurrencyFormat.liters(breakdown.totalLiters),
            isEmphasis: true,
          ),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    this.isEmphasis = false,
  });

  final String label;
  final String value;
  final bool isEmphasis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: isEmphasis ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
      fontWeight: isEmphasis ? FontWeight.w700 : FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _ParticipantSharePill extends StatelessWidget {
  const _ParticipantSharePill({
    required this.name,
    required this.colorHex,
    required this.leg,
    required this.shareAmount,
  });

  final String name;
  final String colorHex;
  final TripLeg leg;
  final double shareAmount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);
    final memberColor =
        parseMemberColor(colorHex, theme.colorScheme.primary);

    final legShort = switch (leg) {
      TripLeg.both => 'I+V',
      TripLeg.outbound => 'Ida',
      TripLeg.returnOnly => 'Vuelta',
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
              '$name · $legShort: ',
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            CurrencyFormat.euros(shareAmount),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Consistent offline/error card shown when the active group cannot be loaded.
class GroupLoadErrorCard extends StatelessWidget {
  const GroupLoadErrorCard({
    super.key,
    required this.onRetry,
    required this.onBackToStart,
  });

  final VoidCallback onRetry;
  final VoidCallback onBackToStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = theme.extension<GasGroupThemeExtension>();
    final dividerColor = ext?.subtleBorderColor ?? colorScheme.outlineVariant;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.cloud_off_rounded,
                        color: colorScheme.onErrorContainer,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No se pudo cargar el grupo activo',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Comprueba tu conexión e inténtalo de nuevo, o vuelve al inicio para elegir otro grupo.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Divider(height: 1, color: dividerColor),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Reintentar'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onBackToStart,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Volver al inicio'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline Spanish error banner with a retry CTA for failed trip stream loads.
class TripsLoadErrorBanner extends StatelessWidget {
  const TripsLoadErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 20,
            color: colorScheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onRetry,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}
