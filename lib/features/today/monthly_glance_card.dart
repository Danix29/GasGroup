import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/settlement_models.dart';
import 'today_shared_widgets.dart';

/// Compact monthly summary card tailored to either the Driver or Passenger view.
class MonthlyGlanceCard extends ConsumerWidget {
  const MonthlyGlanceCard({
    super.key,
    required this.yearMonth,
  });

  final String yearMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(monthlyBalanceReportProvider(yearMonth));
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final activeMember = ref.watch(activeMemberProvider);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final monthName = CurrencyFormat.monthNameEs(yearMonth);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: reportAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          ),
          error: (_, _) => Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No se pudo cargar el resumen de $monthName.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          data: (report) {
            if (viewRole == ActiveViewRole.driver) {
              return _DriverGlanceContent(
                monthName: monthName,
                report: report,
                ext: ext,
                theme: theme,
              );
            }

            MemberMonthlyBalance? memberBalance;
            if (activeMember != null) {
              for (final b in report.memberBalances) {
                if (b.member.id == activeMember.id) {
                  memberBalance = b;
                  break;
                }
              }
            }

            return _PassengerGlanceContent(
              monthName: monthName,
              report: report,
              balance: memberBalance,
              ext: ext,
              theme: theme,
            );
          },
        ),
      ),
    );
  }
}

class _DriverGlanceContent extends StatelessWidget {
  const _DriverGlanceContent({
    required this.monthName,
    required this.report,
    required this.ext,
    required this.theme,
  });

  final String monthName;
  final MonthlyBalanceReport report;
  final GasGroupThemeExtension ext;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final colorScheme = theme.colorScheme;
    final tripsLabel =
        report.totalTrips == 1 ? '1 viaje' : '${report.totalTrips} viajes';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Resumen de $monthName',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _SummaryPill(
              label: tripsLabel,
              color: colorScheme.primary,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                'Te deben: ${CurrencyFormat.euros(report.totalCollectibleFromFriends)}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: report.totalCollectibleFromFriends > 0
                      ? ext.pendingColor
                      : ext.paidColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            _SummaryPill(
              label:
                  '${report.paidFriendsCount}/${report.activeFriendsCount} pagados',
              color: report.activeFriendsCount > 0 &&
                      report.paidFriendsCount == report.activeFriendsCount
                  ? ext.paidColor
                  : colorScheme.onSurfaceVariant,
            ),
          ],
        ),
        if (report.driverSavingsVsSolo > 0) ...[
          const SizedBox(height: 6),
          Text(
            'Ahorro conduciendo: ${CurrencyFormat.euros(report.driverSavingsVsSolo)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ext.savingsColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (report.memberBalances.isNotEmpty) ...[
          const SizedBox(height: 12),
          Divider(height: 1, color: ext.subtleBorderColor),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final balance in report.memberBalances)
                _FriendBalanceChip(
                  balance: balance,
                  ext: ext,
                  theme: theme,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _FriendBalanceChip extends StatelessWidget {
  const _FriendBalanceChip({
    required this.balance,
    required this.ext,
    required this.theme,
  });

  final MemberMonthlyBalance balance;
  final GasGroupThemeExtension ext;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final colorScheme = theme.colorScheme;
    final memberColor =
        parseMemberColor(balance.member.colorHex, colorScheme.primary);

    final Color statusColor;
    final IconData statusIcon;
    if (!balance.isPaid) {
      statusColor = ext.pendingColor;
      statusIcon = Icons.schedule_rounded;
    } else if (balance.pendingDelta == 0.0) {
      statusColor = ext.paidColor;
      statusIcon = Icons.check_circle_rounded;
    } else {
      statusColor = ext.warningDeltaColor;
      statusIcon = Icons.warning_amber_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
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
              '${balance.member.name}: ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            CurrencyFormat.euros(balance.totalOwed),
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 5),
          Icon(statusIcon, size: 14, color: statusColor),
        ],
      ),
    );
  }
}

class _PassengerGlanceContent extends StatelessWidget {
  const _PassengerGlanceContent({
    required this.monthName,
    required this.report,
    required this.balance,
    required this.ext,
    required this.theme,
  });

  final String monthName;
  final MonthlyBalanceReport report;
  final MemberMonthlyBalance? balance;
  final GasGroupThemeExtension ext;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final colorScheme = theme.colorScheme;

    if (balance == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tu acumulado en $monthName',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '0,00 €',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              _SummaryPill(
                label: 'Vista previa (${report.totalTrips} viajes)',
                color: colorScheme.primary,
              ),
            ],
          ),
          if (report.driverSavingsVsSolo > 0) ...[
            const SizedBox(height: 6),
            Text(
              'Ahorro conduciendo: ${CurrencyFormat.euros(report.driverSavingsVsSolo)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: ext.savingsColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      );
    }

    final b = balance!;
    final tripsLabel =
        b.tripCount == 1 ? '1 viaje' : '${b.tripCount} viajes';

    final String statusLabel;
    final Color statusColor;
    if (!b.isPaid) {
      statusLabel = 'Pendiente';
      statusColor = ext.pendingColor;
    } else if (b.pendingDelta == 0.0) {
      statusLabel = 'Pagado';
      statusColor = ext.paidColor;
    } else {
      statusLabel = 'Ajuste ${CurrencyFormat.signedEuros(b.pendingDelta)}';
      statusColor = ext.warningDeltaColor;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.savings_outlined,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Tu acumulado en $monthName',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _SummaryPill(label: statusLabel, color: statusColor),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                CurrencyFormat.euros(b.totalOwed),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(
              tripsLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Ahorro vs ir solo: ${CurrencyFormat.euros(b.savingsVsSolo)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: ext.savingsColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
