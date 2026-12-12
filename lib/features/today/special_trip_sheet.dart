import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../data/repositories/trip_repository.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/services/trip_cost_calculator.dart';
import 'fuel_banner.dart';
import 'today_shared_widgets.dart';

enum _SpecialCostMode {
  byDistance,
  fixedCost,
}

/// Opens the modal bottom sheet to create or edit a special (`isSpecial: true`,
/// `TripMode.custom`) trip on [date].
Future<void> showSpecialTripSheet(
  BuildContext context, {
  required DateTime date,
  Trip? existingTrip,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SpecialTripSheet(
      date: normalizeCalendarDate(date),
      existingTrip: existingTrip,
    ),
  );
}

/// Bottom sheet form for logging or editing an ad-hoc special trip.
class SpecialTripSheet extends ConsumerStatefulWidget {
  const SpecialTripSheet({
    super.key,
    required this.date,
    this.existingTrip,
  });

  final DateTime date;
  final Trip? existingTrip;

  @override
  ConsumerState<SpecialTripSheet> createState() => _SpecialTripSheetState();
}

class _SpecialTripSheetState extends ConsumerState<SpecialTripSheet> {
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _distanceController = TextEditingController();
  final TextEditingController _fixedCostController = TextEditingController();

  _SpecialCostMode _costMode = _SpecialCostMode.byDistance;
  String? _tripDriverId;
  Set<String> _selectedMemberIds = <String>{};
  bool _initialized = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _notesController.dispose();
    _distanceController.dispose();
    _fixedCostController.dispose();
    super.dispose();
  }

  void _initializeFromContext({
    required GroupConfig? group,
    required bool hasMembersLoaded,
    required List<Member> activeMembers,
    required String regularDriverId,
  }) {
    if (_initialized) return;
    if (group == null || !hasMembersLoaded) return;

    _initialized = true;
    final activeIds = activeMembers.map((m) => m.id).toSet();
    final existing = widget.existingTrip;

    if (existing != null) {
      final rawDriver = existing.driverMemberId?.trim();
      _tripDriverId = (rawDriver != null &&
              rawDriver.isNotEmpty &&
              rawDriver != regularDriverId)
          ? rawDriver
          : null;
      _notesController.text = existing.notes ?? '';
      _selectedMemberIds = existing.participants
          .map((p) => p.memberId)
          .toSet();

      final effectiveInitDriverId =
          (_tripDriverId != null && _tripDriverId!.isNotEmpty)
              ? _tripDriverId!
              : regularDriverId;
      final legacyDistanceCost = (existing.distanceKm / 100.0) *
          group.consumptionLPer100Km *
          existing.fuelPricePerL;
      final realisticDistanceCalc = TripCostCalculator.calculate(
        baseDistanceKm: group.baseDistanceKm,
        consumptionLPer100Km: group.consumptionLPer100Km,
        fuelPricePerL: existing.fuelPricePerL,
        mode: TripMode.custom,
        customDistanceKm: existing.distanceKm,
        outboundMemberIds: _selectedMemberIds.toList(growable: false),
        returnMemberIds: _selectedMemberIds.toList(growable: false),
        driverId: effectiveInitDriverId,
        profile: group.effectiveConsumptionProfile,
        ridersCount: _selectedMemberIds.length,
      );
      final isDistanceFormula = existing.distanceKm > 0 &&
          existing.fuelPricePerL > 0 &&
          ((legacyDistanceCost - existing.totalCost).abs() <= 0.02 ||
              (realisticDistanceCalc.isValid &&
                  (realisticDistanceCalc.totalCost - existing.totalCost).abs() <=
                      0.02));

      if (isDistanceFormula) {
        _costMode = _SpecialCostMode.byDistance;
        _distanceController.text = existing.distanceKm.toStringAsFixed(1);
        _fixedCostController.text = existing.totalCost.toStringAsFixed(2);
      } else {
        _costMode = _SpecialCostMode.fixedCost;
        _distanceController.text = existing.distanceKm > 0
            ? existing.distanceKm.toStringAsFixed(1)
            : group.baseDistanceKm.toStringAsFixed(1);
        _fixedCostController.text = existing.totalCost.toStringAsFixed(2);
      }
    } else {
      _tripDriverId = null;
      _costMode = _SpecialCostMode.byDistance;
      _distanceController.text = group.baseDistanceKm.toStringAsFixed(1);
      _selectedMemberIds = Set<String>.from(activeIds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(currentGroupProvider).value;
    final membersAsync = ref.watch(groupMembersProvider);
    final members = membersAsync.value ?? const <Member>[];
    final activeMembers =
        members.where((m) => m.isActive).toList(growable: false);
    final activeMember = ref.watch(activeMemberProvider);
    final liveFuelAsync = ref.watch(liveFuelProvider);
    final closedMonths =
        ref.watch(closedMonthsProvider).value ?? const <String>{};

    final regularDriverId = members
            .cast<Member?>()
            .firstWhere((m) => m?.isDriver ?? false, orElse: () => null)
            ?.id ??
        '';

    _initializeFromContext(
      group: group,
      hasMembersLoaded: membersAsync.hasValue,
      activeMembers: activeMembers,
      regularDriverId: regularDriverId,
    );

    final normalizedDate = normalizeCalendarDate(widget.date);
    final yearMonth = formatYearMonth(normalizedDate);
    final isMonthClosed = closedMonths.contains(yearMonth);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    if (group == null || (!membersAsync.hasValue && membersAsync.isLoading)) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final existingInvolvedIds = widget.existingTrip == null
        ? const <String>{}
        : {
            ...widget.existingTrip!.participants.map((p) => p.memberId),
            if (widget.existingTrip!.driverMemberId != null)
              widget.existingTrip!.driverMemberId!,
          };
    final selectableMembers = widget.existingTrip == null
        ? activeMembers
        : members
            .where(
              (m) => m.isActive || existingInvolvedIds.contains(m.id),
            )
            .toList(growable: false);

    final liveQuote = resolveFuelQuote(
      group: group,
      liveFuelAsync: liveFuelAsync,
    );
    final effectiveFuelPrice =
        widget.existingTrip != null && widget.existingTrip!.fuelPricePerL > 0
            ? widget.existingTrip!.fuelPricePerL
            : liveQuote.pricePerL;
    final effectiveFuelSourceLabel =
        widget.existingTrip != null &&
                widget.existingTrip!.fuelSourceLabel.trim().isNotEmpty
            ? widget.existingTrip!.fuelSourceLabel
            : liveQuote.sourceLabel;

    final effectiveTripDriverId =
        (_tripDriverId != null && _tripDriverId!.isNotEmpty)
            ? _tripDriverId!
            : regularDriverId;
    final membersById = {for (final m in members) m.id: m};
    final customDriverName = (effectiveTripDriverId.isNotEmpty &&
            effectiveTripDriverId != regularDriverId)
        ? membersById[effectiveTripDriverId]?.name
        : null;
    final orderedSelectedIds = selectableMembers
        .where((m) => _selectedMemberIds.contains(m.id))
        .map((m) => m.id)
        .toList(growable: false);

    final TripCalculationResult calculation;
    if (_costMode == _SpecialCostMode.byDistance) {
      final parsedDistance = parseFlexibleDecimal(_distanceController.text);
      if (parsedDistance == null || parsedDistance <= 0) {
        calculation = const TripCalculationResult(
          totalCost: 0.0,
          effectiveDistanceKm: 0.0,
          sharesByMemberId: {},
          participantLegs: [],
          isValid: false,
          validationError: 'Introduce una distancia válida mayor que 0 km.',
        );
      } else {
        calculation = TripCostCalculator.calculate(
          baseDistanceKm: group.baseDistanceKm,
          consumptionLPer100Km: group.consumptionLPer100Km,
          fuelPricePerL: effectiveFuelPrice,
          mode: TripMode.custom,
          customDistanceKm: parsedDistance,
          outboundMemberIds: orderedSelectedIds,
          returnMemberIds: orderedSelectedIds,
          driverId: effectiveTripDriverId,
          profile: group.effectiveConsumptionProfile,
          ridersCount: orderedSelectedIds.length,
        );
      }
    } else {
      final parsedFixed = parseFlexibleDecimal(_fixedCostController.text);
      if (parsedFixed == null || parsedFixed < 0) {
        calculation = const TripCalculationResult(
          totalCost: 0.0,
          effectiveDistanceKm: 0.0,
          sharesByMemberId: {},
          participantLegs: [],
          isValid: false,
          validationError: 'Introduce un importe total válido en euros.',
        );
      } else {
        calculation = TripCostCalculator.calculate(
          baseDistanceKm: group.baseDistanceKm,
          consumptionLPer100Km: group.consumptionLPer100Km,
          fuelPricePerL: effectiveFuelPrice,
          mode: TripMode.custom,
          customDistanceKm: 0.0,
          customTotalCost: parsedFixed,
          outboundMemberIds: orderedSelectedIds,
          returnMemberIds: orderedSelectedIds,
          driverId: effectiveTripDriverId,
          profile: group.effectiveConsumptionProfile,
          ridersCount: orderedSelectedIds.length,
        );
      }
    }

    final isEditing = widget.existingTrip != null;
    final canSubmit = !isMonthClosed && calculation.isValid && !_isSaving;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEditing ? 'Editar viaje especial' : 'Nuevo viaje especial',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    formatSpanishShortDate(normalizedDate),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (isMonthClosed) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: ext.pendingColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: ext.pendingColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Mes cerrado (solo lectura)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _notesController,
              enabled: !isMonthClosed && !_isSaving,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Concepto o nota (opcional)',
                hintText: 'Ej. Examen tarde, laboratorio, recado...',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
            ),
            const SizedBox(height: 14),
            SegmentedButton<_SpecialCostMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<_SpecialCostMode>(
                  value: _SpecialCostMode.byDistance,
                  label: Text('Por kilómetros'),
                  icon: Icon(Icons.route_rounded, size: 18),
                ),
                ButtonSegment<_SpecialCostMode>(
                  value: _SpecialCostMode.fixedCost,
                  label: Text('Coste fijo (€)'),
                  icon: Icon(Icons.euro_rounded, size: 18),
                ),
              ],
              selected: {_costMode},
              onSelectionChanged: isMonthClosed || _isSaving
                  ? null
                  : (selection) {
                      setState(() {
                        _costMode = selection.first;
                        _errorMessage = null;
                      });
                    },
            ),
            const SizedBox(height: 14),
            if (_costMode == _SpecialCostMode.byDistance)
              TextFormField(
                controller: _distanceController,
                enabled: !isMonthClosed && !_isSaving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: InputDecoration(
                  labelText: 'Distancia (km)',
                  suffixText: 'km',
                  helperText: calculation.isValid &&
                          calculation.breakdown != null
                      ? '${CurrencyFormat.consumptionPer100Km(calculation.breakdown!.effectiveLPer100Km)} · ${CurrencyFormat.pricePerLiter(effectiveFuelPrice)}'
                      : '${group.consumptionLPer100Km.toStringAsFixed(1)} L/100km · ${CurrencyFormat.pricePerLiter(effectiveFuelPrice)}',
                ),
              )
            else
              TextFormField(
                controller: _fixedCostController,
                enabled: !isMonthClosed && !_isSaving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: const InputDecoration(
                  labelText: 'Importe total (€)',
                  suffixText: '€',
                  helperText: 'Se divide a partes iguales entre los seleccionados.',
                ),
              ),
            const SizedBox(height: 16),
            if (selectableMembers.isNotEmpty) ...[
              TripDriverSelector(
                key: const ValueKey('special_trip_driver_selector'),
                members: selectableMembers,
                regularDriverId: regularDriverId,
                selectedDriverId: _tripDriverId,
                enabled: !isMonthClosed && !_isSaving,
                onSelectDriver: (memberId) {
                  setState(() {
                    _errorMessage = null;
                    _tripDriverId =
                        memberId == regularDriverId ? null : memberId;
                    _selectedMemberIds.add(memberId);
                  });
                },
              ),
              const SizedBox(height: 14),
            ],
            Text(
              '¿Quién fue en este viaje?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            if (selectableMembers.isEmpty)
              Text(
                'No hay miembros disponibles para este viaje.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else
              MemberChipSelector(
                members: selectableMembers,
                selectedIds: _selectedMemberIds,
                lockedMemberId: effectiveTripDriverId.isEmpty
                    ? null
                    : effectiveTripDriverId,
                enabled: !isMonthClosed && !_isSaving,
                onToggle: (memberId) {
                  if (memberId == effectiveTripDriverId) return;
                  setState(() {
                    _errorMessage = null;
                    if (_selectedMemberIds.contains(memberId)) {
                      _selectedMemberIds.remove(memberId);
                    } else {
                      _selectedMemberIds.add(memberId);
                      if (effectiveTripDriverId.isNotEmpty) {
                        _selectedMemberIds.add(effectiveTripDriverId);
                      }
                    }
                  });
                },
              ),
            const SizedBox(height: 16),
            TripCostPreviewBanner(
              calculation: calculation,
              membersById: membersById,
              driverId: effectiveTripDriverId,
              customDriverName: customDriverName,
              subtitle: _costMode == _SpecialCostMode.byDistance
                  ? '${CurrencyFormat.pricePerLiter(effectiveFuelPrice)} · $effectiveFuelSourceLabel'
                  : 'Importe fijo personalizado',
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (isEditing) ...[
                  OutlinedButton.icon(
                    onPressed:
                        isMonthClosed || _isSaving ? null : _confirmDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Eliminar'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: canSubmit
                        ? () => _submit(
                              group: group,
                              normalizedDate: normalizedDate,
                              calculation: calculation,
                              effectiveFuelPrice: effectiveFuelPrice,
                              effectiveFuelSourceLabel:
                                  effectiveFuelSourceLabel,
                              activeMember: activeMember,
                            )
                        : null,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      isEditing
                          ? 'Actualizar viaje especial'
                          : 'Guardar viaje especial',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit({
    required GroupConfig group,
    required DateTime normalizedDate,
    required TripCalculationResult calculation,
    required double effectiveFuelPrice,
    required String effectiveFuelSourceLabel,
    required Member? activeMember,
  }) async {
    if (!calculation.isValid || _isSaving) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final actorId = activeMember?.id ?? '';
    final actorName = activeMember?.name ?? 'Un miembro';
    final rawNotes = _notesController.text.trim();
    final participants = calculation.participantLegs
        .map(
          (entry) => TripParticipant(
            memberId: entry.memberId,
            leg: entry.leg,
            shareAmount: entry.shareAmount,
          ),
        )
        .toList(growable: false);

    try {
      final repo = ref.read(tripRepositoryProvider);
      if (widget.existingTrip == null) {
        await repo.createSpecialTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: normalizedDate,
            isSpecial: true,
            mode: TripMode.custom,
            distanceKm: calculation.effectiveDistanceKm,
            fuelPricePerL: effectiveFuelPrice,
            fuelSourceLabel: effectiveFuelSourceLabel,
            totalCost: calculation.totalCost,
            driverMemberId: _tripDriverId,
            notes: rawNotes.isEmpty ? null : rawNotes,
            createdBy: actorId.isEmpty ? null : actorId,
            updatedBy: actorId.isEmpty ? null : actorId,
          ),
          participants: participants,
          actorMemberId: actorId,
          actorName: actorName,
        );
      } else {
        await repo.updateTrip(
          trip: widget.existingTrip!.copyWith(
            tripDate: normalizedDate,
            isSpecial: true,
            mode: TripMode.custom,
            distanceKm: calculation.effectiveDistanceKm,
            fuelPricePerL: effectiveFuelPrice,
            fuelSourceLabel: effectiveFuelSourceLabel,
            totalCost: calculation.totalCost,
            driverMemberId: _tripDriverId,
            notes: rawNotes.isEmpty ? null : rawNotes,
            updatedBy: actorId.isEmpty ? null : actorId,
          ),
          participants: participants,
          actorMemberId: actorId,
          actorName: actorName,
        );
      }

      if (!mounted) return;
      navigator.pop();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            widget.existingTrip == null
                ? 'Viaje especial añadido correctamente'
                : 'Viaje especial actualizado',
          ),
        ),
      );
    } on MonthClosedException {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'El mes está cerrado y no permite modificar viajes.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'No se pudo guardar el viaje especial. Inténtalo de nuevo.';
      });
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existingTrip;
    if (existing == null || _isSaving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar viaje especial'),
        content: const Text('¿Seguro que quieres eliminar este viaje especial?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final activeMember = ref.read(activeMemberProvider);

    try {
      await ref.read(tripRepositoryProvider).deleteTrip(
            groupId: existing.groupId,
            tripId: existing.id,
            yearMonth: existing.yearMonth,
            actorMemberId: activeMember?.id ?? '',
            actorName: activeMember?.name ?? 'Un miembro',
            tripSummary: existing.notes?.trim().isNotEmpty == true
                ? 'viaje especial "${existing.notes!.trim()}"'
                : 'un viaje especial',
          );
      if (!mounted) return;
      navigator.pop();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Viaje especial eliminado')),
      );
    } on MonthClosedException {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'El mes está cerrado y no permite eliminar viajes.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'No se pudo eliminar el viaje especial.';
      });
    }
  }
}
