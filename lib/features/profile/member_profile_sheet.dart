import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../core/widgets/member_appearance_picker.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/settlement_models.dart';
import '../../domain/services/whatsapp_summary_formatter.dart';
import '../today/today_shared_widgets.dart';

/// Opens the personal "Mi Perfil" modal bottom sheet showing identity,
/// self-service icon/name editing, person switching, and monthly balance.
Future<void> showMemberProfileSheet(
  BuildContext context, {
  String? yearMonth,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => MemberProfileSheet(yearMonth: yearMonth),
  );
}

/// Compact summary card placed at the top of `SettingsScreen`; tapping opens
/// [showMemberProfileSheet].
class MemberProfileCard extends ConsumerWidget {
  const MemberProfileCard({
    super.key,
    this.yearMonth,
  });

  final String? yearMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeMember = ref.watch(activeMemberProvider);
    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    if (activeMember == null) return const SizedBox.shrink();

    final effectiveYearMonth = yearMonth ?? formatYearMonth(DateTime.now());
    final reportAsync =
        ref.watch(monthlyBalanceReportProvider(effectiveYearMonth));

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final memberColor =
        parseMemberColor(activeMember.colorHex, colorScheme.primary);

    final driver = _findDriver(members);
    final statusInfo = _resolveProfileStatus(
      activeMember: activeMember,
      driver: driver,
      report: reportAsync.value,
      colorScheme: colorScheme,
      ext: ext,
    );

