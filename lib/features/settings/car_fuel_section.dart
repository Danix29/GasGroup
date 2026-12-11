import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';
import '../onboarding/driver_pin_dialog.dart';
import '../today/fuel_banner.dart';
import '../today/today_shared_widgets.dart';
import 'station_search_sheet.dart';

const Object _unsetManualSync = Object();

/// Car parameters, fuel type, live gas station selector, and manual fuel price
/// override section. Editable only in Driver view (PIN-gated when configured).
class CarFuelSection extends ConsumerStatefulWidget {
  const CarFuelSection({super.key});

  @override
  ConsumerState<CarFuelSection> createState() => _CarFuelSectionState();
}

class _CarFuelSectionState extends ConsumerState<CarFuelSection> {
  final GlobalKey<FormState> _carFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _manualFormKey = GlobalKey<FormState>();
  final TextEditingController _distanceController = TextEditingController();
  final TextEditingController _consumptionController = TextEditingController();
  final TextEditingController _manualPriceController = TextEditingController();

  double? _syncedDistanceKm;
  double? _syncedConsumption;
  Object? _syncedManualPrice = _unsetManualSync;
  bool _manualPriceEnabled = false;
  bool _isSaving = false;
  int _fuelDropdownEpoch = 0;

  @override
  void dispose() {
    _distanceController.dispose();
    _consumptionController.dispose();
    _manualPriceController.dispose();
    super.dispose();
  }

