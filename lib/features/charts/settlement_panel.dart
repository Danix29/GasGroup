import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/settlement_models.dart';
import '../../domain/services/whatsapp_summary_formatter.dart';
import '../onboarding/driver_pin_dialog.dart';
import '../today/today_shared_widgets.dart';

export '../../app/providers.dart' show ShareTextCallback, shareTextProvider;

/// Monthly settlement panel showing per-friend balances, post-payment delta
/// warnings, driver-only PIN-protected payment/month-lock controls, and
/// WhatsApp/Bizum summary sharing.
class SettlementPanel extends ConsumerStatefulWidget {
  const SettlementPanel({
    super.key,
    required this.yearMonth,
    this.onShareText,
  });

  final String yearMonth;
  final ShareTextCallback? onShareText;

  @override
  ConsumerState<SettlementPanel> createState() => _SettlementPanelState();
}

class _SettlementPanelState extends ConsumerState<SettlementPanel> {
  bool _isMutating = false;
  bool _isSharing = false;

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(currentGroupProvider).value;
    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    final activeMember = ref.watch(activeMemberProvider);
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final closedMonths =
        ref.watch(closedMonthsProvider).value ?? const <String>{};
    final reportAsync =
        ref.watch(monthlyBalanceReportProvider(widget.yearMonth));

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final isDriverView = viewRole == ActiveViewRole.driver;
    final isMonthClosed = closedMonths.contains(widget.yearMonth);
    final monthTitle = CurrencyFormat.monthYearEs(widget.yearMonth);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.receipt_long_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Liquidación · $monthTitle',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Desglose mensual y pagos por Bizum',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(
                  label: isMonthClosed ? 'Mes cerrado' : 'Mes abierto',
                  color: isMonthClosed ? ext.pendingColor : ext.paidColor,
                  icon: isMonthClosed
                      ? Icons.lock_outline_rounded
                      : Icons.lock_open_rounded,
                  theme: theme,
                ),
              ],
            ),
            const SizedBox(height: 14),
            reportAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'No se pudo calcular el balance de $monthTitle.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
              ),
              data: (report) => _buildReportBody(
                context,
                group: group,
                members: members,
                activeMember: activeMember,
                report: report,
                isDriverView: isDriverView,
                isMonthClosed: isMonthClosed,
                theme: theme,
                colorScheme: colorScheme,
                ext: ext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportBody(
    BuildContext context, {
    required GroupConfig? group,
    required List<Member> members,
    required Member? activeMember,
    required MonthlyBalanceReport report,
    required bool isDriverView,
    required bool isMonthClosed,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required GasGroupThemeExtension ext,
  }) {
    final driverId = _resolveDriverId(members, activeMember);
    final driverName = _resolveDriverName(members);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BalanceKpiRow(
          report: report,
          theme: theme,
          colorScheme: colorScheme,
          ext: ext,
        ),
        const SizedBox(height: 14),
        if (report.memberBalances.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'No hay pasajeros con balance pendiente en este mes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < report.memberBalances.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _MemberBalanceTile(
                  balance: report.memberBalances[i],
                  driverName: driverName,
                  isDriverView: isDriverView,
                  isBusy: _isMutating,
                  onTogglePaid: group == null
                      ? null
                      : (nextPaid) => _handleSetMemberPaid(
                            group: group,
                            balance: report.memberBalances[i],
                            isPaid: nextPaid,
                            paidAmount:
                                nextPaid ? report.memberBalances[i].totalOwed : 0.0,
                          ),
                  onReconfirmPaid: group == null
                      ? null
                      : () => _handleSetMemberPaid(
                            group: group,
                            balance: report.memberBalances[i],
                            isPaid: true,
                            paidAmount: report.memberBalances[i].totalOwed,
                          ),
                  theme: theme,
                  colorScheme: colorScheme,
                  ext: ext,
                ),
              ],
            ],
          ),
        if (report.otherDebts.isNotEmpty) ...[
          const SizedBox(height: 14),
          _OtherDebtsInfoCard(
            otherDebts: report.otherDebts,
            theme: theme,
            colorScheme: colorScheme,
            ext: ext,
          ),
        ],
        const SizedBox(height: 14),
        if (!isDriverView) ...[
          Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Vista de pasajero · Solo lectura',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (group != null)
          FilledButton.icon(
            onPressed: _isSharing
                ? null
                : () => _handleShareWhatsapp(
                      group: group,
                      report: report,
                      driverName: driverName,
                    ),
            icon: const Icon(Icons.share_rounded),
            label: const Text('Compartir resumen WhatsApp'),
          ),
        if (isDriverView && group != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isMutating
                ? null
                : () => _handleToggleMonthClosed(
                      group: group,
                      nextClosed: !isMonthClosed,
                      driverId: driverId,
                    ),
            icon: Icon(
              isMonthClosed
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
            ),
            label: Text(isMonthClosed ? 'Reabrir mes' : 'Cerrar mes'),
          ),
        ],
      ],
    );
  }

  String _resolveDriverId(List<Member> members, Member? activeMember) {
    for (final m in members) {
      if (m.isDriver) return m.id;
    }
    return activeMember?.id ?? '';
  }

  String _resolveDriverName(List<Member> members) {
    for (final m in members) {
      if (m.isDriver) return m.name;
    }
    return 'Conductor';
  }

  Future<void> _handleSetMemberPaid({
    required GroupConfig group,
    required MemberMonthlyBalance balance,
    required bool isPaid,
    required double paidAmount,
  }) async {
    if (_isMutating) return;
    final authorized = await showDriverPinDialog(
      context,
      groupId: group.id,
      pinHash: group.driverPinHash,
    );
    if (!authorized || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(settlementRepositoryProvider).setMemberPaid(
            groupId: group.id,
            yearMonth: widget.yearMonth,
            memberId: balance.member.id,
            isPaid: isPaid,
            paidAmount: paidAmount,
          );
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo actualizar el pago: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleToggleMonthClosed({
    required GroupConfig group,
    required bool nextClosed,
    required String driverId,
  }) async {
    if (_isMutating) return;
    final authorized = await showDriverPinDialog(
      context,
      groupId: group.id,
      pinHash: group.driverPinHash,
    );
    if (!authorized || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(settlementRepositoryProvider).setMonthClosed(
            groupId: group.id,
            yearMonth: widget.yearMonth,
            closed: nextClosed,
            driverId: driverId,
          );
      if (mounted) {
        _showSnackBar(
          nextClosed
              ? 'Mes cerrado. Los viajes ya no se pueden editar.'
              : 'Mes reabierto.',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo cambiar el estado del mes: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleShareWhatsapp({
    required GroupConfig group,
    required MonthlyBalanceReport report,
    required String driverName,
  }) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);

    final summary = WhatsappSummaryFormatter.format(
      groupName: group.name,
      report: report,
      driverName: driverName,
    );

    try {
      await Clipboard.setData(ClipboardData(text: summary));
      final ShareTextCallback shareFn =
          widget.onShareText ?? ref.read<ShareTextCallback>(shareTextProvider);
      await shareFn(summary);
      if (mounted) {
        _showSnackBar('Resumen copiado y listo para compartir por WhatsApp');
      }
    } catch (_) {
      if (mounted) {
        _showSnackBar('Resumen copiado al portapapeles');
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BalanceKpiRow extends StatelessWidget {
  const _BalanceKpiRow({
    required this.report,
    required this.theme,
    required this.colorScheme,
    required this.ext,
  });

  final MonthlyBalanceReport report;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GasGroupThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    final hasCollectible = report.totalCollectibleFromFriends > 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pendiente por cobrar',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyFormat.euros(report.totalCollectibleFromFriends),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: hasCollectible ? ext.pendingColor : ext.paidColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${report.paidFriendsCount}/${report.activeFriendsCount} pagados',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: report.activeFriendsCount > 0 &&
                          report.paidFriendsCount == report.activeFriendsCount
                      ? ext.paidColor
                      : colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Coche: ${CurrencyFormat.euros(report.totalCarSpend)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberBalanceTile extends StatelessWidget {
  const _MemberBalanceTile({
    required this.balance,
    required this.driverName,
    required this.isDriverView,
    required this.isBusy,
    required this.onTogglePaid,
    required this.onReconfirmPaid,
    required this.theme,
    required this.colorScheme,
    required this.ext,
  });

  final MemberMonthlyBalance balance;
  final String driverName;
  final bool isDriverView;
  final bool isBusy;
  final ValueChanged<bool>? onTogglePaid;
  final VoidCallback? onReconfirmPaid;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GasGroupThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    final member = balance.member;
    final isNegativeBalance = balance.totalOwed < 0;
    final hasDelta = !isNegativeBalance && balance.isPaid && balance.pendingDelta != 0.0;
    final tripsLabel =
        balance.tripCount == 1 ? '1 viaje' : '${balance.tripCount} viajes';

    final String statusText;
    final Color statusColor;
    if (isNegativeBalance && (!balance.isPaid || balance.paidAmount == 0.0)) {
      statusText =
          '$driverName debe ${CurrencyFormat.euros(balance.totalOwed.abs())}';
      statusColor = ext.paidColor;
    } else if (!balance.isPaid) {
      statusText = 'Pendiente';
      statusColor = ext.pendingColor;
    } else if (balance.pendingDelta == 0.0) {
      statusText = 'Pagado';
      statusColor = ext.paidColor;
    } else {
      statusText =
          'Pagado ${CurrencyFormat.euros(balance.paidAmount)} · Ajuste pendiente: ${CurrencyFormat.signedEuros(balance.pendingDelta)}';
      statusColor = ext.warningDeltaColor;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasDelta
              ? ext.warningDeltaColor.withValues(alpha: 0.55)
              : ext.subtleBorderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MemberAvatarBadge(
                colorHex: member.colorHex,
                avatarIcon: member.avatarIcon,
                radius: 17,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            member.isActive
                                ? member.name
                                : '${member.name} (archivado)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· $tripsLabel',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      statusText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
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
                    CurrencyFormat.euros(
                      isNegativeBalance
                          ? balance.totalOwed.abs()
                          : balance.totalOwed,
                    ),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (isNegativeBalance)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'A favor de ${member.name}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: ext.paidColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else if (isDriverView &&
                      (balance.totalOwed > 0 || balance.isPaid))
                    Switch(
                      key: ValueKey('settlement_paid_switch_${member.id}'),
                      value: balance.isPaid,
                      onChanged: isBusy ? null : onTogglePaid,
                    ),
                ],
              ),
            ],
          ),
          if (isDriverView && hasDelta) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: isBusy ? null : onReconfirmPaid,
                icon: Icon(
                  Icons.price_check_rounded,
                  size: 18,
                  color: ext.warningDeltaColor,
                ),
                label: const Text('Reconfirmar pago'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OtherDebtsInfoCard extends StatelessWidget {
  const _OtherDebtsInfoCard({
    required this.otherDebts,
    required this.theme,
    required this.colorScheme,
    required this.ext,
  });

  final List<MemberDebt> otherDebts;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GasGroupThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('settlement_other_debts_card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Entre amigos',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < otherDebts.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${otherDebts[i].debtor.name} → ${otherDebts[i].creditor.name}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  CurrencyFormat.euros(otherDebts[i].amount),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.color,
    required this.icon,
    required this.theme,
  });

  final String label;
  final Color color;
  final IconData icon;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