    return Card(
      key: const ValueKey('member_profile_card'),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showMemberProfileSheet(
          context,
          yearMonth: yearMonth,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: memberColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: memberColor.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  resolveMemberAvatarIcon(activeMember.avatarIcon),
                  color: memberColor,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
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
                          activeMember.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        _RolePill(
                          label: activeMember.role.label,
                          color: activeMember.isDriver
                              ? colorScheme.primary
                              : colorScheme.tertiary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    if (reportAsync.isLoading && !reportAsync.hasValue)
                      Text(
                        'Calculando tu balance del mes...',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Text(
                        statusInfo.headline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusInfo.accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  Text(
                    'Perfil',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full personal profile sheet ("Mi Perfil") showing who you are, own profile
/// editing, person switching, and exact monthly debt/collection breakdown.
class MemberProfileSheet extends ConsumerStatefulWidget {
  const MemberProfileSheet({
    super.key,
    this.yearMonth,
  });

  final String? yearMonth;

  @override
  ConsumerState<MemberProfileSheet> createState() => _MemberProfileSheetState();
}

class _MemberProfileSheetState extends ConsumerState<MemberProfileSheet> {
  bool _isMutating = false;
  String? _feedbackMessage;

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(currentGroupProvider).value;
    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    final activeMember = ref.watch(activeMemberProvider);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    if (group == null || activeMember == null) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final effectiveYearMonth =
        widget.yearMonth ?? formatYearMonth(DateTime.now());
    final reportAsync =
        ref.watch(monthlyBalanceReportProvider(effectiveYearMonth));
    final activeMembers =
        members.where((m) => m.isActive).toList(growable: false);
    final driver = _findDriver(members);
    final memberColor =
        parseMemberColor(activeMember.colorHex, colorScheme.primary);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Mi Perfil',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  group.name,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: memberColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: memberColor.withValues(alpha: 0.32),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: memberColor.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: memberColor,
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          resolveMemberAvatarIcon(activeMember.avatarIcon),
                          size: 36,
                          color: memberColor,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Quién eres',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              activeMember.name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _RolePill(
                              label: activeMember.role.label,
                              color: activeMember.isDriver
                                  ? colorScheme.primary
                                  : colorScheme.tertiary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        key: const ValueKey('edit_own_profile_button'),
                        onPressed: _isMutating
                            ? null
                            : () => _handleEditOwnProfile(activeMember),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Editar mi icono y nombre'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('switch_member_button'),
                        onPressed: _isMutating || activeMembers.length <= 1
                            ? null
                            : () => _handleSwitchMember(
                                  activeMembers: activeMembers,
                                  currentMemberId: activeMember.id,
                                ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('Cambiar de persona'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_feedbackMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: ext.paidColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: ext.paidColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: ext.paidColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _feedbackMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Balance de ${CurrencyFormat.monthYearEs(effectiveYearMonth)}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            reportAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'No se pudo calcular el balance de este mes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
              ),
              data: (report) {
                if (activeMember.isDriver) {
                  return _DriverBalanceSection(
                    group: group,
                    report: report,
                    onCopySummary: () => _copyText(
                      WhatsappSummaryFormatter.format(
                        groupName: group.name,
                        report: report,
                        driverName: activeMember.name,
                      ),
                    ),
                  );
                }

                return _PassengerBalanceSection(
                  group: group,
                  activeMember: activeMember,
                  driver: driver,
                  report: report,
                  onCopySummary: (summary) => _copyText(summary),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleEditOwnProfile(Member activeMember) async {
    if (_isMutating) return;

    final result = await showDialog<
        ({String name, String colorHex, String avatarIcon})>(
      context: context,
      builder: (_) => _OwnProfileEditorDialog(
        initialName: activeMember.name,
        initialColorHex: activeMember.colorHex,
        initialAvatarIcon: activeMember.avatarIcon,
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      _isMutating = true;
      _feedbackMessage = null;
    });
    try {
      await ref.read(groupRepositoryProvider).updateMember(
            activeMember.copyWith(
              name: result.name,
              colorHex: result.colorHex,
              avatarIcon: result.avatarIcon,
            ),
          );
      if (mounted) {
        setState(() {
          _feedbackMessage = 'Tu perfil se actualizó correctamente';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _feedbackMessage = 'No se pudo actualizar tu perfil: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleSwitchMember({
    required List<Member> activeMembers,
    required String currentMemberId,
  }) async {
    final picked = await showDialog<Member>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambiar de persona'),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < activeMembers.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _SwitchMemberTile(
                    member: activeMembers[i],
                    isSelected: activeMembers[i].id == currentMemberId,
                    onTap: () => Navigator.of(dialogContext).pop(activeMembers[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );

    if (picked == null || picked.id == currentMemberId || !mounted) return;
    await ref.read(sessionProvider.notifier).setActiveMember(picked.id);
    if (mounted) {
      setState(() {
        _feedbackMessage = 'Ahora estás viendo el perfil de ${picked.name}';
      });
    }
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _feedbackMessage = 'Resumen copiado al portapapeles';
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Resumen copiado al portapapeles')),
      );
  }
}

class _PassengerBalanceSection extends StatelessWidget {
  const _PassengerBalanceSection({
    required this.group,
    required this.activeMember,
    required this.driver,
    required this.report,
    required this.onCopySummary,
  });

  final GroupConfig group;
  final Member activeMember;
  final Member? driver;
  final MonthlyBalanceReport report;
  final ValueChanged<String> onCopySummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final driverName = driver?.name ?? 'el conductor';

    MemberMonthlyBalance? myBalance;
    for (final b in report.memberBalances) {
      if (b.member.id == activeMember.id) {
        myBalance = b;
        break;
      }
    }

    final status = _resolvePassengerBalanceStatus(
      driverName: driverName,
      balance: myBalance,
      colorScheme: colorScheme,
      ext: ext,
    );
    final tripCount = myBalance?.tripCount ?? 0;
    final savingsVsSolo = myBalance?.savingsVsSolo ?? 0.0;
    final tripsLabel =
        tripCount == 1 ? '1 viaje este mes' : '$tripCount viajes este mes';

    final viewerOtherDebts = report.otherDebts
        .where(
          (d) =>
              d.debtor.id == activeMember.id ||
              d.creditor.id == activeMember.id,
        )
        .toList(growable: false);

    final personalSummaryLines = <String>[
      '🚗 ${group.name} — ${CurrencyFormat.monthYearEs(report.yearMonth)}',
      '👤 ${activeMember.name}',
      '💶 ${status.headline}',
      for (final debt in viewerOtherDebts)
        debt.debtor.id == activeMember.id
            ? '🤝 Debes ${CurrencyFormat.euros(debt.amount)} a ${debt.creditor.name}'
            : '🤝 ${debt.debtor.name} te debe ${CurrencyFormat.euros(debt.amount)}',
      '📊 $tripsLabel · Ahorro por compartir: ${CurrencyFormat.euros(savingsVsSolo)}',
    ];
    final personalSummary = personalSummaryLines.join('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('profile_balance_card'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: status.accentColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: status.accentColor.withValues(alpha: 0.36),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    status.icon,
                    color: status.accentColor,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      status.headline,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: status.accentColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              if (driver != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    MemberAvatarBadge(
                      colorHex: driver!.colorHex,
                      avatarIcon: driver!.avatarIcon,
                      radius: 13,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Conductor habitual: ${driver!.name}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Divider(height: 1, color: ext.subtleBorderColor),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricBox(
                      label: 'Viajes',
                      value: '$tripCount',
                      valueColor: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricBox(
                      label: 'Ahorro por compartir',
                      value: CurrencyFormat.euros(savingsVsSolo),
                      valueColor: ext.savingsColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (viewerOtherDebts.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Con otros amigos',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < viewerOtherDebts.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _ViewerOtherDebtRow(
              debt: viewerOtherDebts[i],
              viewerId: activeMember.id,
            ),
          ],
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const ValueKey('profile_copy_summary_button'),
          onPressed: () => onCopySummary(personalSummary),
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copiar resumen'),
        ),
      ],
    );
  }
}

class _ViewerOtherDebtRow extends StatelessWidget {
  const _ViewerOtherDebtRow({
    required this.debt,
    required this.viewerId,
  });

  final MemberDebt debt;
  final String viewerId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);
    final viewerOwes = debt.debtor.id == viewerId;
    final peer = viewerOwes ? debt.creditor : debt.debtor;
    final text = viewerOwes
        ? 'Debes ${CurrencyFormat.euros(debt.amount)} a ${peer.name}'
        : '${peer.name} te debe ${CurrencyFormat.euros(debt.amount)}';
    final color = viewerOwes ? ext.pendingColor : ext.paidColor;
    final icon = viewerOwes
        ? Icons.arrow_upward_rounded
        : Icons.arrow_downward_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          MemberAvatarBadge(
            colorHex: peer.colorHex,
            avatarIcon: peer.avatarIcon,
            radius: 15,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(icon, size: 18, color: color),
        ],
      ),
    );
  }
}

class _DriverBalanceSection extends StatelessWidget {
  const _DriverBalanceSection({
    required this.group,
    required this.report,
    required this.onCopySummary,
  });

  final GroupConfig group;
  final MonthlyBalanceReport report;
  final VoidCallback onCopySummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final hasCollectible = report.totalCollectibleFromFriends > 0;
    final accentColor = hasCollectible ? ext.pendingColor : ext.paidColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('profile_balance_card'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accentColor.withValues(alpha: 0.36)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.account_balance_wallet_rounded,
                    color: accentColor,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Eres el conductor · Te deben ${CurrencyFormat.euros(report.totalCollectibleFromFriends)} en total',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (report.totalOwedByRegularDriver > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Debes ${CurrencyFormat.euros(report.totalOwedByRegularDriver)} en total por sus viajes',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ext.paidColor,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricBox(
                      label: 'Viajes del mes',
                      value: '${report.totalTrips}',
                      valueColor: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricBox(
                      label: 'Ahorro por compartir',
                      value: CurrencyFormat.euros(report.driverSavingsVsSolo),
                      valueColor: ext.savingsColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Desglose por persona',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (report.memberBalances.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ext.subtleBorderColor),
            ),
            child: Text(
              'No hay pasajeros registrados este mes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (var i = 0; i < report.memberBalances.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _DriverFriendStatusRow(balance: report.memberBalances[i]),
          ],
        if (report.otherDebts.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Entre amigos',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ext.subtleBorderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < report.otherDebts.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${report.otherDebts[i].debtor.name} → ${report.otherDebts[i].creditor.name}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        CurrencyFormat.euros(report.otherDebts[i].amount),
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
          ),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const ValueKey('profile_copy_summary_button'),
          onPressed: onCopySummary,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copiar resumen'),
        ),
      ],
    );
  }
}

class _DriverFriendStatusRow extends StatelessWidget {
  const _DriverFriendStatusRow({required this.balance});

  final MemberMonthlyBalance balance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final member = balance.member;

    final String statusText;
    final Color statusColor;
    final IconData statusIcon;

    if (balance.totalOwed < 0 &&
        (!balance.isPaid || balance.paidAmount == 0.0)) {
      statusText =
          'Debes ${CurrencyFormat.euros(balance.totalOwed.abs())} a ${member.name}';
      statusColor = ext.paidColor;
      statusIcon = Icons.arrow_upward_rounded;
    } else if (!balance.isPaid && balance.totalOwed > 0) {
      statusText =
          '${member.name} te debe ${CurrencyFormat.euros(balance.totalOwed)} · Pendiente';
      statusColor = ext.pendingColor;
      statusIcon = Icons.schedule_rounded;
    } else if (balance.isPaid && balance.pendingDelta == 0) {
      statusText = '${member.name} · Pagado';
      statusColor = ext.paidColor;
      statusIcon = Icons.check_circle_rounded;
    } else if (balance.isPaid && balance.pendingDelta != 0) {
      statusText =
          '${member.name} · Pagado ${CurrencyFormat.euros(balance.paidAmount)} · Ajuste ${CurrencyFormat.signedEuros(balance.pendingDelta)}';
      statusColor = ext.warningDeltaColor;
      statusIcon = Icons.warning_amber_rounded;
    } else {
      statusText = '${member.name} · Sin deuda (0,00 €)';
      statusColor = colorScheme.onSurfaceVariant;
      statusIcon = Icons.remove_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Row(
        children: [
          MemberAvatarBadge(
            colorHex: member.colorHex,
            avatarIcon: member.avatarIcon,
            radius: 16,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: statusColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(statusIcon, size: 18, color: statusColor),
        ],
      ),
    );
  }
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceCardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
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

class _SwitchMemberTile extends StatelessWidget {
  const _SwitchMemberTile({
    required this.member,
    required this.isSelected,
    required this.onTap,
  });

  final Member member;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('switch_member_option_${member.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : ext.surfaceCardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? colorScheme.primary : ext.subtleBorderColor,
              width: isSelected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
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
                    Text(
                      member.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      member.role.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  color: colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnProfileEditorDialog extends StatefulWidget {
  const _OwnProfileEditorDialog({
    required this.initialName,
    required this.initialColorHex,
    required this.initialAvatarIcon,
  });

  final String initialName;
  final String initialColorHex;
  final String initialAvatarIcon;

  @override
  State<_OwnProfileEditorDialog> createState() =>
      _OwnProfileEditorDialogState();
}

class _OwnProfileEditorDialogState extends State<_OwnProfileEditorDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String _colorHex;
  late String _avatarIcon;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _colorHex = widget.initialColorHex;
    _avatarIcon = widget.initialAvatarIcon;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      name: _nameController.text.trim(),
      colorHex: _colorHex,
      avatarIcon: _avatarIcon,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Editar mi perfil'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('own_profile_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Tu nombre',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              onChanged: (_) => setState(() {}),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Introduce un nombre';
                }
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            MemberAppearanceSelector(
              colorHex: _colorHex,
              avatarIcon: _avatarIcon,
              previewName: _nameController.text,
              iconTileWidth: 68,
              onColorChanged: (hex) => setState(() => _colorHex = hex),
              onIconChanged: (key) => setState(() => _avatarIcon = key),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('own_profile_save_button'),
          onPressed: _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

Member? _findDriver(List<Member> members) {
  for (final m in members) {
    if (m.isDriver) return m;
  }
  return null;
}

({String headline, Color accentColor, IconData icon}) _resolveProfileStatus({
  required Member activeMember,
  required Member? driver,
  required MonthlyBalanceReport? report,
  required ColorScheme colorScheme,
  required GasGroupThemeExtension ext,
}) {
  if (report == null) {
    return (
      headline: 'Toca para ver tu perfil y resumen del mes',
      accentColor: colorScheme.onSurfaceVariant,
      icon: Icons.person_outline_rounded,
    );
  }

  if (activeMember.isDriver) {
    final collectible = report.totalCollectibleFromFriends;
    return (
      headline:
          'Eres el conductor · Te deben ${CurrencyFormat.euros(collectible)} en total',
      accentColor: collectible > 0 ? ext.pendingColor : ext.paidColor,
      icon: Icons.account_balance_wallet_rounded,
    );
  }

  MemberMonthlyBalance? balance;
  for (final b in report.memberBalances) {
    if (b.member.id == activeMember.id) {
      balance = b;
      break;
    }
  }

  return _resolvePassengerBalanceStatus(
    driverName: driver?.name ?? 'el conductor',
    balance: balance,
    colorScheme: colorScheme,
    ext: ext,
  );
}

({String headline, Color accentColor, IconData icon})
    _resolvePassengerBalanceStatus({
  required String driverName,
  required MemberMonthlyBalance? balance,
  required ColorScheme colorScheme,
  required GasGroupThemeExtension ext,
}) {
  final totalOwed = balance?.totalOwed ?? 0.0;
  final isPaid = balance?.isPaid ?? false;
  final paidAmount = balance?.paidAmount ?? 0.0;
  final pendingDelta = balance?.pendingDelta ?? 0.0;

  if (totalOwed < 0 && (!isPaid || paidAmount == 0.0)) {
    return (
      headline:
          '$driverName te debe ${CurrencyFormat.euros(totalOwed.abs())} (compensado con tus viajes como conductor)',
      accentColor: ext.paidColor,
      icon: Icons.account_balance_wallet_rounded,
    );
  }

  if (pendingDelta > 0 && !isPaid) {
    return (
      headline: 'Debes ${CurrencyFormat.euros(totalOwed)} a $driverName',
      accentColor: ext.pendingColor,
      icon: Icons.schedule_rounded,
    );
  }

  if (isPaid && pendingDelta == 0) {
    return (
      headline:
          '¡Al día con $driverName! (${CurrencyFormat.euros(paidAmount)} pagados)',
      accentColor: ext.paidColor,
      icon: Icons.check_circle_rounded,
    );
  }

  if (isPaid && pendingDelta != 0) {
    return (
      headline:
          'Pagado ${CurrencyFormat.euros(paidAmount)} a $driverName · Ajuste pendiente: ${CurrencyFormat.signedEuros(pendingDelta)}',
      accentColor: ext.warningDeltaColor,
      icon: Icons.warning_amber_rounded,
    );
  }

  return (
    headline: 'Sin deuda este mes con $driverName (0,00 €)',
    accentColor: colorScheme.primary,
    icon: Icons.verified_outlined,
  );
}
