import 'package:material_ui/material_ui.dart';

import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/services/trip_cost_calculator.dart';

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
const List<String> kMemberPresetColors = [
  '#2563EB',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#8B5CF6',
  '#06B6D4',
  '#EF4444',
  '#84CC16',
];

/// Preset member avatar icon options shared across onboarding and settings.
const List<({String key, IconData icon, String label})> kMemberAvatarOptions = [
  (key: 'directions_car', icon: Icons.directions_car_rounded, label: 'Coche'),
  (key: 'face', icon: Icons.face_rounded, label: 'Cara'),
  (key: 'school', icon: Icons.school_rounded, label: 'Uni'),
  (key: 'bolt', icon: Icons.bolt_rounded, label: 'Rayo'),
  (key: 'star', icon: Icons.star_rounded, label: 'Estrella'),
  (key: 'person', icon: Icons.person_rounded, label: 'Persona'),
];

/// Parses a `#RRGGBB` or `#AARRGGBB` hex color string with a safe [fallback].
Color parseMemberColor(String hex, Color fallback) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  } else if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}

/// Resolves the Material icon matching a persisted `members.avatar_icon` key.
IconData iconForMemberAvatar(String key) {
  for (final option in kMemberAvatarOptions) {
    if (option.key == key) return option.icon;
  }
  return Icons.person_rounded;
}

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
  });

  final List<Member> members;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggle;
  final bool enabled;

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
    required this.enabled,
    required this.isDark,
    required this.ext,
    required this.colorScheme,
    required this.textTheme,
    required this.onTap,
  });

  final Member member;
  final bool selected;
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

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: member.isActive ? member.name : '${member.name} (archivado)',
      child: Opacity(
        opacity: enabled ? 1.0 : 0.6,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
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

/// Shared live cost and per-person split preview box for standard and special trips.
class TripCostPreviewBanner extends StatelessWidget {
  const TripCostPreviewBanner({
    super.key,
    required this.calculation,
    required this.membersById,
    required this.driverId,
    this.subtitle,
  });

  final TripCalculationResult calculation;
  final Map<String, Member> membersById;
  final String driverId;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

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
                    Text(
                      'Coste del viaje',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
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
          if (isSoloDriver)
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