  String _formatCarMetric(double value) {
    final fixed = CurrencyFormat.round2(value).toStringAsFixed(2);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _syncFromGroup(GroupConfig group) {
    if (_syncedDistanceKm != group.baseDistanceKm) {
      _syncedDistanceKm = group.baseDistanceKm;
      _distanceController.text = _formatCarMetric(group.baseDistanceKm);
    }
    if (_syncedConsumption != group.consumptionLPer100Km) {
      _syncedConsumption = group.consumptionLPer100Km;
      _consumptionController.text =
          _formatCarMetric(group.consumptionLPer100Km);
    }
    if (identical(_syncedManualPrice, _unsetManualSync) ||
        _syncedManualPrice != group.manualPriceOverride) {
      _syncedManualPrice = group.manualPriceOverride;
      _manualPriceEnabled = group.manualPriceOverride != null;
      if (group.manualPriceOverride != null) {
        _manualPriceController.text =
            group.manualPriceOverride!.toStringAsFixed(3);
      } else {
        _manualPriceController.clear();
      }
    }
  }

  Future<bool> _authorizeMutation(GroupConfig group) {
    return showDriverPinDialog(
      context,
      groupId: group.id,
      pinHash: group.driverPinHash,
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveCarMetrics(GroupConfig group) async {
    if (_isSaving) return;
    if (!(_carFormKey.currentState?.validate() ?? false)) return;

    final distanceKm = parseFlexibleDecimal(_distanceController.text);
    final consumption = parseFlexibleDecimal(_consumptionController.text);
    if (distanceKm == null ||
        distanceKm <= 0 ||
        consumption == null ||
        consumption <= 0) {
      return;
    }

    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(
              baseDistanceKm: CurrencyFormat.round2(distanceKm),
              consumptionLPer100Km: CurrencyFormat.round2(consumption),
            ),
          );
      if (mounted) {
        _showSnackBar('Ajustes del coche guardados');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo guardar el coche: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _changeFuelType(GroupConfig group, FuelType? nextFuel) async {
    if (_isSaving || nextFuel == null || nextFuel == group.fuelType) return;

    final authorized = await _authorizeMutation(group);
    if (!authorized) {
      if (mounted) {
        setState(() => _fuelDropdownEpoch++);
      }
      return;
    }
    if (!mounted) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(fuelType: nextFuel),
          );
      ref.invalidate(liveFuelProvider);
      if (mounted) {
        _showSnackBar('Combustible actualizado a ${nextFuel.label}');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _fuelDropdownEpoch++);
        _showSnackBar('No se pudo cambiar el combustible: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _openStationSearch(GroupConfig group) async {
    if (_isSaving) return;
    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    final selection = await showStationSearchSheet(context, group: group);
    if (selection == null || !mounted) return;

    setState(() => _isSaving = true);
    try {
      final updated = selection.clearStation
          ? group.copyWith(stationId: null, stationName: null)
          : group.copyWith(
              stationId: selection.station?.stationId,
              stationName: selection.station?.name,
            );
      await ref.read(groupRepositoryProvider).updateGroupConfig(updated);
      ref.invalidate(liveFuelProvider);
      if (mounted) {
        _showSnackBar(
          selection.clearStation
              ? 'Usando media de Torrejón / Alcalá'
              : 'Gasolinera actualizada: ${selection.station?.name ?? ''}',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo actualizar la gasolinera: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _toggleManualPrice(
    GroupConfig group,
    bool enabled,
    double currentPricePerL,
  ) async {
    if (_isSaving) return;

    if (enabled) {
      setState(() {
        _manualPriceEnabled = true;
        if (_manualPriceController.text.trim().isEmpty) {
          _manualPriceController.text = currentPricePerL.toStringAsFixed(3);
        }
      });
      return;
    }

    if (group.manualPriceOverride == null) {
      setState(() => _manualPriceEnabled = false);
      return;
    }

    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(manualPriceOverride: null),
          );
      if (mounted) {
        setState(() => _manualPriceEnabled = false);
        _showSnackBar('Precio manual desactivado · Usando MITECO');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo desactivar el precio manual: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _saveManualPrice(GroupConfig group) async {
    if (_isSaving) return;
    if (!(_manualFormKey.currentState?.validate() ?? false)) return;

    final parsed = parseFlexibleDecimal(_manualPriceController.text);
    if (parsed == null || parsed <= 0) return;

    final authorized = await _authorizeMutation(group);
    if (!authorized || !mounted) return;

    final rounded = CurrencyFormat.round3(parsed);
    setState(() => _isSaving = true);
    try {
      await ref.read(groupRepositoryProvider).updateGroupConfig(
            group.copyWith(manualPriceOverride: rounded),
          );
      if (mounted) {
        _manualPriceController.text = rounded.toStringAsFixed(3);
        _showSnackBar(
          'Precio manual guardado: ${CurrencyFormat.pricePerLiter(rounded)}',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('No se pudo guardar el precio manual: $error');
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

    final viewRole = ref.watch(effectiveViewRoleProvider);
    final isDriverView = viewRole == ActiveViewRole.driver;
    final liveFuelAsync = ref.watch(liveFuelProvider);
    final quote = resolveFuelQuote(
      group: group,
      liveFuelAsync: liveFuelAsync,
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final standardTripCost = CurrencyFormat.round2(
      (group.baseDistanceKm / 100.0) *
          group.consumptionLPer100Km *
          quote.pricePerL,
    );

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
                    Icons.directions_car_outlined,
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
                        'Coche y combustible',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Torrejón ↔ Alcalá · ${CurrencyFormat.euros(standardTripCost)} / viaje base',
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
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ext.subtleBorderColor),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Vista de pasajero · Solo lectura',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Form(
              key: _carFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('car_distance_field'),
                          controller: _distanceController,
                          enabled: isDriverView && !_isSaving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Distancia base',
                            helperText: 'Torrejón ↔ Alcalá',
                            suffixText: 'km',
                          ),
                          validator: (value) {
                            final parsed = parseFlexibleDecimal(value ?? '');
                            if (parsed == null || parsed <= 0) {
                              return 'Km > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('car_consumption_field'),
                          controller: _consumptionController,
                          enabled: isDriverView && !_isSaving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Consumo medio',
                            suffixText: 'L/100',
                          ),
                          validator: (value) {
                            final parsed = parseFlexibleDecimal(value ?? '');
                            if (parsed == null || parsed <= 0) {
                              return 'L/100 > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<FuelType>(
                    key: ValueKey(
                      'car_fuel_type_${group.fuelType.dbValue}_$_fuelDropdownEpoch',
                    ),
                    initialValue: group.fuelType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Combustible',
                      prefixIcon: Icon(Icons.local_gas_station_outlined),
                    ),
                    items: [
                      for (final fuel in FuelType.values)
                        DropdownMenuItem<FuelType>(
                          value: fuel,
                          child: Text(fuel.label),
                        ),
                    ],
                    onChanged: isDriverView && !_isSaving
                        ? (next) => _changeFuelType(group, next)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('save_car_config_button'),
                    onPressed: isDriverView && !_isSaving
                        ? () => _saveCarMetrics(group)
                        : null,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Guardar ajustes del coche'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: ext.subtleBorderColor),
            const SizedBox(height: 14),
            Text(
              'Gasolinera de referencia',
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
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.local_gas_station_rounded,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.stationName?.trim().isNotEmpty == true
                              ? group.stationName!
                              : 'Media de Torrejón / Alcalá',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          quote.isManualOverride
                              ? 'Precio manual activo: ${CurrencyFormat.pricePerLiter(quote.pricePerL)}'
                              : 'Precio actual: ${CurrencyFormat.pricePerLiter(quote.pricePerL)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('open_station_search_button'),
              onPressed: isDriverView && !_isSaving
                  ? () => _openStationSearch(group)
                  : null,
              icon: const Icon(Icons.search_rounded, size: 18),
              label: const Text('Buscar gasolinera en Torrejón / Alcalá'),
            ),
            const SizedBox(height: 14),
            Divider(color: ext.subtleBorderColor),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: isDriverView && !_isSaving
                        ? () => _toggleManualPrice(
                              group,
                              !_manualPriceEnabled,
                              quote.pricePerL,
                            )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'Usar precio manual (último repostaje)',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                Switch(
                  key: const ValueKey('manual_price_switch'),
                  value: _manualPriceEnabled,
                  onChanged: isDriverView && !_isSaving
                      ? (next) =>
                          _toggleManualPrice(group, next, quote.pricePerL)
                      : null,
                ),
              ],
            ),
            if (_manualPriceEnabled) ...[
              const SizedBox(height: 8),
              Form(
                key: _manualFormKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('manual_price_field'),
                        controller: _manualPriceController,
                        enabled: isDriverView && !_isSaving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Precio manual (€/L)',
                          hintText: '1,529',
                          suffixText: '€/L',
                        ),
                        validator: (value) {
                          final parsed = parseFlexibleDecimal(value ?? '');
                          if (parsed == null || parsed <= 0) {
                            return 'Introduce un precio > 0';
                          }
                          return null;
                        },
                        onFieldSubmitted: isDriverView && !_isSaving
                            ? (_) => _saveManualPrice(group)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: FilledButton.tonal(
                        key: const ValueKey('save_manual_price_button'),
                        onPressed: isDriverView && !_isSaving
                            ? () => _saveManualPrice(group)
                            : null,
                        child: const Text('Guardar precio'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
