import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/consumption_profile.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/services/trip_cost_calculator.dart';
import '../onboarding/driver_pin_dialog.dart';
import '../today/fuel_banner.dart';

/// Shared realistic consumption adjustments section ("Consumo realista").
/// Editable only in Driver view (PIN-gated when configured).
class ConsumptionProfileSection extends ConsumerStatefulWidget {
  const ConsumptionProfileSection({super.key});

  @override
  ConsumerState<ConsumptionProfileSection> createState() =>
      _ConsumptionProfileSectionState();
}

class _ConsumptionProfileSectionState
    extends ConsumerState<ConsumptionProfileSection> {
  String? _syncedGroupId;
  ConsumptionProfile? _syncedRemoteProfile;
  ConsumptionProfile _draftProfile = ConsumptionProfile.defaults;
  bool _isDraggingSlider = false;
  bool _isSaving = false;

  void _syncFromGroup(GroupConfig group) {
    if (_isDraggingSlider || _isSaving) return;
    if (_syncedGroupId != group.id ||
        _syncedRemoteProfile != group.consumptionProfile) {
      _syncedGroupId = group.id;
      _syncedRemoteProfile = group.consumptionProfile;
      _draftProfile = group.effectiveConsumptionProfile;
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _commitProfile(
    GroupConfig group,
    ConsumptionProfile nextProfile, {
    String? successMessage,
  }) async {
    if (_isSaving) return;

    final authorized = await showDriverPinDialog(
      context,
      groupId: group.id,
      pinHash: group.driverPinHash,
    );
    if (!authorized || !mounted) {
      setState(() {
        _draftProfile = group.effectiveConsumptionProfile;
      });
      return;
    }

    setState(() {
      _draftProfile = nextProfile;
      _isSaving = true;
    });
    try {
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(consumptionProfile: nextProfile),
          );
      _syncedRemoteProfile = nextProfile;
      if (mounted && successMessage != null) {
        _showSnackBar(successMessage);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _draftProfile = group.effectiveConsumptionProfile;
        });
        _showSnackBar('No se pudo guardar el consumo realista: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(currentGroupProvider).value;
    if (group == null) return const SizedBox.shrink();

    _syncFromGroup(group);

    final members = ref.watch(groupMembersProvider).value ?? const <Member>[];
    final activeMembersCount = members.where((m) => m.isActive).length;
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final isDriverView = viewRole == ActiveViewRole.driver;
    final canEdit = isDriverView && !_isSaving;
    final liveFuelAsync = ref.watch(liveFuelProvider);
    final quote = resolveFuelQuote(
      group: group,
      liveFuelAsync: liveFuelAsync,
    );

    final profile = _draftProfile;
    final previewCalc = TripCostCalculator.calculate(
      baseDistanceKm: group.baseDistanceKm,
      consumptionLPer100Km: group.consumptionLPer100Km,
      fuelPricePerL: quote.pricePerL,
      mode: TripMode.roundTrip,
      outboundMemberIds: const ['preview-driver'],
      returnMemberIds: const ['preview-driver'],
      driverId: 'preview-driver',
      profile: profile,
      ridersCount: math.max(1, activeMembersCount),
    );
    final effectiveLPer100 =
        previewCalc.breakdown?.effectiveLPer100Km ?? group.consumptionLPer100Km;
    final summaryText =
        'Con estos ajustes: ${CurrencyFormat.decimal1(group.consumptionLPer100Km)} → '
        '${CurrencyFormat.decimal1(effectiveLPer100)} L/100 km '
        '(${CurrencyFormat.compactDecimal(group.baseDistanceKm)} km ida y vuelta ≈ '
        '${CurrencyFormat.euros(previewCalc.totalCost)})';

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.speed_rounded,
                    size: 20,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Consumo realista',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Carga, climatización, luces, ventanillas y atascos',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!isDriverView) ...[
              const SizedBox(height: 10),
              Text(
                'Solo editable en Vista Conductor',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                summaryText,
                key: const ValueKey('consumption_summary_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _SwitchHeaderRow(
              icon: Icons.luggage_rounded,
              title: 'Carga (personas y mochilas)',
              switchKey: const ValueKey('consumption_load_switch'),
              value: profile.loadEnabled,
              enabled: canEdit,
              onChanged: (next) => _commitProfile(
                group,
                profile.copyWith(loadEnabled: next),
              ),
            ),
            const SizedBox(height: 6),
            _IndentedSubgroup(
              borderColor: ext.subtleBorderColor,
              child: Column(
                children: [
                  _CompactSwitchRow(
                    title: 'Usar pasajeros reales del viaje',
                    subtitle: profile.scaleWithRiders
                        ? 'Cuenta los viajeros reales de ese día (mín. 1)'
                        : 'Usa ${profile.basePeople} personas fijas aunque vayan menos',
                    switchKey:
                        const ValueKey('consumption_scale_with_riders_switch'),
                    value: profile.scaleWithRiders,
                    enabled: canEdit && profile.loadEnabled,
                    onChanged: (next) => _commitProfile(
                      group,
                      profile.copyWith(scaleWithRiders: next),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StepperControlRow(
                    label: 'Personas base',
                    valueText: '${profile.basePeople}',
                    enabled: canEdit &&
                        profile.loadEnabled &&
                        !profile.scaleWithRiders,
                    canDecrement: profile.basePeople > 1,
                    canIncrement: profile.basePeople < 6,
                    minusKey: const ValueKey('consumption_base_people_minus'),
                    plusKey: const ValueKey('consumption_base_people_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(basePeople: profile.basePeople - 1),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(basePeople: profile.basePeople + 1),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StepperControlRow(
                    label: 'Peso por persona',
                    valueText:
                        '${CurrencyFormat.compactDecimal(profile.personWeightKg)} kg',
                    enabled: canEdit && profile.loadEnabled,
                    canDecrement: profile.personWeightKg > 40,
                    canIncrement: profile.personWeightKg < 120,
                    minusKey: const ValueKey('consumption_person_weight_minus'),
                    plusKey: const ValueKey('consumption_person_weight_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        personWeightKg: math.max(
                          40.0,
                          CurrencyFormat.round1(profile.personWeightKg - 5.0),
                        ),
                      ),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        personWeightKg: math.min(
                          120.0,
                          CurrencyFormat.round1(profile.personWeightKg + 5.0),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StepperControlRow(
                    label: 'Mochila por persona',
                    valueText:
                        '${CurrencyFormat.compactDecimal(profile.backpackKg)} kg',
                    enabled: canEdit && profile.loadEnabled,
                    canDecrement: profile.backpackKg > 0,
                    canIncrement: profile.backpackKg < 15,
                    minusKey: const ValueKey('consumption_backpack_minus'),
                    plusKey: const ValueKey('consumption_backpack_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        backpackKg: math.max(
                          0.0,
                          CurrencyFormat.round1(profile.backpackKg - 1.0),
                        ),
                      ),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        backpackKg: math.min(
                          15.0,
                          CurrencyFormat.round1(profile.backpackKg + 1.0),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StepperControlRow(
                    label: 'Peso referencia (conductor)',
                    valueText:
                        '${CurrencyFormat.compactDecimal(profile.referenceWeightKg)} kg',
                    enabled: canEdit && profile.loadEnabled,
                    canDecrement: profile.referenceWeightKg > 40,
                    canIncrement: profile.referenceWeightKg < 120,
                    minusKey:
                        const ValueKey('consumption_reference_weight_minus'),
                    plusKey:
                        const ValueKey('consumption_reference_weight_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        referenceWeightKg: math.max(
                          40.0,
                          CurrencyFormat.round1(profile.referenceWeightKg - 5.0),
                        ),
                      ),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        referenceWeightKg: math.min(
                          120.0,
                          CurrencyFormat.round1(profile.referenceWeightKg + 5.0),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _StepperControlRow(
                    label: 'Extra cada 100 kg',
                    valueText:
                        '${CurrencyFormat.compactDecimal(profile.percentPer100Kg)} %',
                    enabled: canEdit && profile.loadEnabled,
                    canDecrement: profile.percentPer100Kg > 0,
                    canIncrement: profile.percentPer100Kg < 10,
                    minusKey:
                        const ValueKey('consumption_percent_per_100kg_minus'),
                    plusKey:
                        const ValueKey('consumption_percent_per_100kg_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        percentPer100Kg: math.max(
                          0.0,
                          CurrencyFormat.round1(profile.percentPer100Kg - 0.5),
                        ),
                      ),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        percentPer100Kg: math.min(
                          10.0,
                          CurrencyFormat.round1(profile.percentPer100Kg + 0.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: ext.subtleBorderColor),
            const SizedBox(height: 10),
            _FactorToggleStepperRow(
              icon: Icons.ac_unit_rounded,
              label: 'Aire acondicionado',
              switchKey: const ValueKey('consumption_ac_switch'),
              enabledSwitch: canEdit,
              checked: profile.airConditioningEnabled,
              onToggle: (next) => _commitProfile(
                group,
                profile.copyWith(airConditioningEnabled: next),
              ),
              valueText:
                  '+${CurrencyFormat.compactDecimal(profile.airConditioningPercent)} %',
              stepperEnabled: canEdit && profile.airConditioningEnabled,
              canDecrement: profile.airConditioningPercent > 0,
              canIncrement: profile.airConditioningPercent < 25,
              minusKey: const ValueKey('consumption_ac_percent_minus'),
              plusKey: const ValueKey('consumption_ac_percent_plus'),
              onDecrement: () => _commitProfile(
                group,
                profile.copyWith(
                  airConditioningPercent: math.max(
                    0.0,
                    CurrencyFormat.round1(profile.airConditioningPercent - 1.0),
                  ),
                ),
              ),
              onIncrement: () => _commitProfile(
                group,
                profile.copyWith(
                  airConditioningPercent: math.min(
                    25.0,
                    CurrencyFormat.round1(profile.airConditioningPercent + 1.0),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _FactorToggleStepperRow(
              icon: Icons.highlight_rounded,
              label: 'Luces de cruce',
              switchKey: const ValueKey('consumption_headlights_switch'),
              enabledSwitch: canEdit,
              checked: profile.headlightsEnabled,
              onToggle: (next) => _commitProfile(
                group,
                profile.copyWith(headlightsEnabled: next),
              ),
              valueText:
                  '+${CurrencyFormat.compactDecimal(profile.headlightsPercent)} %',
              stepperEnabled: canEdit && profile.headlightsEnabled,
              canDecrement: profile.headlightsPercent > 0,
              canIncrement: profile.headlightsPercent < 5,
              minusKey: const ValueKey('consumption_headlights_percent_minus'),
              plusKey: const ValueKey('consumption_headlights_percent_plus'),
              onDecrement: () => _commitProfile(
                group,
                profile.copyWith(
                  headlightsPercent: math.max(
                    0.0,
                    CurrencyFormat.round1(profile.headlightsPercent - 0.5),
                  ),
                ),
              ),
              onIncrement: () => _commitProfile(
                group,
                profile.copyWith(
                  headlightsPercent: math.min(
                    5.0,
                    CurrencyFormat.round1(profile.headlightsPercent + 0.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _FactorToggleStepperRow(
              icon: Icons.air_rounded,
              label: 'Ventanillas bajadas',
              switchKey: const ValueKey('consumption_windows_switch'),
              enabledSwitch: canEdit,
              checked: profile.windowsDownEnabled,
              onToggle: (next) => _commitProfile(
                group,
                profile.copyWith(windowsDownEnabled: next),
              ),
              valueText:
                  '+${CurrencyFormat.compactDecimal(profile.windowsDownPercent)} %',
              stepperEnabled: canEdit && profile.windowsDownEnabled,
              canDecrement: profile.windowsDownPercent > 0,
              canIncrement: profile.windowsDownPercent < 15,
              minusKey: const ValueKey('consumption_windows_percent_minus'),
              plusKey: const ValueKey('consumption_windows_percent_plus'),
              onDecrement: () => _commitProfile(
                group,
                profile.copyWith(
                  windowsDownPercent: math.max(
                    0.0,
                    CurrencyFormat.round1(profile.windowsDownPercent - 0.5),
                  ),
                ),
              ),
              onIncrement: () => _commitProfile(
                group,
                profile.copyWith(
                  windowsDownPercent: math.min(
                    15.0,
                    CurrencyFormat.round1(profile.windowsDownPercent + 0.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: ext.subtleBorderColor),
            const SizedBox(height: 10),
            _SwitchHeaderRow(
              icon: Icons.traffic_rounded,
              title: 'Tráfico por trayecto',
              switchKey: const ValueKey('consumption_traffic_switch'),
              value: profile.trafficEnabled,
              enabled: canEdit,
              onChanged: (next) => _commitProfile(
                group,
                profile.copyWith(trafficEnabled: next),
              ),
            ),
            const SizedBox(height: 6),
            _IndentedSubgroup(
              borderColor: ext.subtleBorderColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Retención estimada',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${CurrencyFormat.compactDecimal(profile.trafficMinutesPerLeg)} min/trayecto',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    key: const ValueKey('consumption_traffic_slider'),
                    value:
                        profile.trafficMinutesPerLeg.clamp(5.0, 10.0).toDouble(),
                    min: 5.0,
                    max: 10.0,
                    divisions: 10,
                    label:
                        '${CurrencyFormat.compactDecimal(profile.trafficMinutesPerLeg)} min',
                    onChanged: canEdit && profile.trafficEnabled
                        ? (val) {
                            setState(() {
                              _isDraggingSlider = true;
                              _draftProfile = _draftProfile.copyWith(
                                trafficMinutesPerLeg: CurrencyFormat.round1(val),
                              );
                            });
                          }
                        : null,
                    onChangeEnd: canEdit && profile.trafficEnabled
                        ? (val) {
                            final next = _draftProfile.copyWith(
                              trafficMinutesPerLeg: CurrencyFormat.round1(val),
                            );
                            _isDraggingSlider = false;
                            _commitProfile(group, next);
                          }
                        : null,
                  ),
                  _StepperControlRow(
                    label: 'Consumo al ralentí',
                    valueText:
                        '${CurrencyFormat.decimal1(profile.idleLitersPerHour)} L/h',
                    enabled: canEdit && profile.trafficEnabled,
                    canDecrement: profile.idleLitersPerHour > 0.2,
                    canIncrement: profile.idleLitersPerHour < 3.0,
                    minusKey: const ValueKey('consumption_idle_liters_minus'),
                    plusKey: const ValueKey('consumption_idle_liters_plus'),
                    onDecrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        idleLitersPerHour: math.max(
                          0.2,
                          CurrencyFormat.round1(profile.idleLitersPerHour - 0.1),
                        ),
                      ),
                    ),
                    onIncrement: () => _commitProfile(
                      group,
                      profile.copyWith(
                        idleLitersPerHour: math.min(
                          3.0,
                          CurrencyFormat.round1(profile.idleLitersPerHour + 0.1),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const ValueKey('consumption_reset_button'),
              onPressed: canEdit
                  ? () => _commitProfile(
                        group,
                        ConsumptionProfile.defaults,
                        successMessage: 'Valores recomendados restablecidos',
                      )
                  : null,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Restablecer valores recomendados'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchHeaderRow extends StatelessWidget {
  const _SwitchHeaderRow({
    required this.icon,
    required this.title,
    required this.switchKey,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final Key switchKey;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Switch(
          key: switchKey,
          value: value,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

class _CompactSwitchRow extends StatelessWidget {
  const _CompactSwitchRow({
    required this.title,
    required this.subtitle,
    required this.switchKey,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final Key switchKey;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? colorScheme.onSurface
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                subtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          key: switchKey,
          value: value,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

class _IndentedSubgroup extends StatelessWidget {
  const _IndentedSubgroup({
    required this.borderColor,
    required this.child,
  });

  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

class _FactorToggleStepperRow extends StatelessWidget {
  const _FactorToggleStepperRow({
    required this.icon,
    required this.label,
    required this.switchKey,
    required this.enabledSwitch,
    required this.checked,
    required this.onToggle,
    required this.valueText,
    required this.stepperEnabled,
    required this.canDecrement,
    required this.canIncrement,
    required this.minusKey,
    required this.plusKey,
    required this.onDecrement,
    required this.onIncrement,
  });

  final IconData icon;
  final String label;
  final Key switchKey;
  final bool enabledSwitch;
  final bool checked;
  final ValueChanged<bool> onToggle;
  final String valueText;
  final bool stepperEnabled;
  final bool canDecrement;
  final bool canIncrement;
  final Key minusKey;
  final Key plusKey;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 17, color: colorScheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _CompactStepper(
          valueText: valueText,
          enabled: stepperEnabled,
          canDecrement: canDecrement,
          canIncrement: canIncrement,
          minusKey: minusKey,
          plusKey: plusKey,
          onDecrement: onDecrement,
          onIncrement: onIncrement,
        ),
        const SizedBox(width: 4),
        Switch(
          key: switchKey,
          value: checked,
          onChanged: enabledSwitch ? onToggle : null,
        ),
      ],
    );
  }
}

class _StepperControlRow extends StatelessWidget {
  const _StepperControlRow({
    required this.label,
    required this.valueText,
    required this.enabled,
    required this.canDecrement,
    required this.canIncrement,
    required this.minusKey,
    required this.plusKey,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final String valueText;
  final bool enabled;
  final bool canDecrement;
  final bool canIncrement;
  final Key minusKey;
  final Key plusKey;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: enabled
                  ? colorScheme.onSurface
                  : colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _CompactStepper(
          valueText: valueText,
          enabled: enabled,
          canDecrement: canDecrement,
          canIncrement: canIncrement,
          minusKey: minusKey,
          plusKey: plusKey,
          onDecrement: onDecrement,
          onIncrement: onIncrement,
        ),
      ],
    );
  }
}

class _CompactStepper extends StatelessWidget {
  const _CompactStepper({
    required this.valueText,
    required this.enabled,
    required this.canDecrement,
    required this.canIncrement,
    required this.minusKey,
    required this.plusKey,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String valueText;
  final bool enabled;
  final bool canDecrement;
  final bool canIncrement;
  final Key minusKey;
  final Key plusKey;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Container(
        decoration: BoxDecoration(
          color: ext.surfaceCardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ext.subtleBorderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StepperButton(
              buttonKey: minusKey,
              icon: Icons.remove_rounded,
              onTap: (enabled && canDecrement) ? onDecrement : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                valueText,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: colorScheme.onSurface,
                ),
              ),
            ),
            _StepperButton(
              buttonKey: plusKey,
              icon: Icons.add_rounded,
              onTap: (enabled && canIncrement) ? onIncrement : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.buttonKey,
    required this.icon,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Icon(
          icon,
          size: 16,
          color: onTap != null
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
