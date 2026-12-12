import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../data/repositories/trip_repository.dart';
import '../../domain/models/consumption_profile.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/services/trip_cost_calculator.dart';
import '../profile/member_profile_sheet.dart';
import 'fuel_banner.dart';
import 'monthly_glance_card.dart';
import 'special_trip_sheet.dart';
import 'today_shared_widgets.dart';

/// "Hoy" tab screen: quick-tap daily standard trip logging, asymmetric leg
/// splitting, live fuel banner, ad-hoc special trips, and monthly summary card.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  DateTime? _syncedDate;
  bool _syncedHasMembers = false;
  bool _syncedHasTripsLoaded = false;
  Trip? _syncedExistingTrip;
  List<Trip> _syncedSplitCarTrips = const <Trip>[];

  TripMode _mode = TripMode.roundTrip;
  bool _splitByLeg = false;
  bool _isSplitCars = false;
  String? _tripDriverId;
  Set<String> _outboundSelectedIds = <String>{};
  Set<String> _returnSelectedIds = <String>{};
  List<_CarDraft> _extraCarDrafts = <_CarDraft>[];
  double? _quickFuelPriceOverride;
  bool _useLivePriceOverride = false;
  bool _isSaving = false;

  void _syncDraftIfNeeded({
    required DateTime selectedDate,
    required List<Member> activeMembers,
    required bool hasMembersLoaded,
    required bool hasTripsLoaded,
    required Trip? existingStandardTrip,
    required List<Trip> existingSplitCarTrips,
    required String regularDriverId,
  }) {
    final dateChanged = _syncedDate != selectedDate;
    final membersArrived = !_syncedHasMembers &&
        (activeMembers.isNotEmpty ||
            (existingStandardTrip != null && hasMembersLoaded));
    final tripsArrived = !_syncedHasTripsLoaded && hasTripsLoaded;
    final remoteTripChanged = existingStandardTrip != _syncedExistingTrip ||
        !_tripListsEqual(existingSplitCarTrips, _syncedSplitCarTrips);

    if (!dateChanged &&
        !membersArrived &&
        !tripsArrived &&
        !remoteTripChanged) {
      return;
    }

    _syncedDate = selectedDate;
    _syncedHasMembers = activeMembers.isNotEmpty ||
        (existingStandardTrip != null && hasMembersLoaded);
    _syncedHasTripsLoaded = hasTripsLoaded;
    _syncedExistingTrip = existingStandardTrip;
    _syncedSplitCarTrips = List<Trip>.unmodifiable(existingSplitCarTrips);

    if (dateChanged || remoteTripChanged) {
      _quickFuelPriceOverride = null;
      _useLivePriceOverride = false;
    }

    final activeIds = activeMembers.map((m) => m.id).toSet();
    final isSavedSplit = existingSplitCarTrips.isNotEmpty ||
        (existingStandardTrip?.notes?.startsWith(Trip.splitCarNotesPrefix) ??
            false);

    if (existingStandardTrip != null) {
      _applyExistingStandardTrip(
        existingStandardTrip,
        regularDriverId: regularDriverId,
      );
      if (isSavedSplit && !existingStandardTrip.isNoTrip) {
        _isSplitCars = true;
        _splitByLeg = false;
        _extraCarDrafts = existingSplitCarTrips.map((t) {
          final dId = (t.driverMemberId != null &&
                  t.driverMemberId!.trim().isNotEmpty)
              ? t.driverMemberId!.trim()
              : regularDriverId;
          final mIds = t.participants.map((p) => p.memberId).toSet();
          if (dId.isNotEmpty) mIds.add(dId);
          return _CarDraft(
            existingTripId: t.id,
            driverId: dId,
            mode: t.mode == TripMode.custom ? TripMode.roundTrip : t.mode,
            memberIds: mIds,
          );
        }).toList();
      } else {
        _isSplitCars = false;
        _extraCarDrafts = <_CarDraft>[];
      }
    } else if (dateChanged || membersArrived || remoteTripChanged) {
      _isSplitCars = false;
      _extraCarDrafts = <_CarDraft>[];
      _tripDriverId = null;
      _mode = TripMode.roundTrip;
      _splitByLeg = false;
      _outboundSelectedIds = Set<String>.from(activeIds);
      _returnSelectedIds = Set<String>.from(activeIds);
    }
  }

  bool _tripListsEqual(List<Trip> a, List<Trip> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _applyExistingStandardTrip(
    Trip trip, {
    required String regularDriverId,
  }) {
    if (trip.isNoTrip) {
      _tripDriverId = null;
      _mode = trip.mode == TripMode.custom ? TripMode.roundTrip : trip.mode;
      _splitByLeg = false;
      _outboundSelectedIds = <String>{};
      _returnSelectedIds = <String>{};
      return;
    }

    final rawDriver = trip.driverMemberId?.trim();
    _tripDriverId =
        (rawDriver != null &&
                rawDriver.isNotEmpty &&
                rawDriver != regularDriverId)
            ? rawDriver
            : null;

    final outboundIds = <String>{};
    final returnIds = <String>{};

    for (final p in trip.participants) {
      switch (p.leg) {
        case TripLeg.both:
          outboundIds.add(p.memberId);
          returnIds.add(p.memberId);
        case TripLeg.outbound:
          outboundIds.add(p.memberId);
        case TripLeg.returnOnly:
          returnIds.add(p.memberId);
      }
    }

    switch (trip.mode) {
      case TripMode.roundTrip:
        _mode = TripMode.roundTrip;
        final hasAsymmetricLegs =
            trip.participants.any((p) => p.leg != TripLeg.both) ||
                !_setsEqual(outboundIds, returnIds);
        _splitByLeg = hasAsymmetricLegs;
        _outboundSelectedIds = outboundIds;
        _returnSelectedIds = returnIds;
      case TripMode.outbound:
        _mode = TripMode.outbound;
        _splitByLeg = false;
        _outboundSelectedIds = outboundIds;
        _returnSelectedIds = Set<String>.from(outboundIds);
      case TripMode.returnOnly:
        _mode = TripMode.returnOnly;
        _splitByLeg = false;
        _returnSelectedIds = returnIds;
        _outboundSelectedIds = Set<String>.from(returnIds);
      case TripMode.custom:
        _mode = TripMode.roundTrip;
        _splitByLeg = false;
        final unionIds = outboundIds.union(returnIds);
        _outboundSelectedIds = unionIds;
        _returnSelectedIds = Set<String>.from(unionIds);
    }
  }

  bool _setsEqual(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }

  void _toggleSingleSelection(
    String memberId, {
    required String effectiveDriverId,
  }) {
    setState(() {
      final targetSet = _mode == TripMode.returnOnly
          ? _returnSelectedIds
          : _outboundSelectedIds;
      if (targetSet.contains(memberId)) {
        if (memberId == effectiveDriverId) return;
        targetSet.remove(memberId);
      } else {
        if (_isSplitCars &&
            _extraCarDrafts.any((c) => c.driverId == memberId)) {
          return;
        }
        targetSet.add(memberId);
        if (effectiveDriverId.isNotEmpty) {
          targetSet.add(effectiveDriverId);
        }
        if (_isSplitCars) {
          for (final extra in _extraCarDrafts) {
            if (extra.driverId != memberId) {
              extra.memberIds.remove(memberId);
            }
          }
        }
      }
      if (!_splitByLeg) {
        _outboundSelectedIds = Set<String>.from(targetSet);
        _returnSelectedIds = Set<String>.from(targetSet);
      }
    });
  }

  void _toggleLegSelection({
    required bool isOutbound,
    required String memberId,
    required String effectiveDriverId,
  }) {
    setState(() {
      final targetSet =
          isOutbound ? _outboundSelectedIds : _returnSelectedIds;
      if (targetSet.contains(memberId)) {
        if (memberId == effectiveDriverId) return;
        targetSet.remove(memberId);
      } else {
        targetSet.add(memberId);
        if (effectiveDriverId.isNotEmpty) {
          targetSet.add(effectiveDriverId);
        }
      }
    });
  }

  void _selectTripDriver({
    required String memberId,
    required String regularDriverId,
  }) {
    if (_isSplitCars && _extraCarDrafts.any((c) => c.driverId == memberId)) {
      return;
    }
    setState(() {
      _tripDriverId = memberId == regularDriverId ? null : memberId;
      if (_isSplitCars) {
        for (final extra in _extraCarDrafts) {
          extra.memberIds.remove(memberId);
        }
      }
      if (_mode == TripMode.outbound) {
        _outboundSelectedIds.add(memberId);
        if (!_splitByLeg) {
          _returnSelectedIds.add(memberId);
        }
      } else if (_mode == TripMode.returnOnly) {
        _returnSelectedIds.add(memberId);
        if (!_splitByLeg) {
          _outboundSelectedIds.add(memberId);
        }
      } else {
        _outboundSelectedIds.add(memberId);
        _returnSelectedIds.add(memberId);
      }
    });
  }

  void _toggleSplitCars({
    required List<Member> selectableMembers,
    required String regularDriverId,
  }) {
    if (_isSplitCars) {
      setState(() {
        _isSplitCars = false;
        _extraCarDrafts = <_CarDraft>[];
      });
      return;
    }

    if (selectableMembers.length < 2) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Necesitas al menos 2 personas para ir en varios coches.'),
        ),
      );
      return;
    }

    final car1DriverId =
        (_tripDriverId != null && _tripDriverId!.isNotEmpty)
            ? _tripDriverId!
            : regularDriverId;
    final car2Driver = selectableMembers.firstWhere(
      (m) => m.id != car1DriverId,
      orElse: () => selectableMembers.last,
    );

    setState(() {
      _isSplitCars = true;
      _splitByLeg = false;
      if (car1DriverId.isNotEmpty) {
        _outboundSelectedIds.add(car1DriverId);
        _returnSelectedIds.add(car1DriverId);
      }
      _outboundSelectedIds.remove(car2Driver.id);
      _returnSelectedIds.remove(car2Driver.id);
      _extraCarDrafts = <_CarDraft>[
        _CarDraft(
          driverId: car2Driver.id,
          mode: TripMode.roundTrip,
          memberIds: <String>{car2Driver.id},
        ),
      ];
    });
  }

  void _addExtraCar({
    required List<Member> selectableMembers,
    required String car1DriverId,
  }) {
    final usedDrivers = <String>{
      if (car1DriverId.isNotEmpty) car1DriverId,
      ..._extraCarDrafts.map((c) => c.driverId),
    };
    final candidate = selectableMembers
        .cast<Member?>()
        .firstWhere(
          (m) => m != null && !usedDrivers.contains(m.id),
          orElse: () => null,
        );
    if (candidate == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('No quedan más personas disponibles para conducir otro coche.'),
        ),
      );
      return;
    }

    setState(() {
      _outboundSelectedIds.remove(candidate.id);
      _returnSelectedIds.remove(candidate.id);
      for (final extra in _extraCarDrafts) {
        extra.memberIds.remove(candidate.id);
      }
      _extraCarDrafts.add(
        _CarDraft(
          driverId: candidate.id,
          mode: TripMode.roundTrip,
          memberIds: <String>{candidate.id},
        ),
      );
    });
  }

  void _removeExtraCar(int index) {
    setState(() {
      _extraCarDrafts.removeAt(index);
      if (_extraCarDrafts.isEmpty) {
        _isSplitCars = false;
      }
    });
  }

  void _selectExtraCarDriver({
    required int index,
    required String memberId,
    required String car1DriverId,
  }) {
    if (memberId == car1DriverId) return;
    for (var i = 0; i < _extraCarDrafts.length; i++) {
      if (i != index && _extraCarDrafts[i].driverId == memberId) return;
    }
    setState(() {
      _extraCarDrafts[index].driverId = memberId;
      _extraCarDrafts[index].memberIds.add(memberId);
      _outboundSelectedIds.remove(memberId);
      _returnSelectedIds.remove(memberId);
      for (var i = 0; i < _extraCarDrafts.length; i++) {
        if (i != index) {
          _extraCarDrafts[i].memberIds.remove(memberId);
        }
      }
    });
  }

  void _toggleExtraCarMember({
    required int index,
    required String memberId,
    required String car1DriverId,
  }) {
    final car = _extraCarDrafts[index];
    if (car.memberIds.contains(memberId)) {
      if (memberId == car.driverId) return;
      setState(() => car.memberIds.remove(memberId));
      return;
    }
    if (memberId == car1DriverId) return;
    for (var i = 0; i < _extraCarDrafts.length; i++) {
      if (i != index && _extraCarDrafts[i].driverId == memberId) return;
    }
    setState(() {
      car.memberIds.add(memberId);
      _outboundSelectedIds.remove(memberId);
      _returnSelectedIds.remove(memberId);
      for (var i = 0; i < _extraCarDrafts.length; i++) {
        if (i != index) {
          _extraCarDrafts[i].memberIds.remove(memberId);
        }
      }
    });
  }

  void _toggleSplitByLeg(bool value) {
    setState(() {
      _splitByLeg = value;
      if (!value) {
        final merged = _outboundSelectedIds.union(_returnSelectedIds);
        _outboundSelectedIds = Set<String>.from(merged);
        _returnSelectedIds = Set<String>.from(merged);
      }
    });
  }

  void _toggleNoRidersToday({
    required bool isCurrentlyNoRiders,
    required List<Member> selectableMembers,
  }) {
    setState(() {
      _isSplitCars = false;
      _extraCarDrafts = <_CarDraft>[];
      _tripDriverId = null;
      if (isCurrentlyNoRiders) {
        final restored = selectableMembers
            .where((m) => m.isActive)
            .map((m) => m.id)
            .toSet();
        final fallbackIds = restored.isNotEmpty
            ? restored
            : selectableMembers.map((m) => m.id).toSet();
        _outboundSelectedIds = Set<String>.from(fallbackIds);
        _returnSelectedIds = Set<String>.from(fallbackIds);
      } else {
        _splitByLeg = false;
        _outboundSelectedIds = <String>{};
        _returnSelectedIds = <String>{};
      }
    });
  }

  void _onTripModeChanged(TripMode nextMode) {
    if (nextMode == _mode) return;
    setState(() {
      final prevMode = _mode;
      _mode = nextMode;
      if (nextMode != TripMode.roundTrip) {
        final sourceSet = (prevMode == TripMode.returnOnly ||
                (prevMode == TripMode.roundTrip &&
                    _splitByLeg &&
                    nextMode == TripMode.returnOnly))
            ? _returnSelectedIds
            : _outboundSelectedIds;
        final synced = Set<String>.from(sourceSet);
        _outboundSelectedIds = synced;
        _returnSelectedIds = Set<String>.from(synced);
        _splitByLeg = false;
      } else if (!_splitByLeg) {
        final activeSingleSet = prevMode == TripMode.returnOnly
            ? _returnSelectedIds
            : _outboundSelectedIds;
        final synced = Set<String>.from(activeSingleSet);
        _outboundSelectedIds = synced;
        _returnSelectedIds = Set<String>.from(synced);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final groupAsync = ref.watch(currentGroupProvider);
    final membersAsync = ref.watch(groupMembersProvider);
    final group = groupAsync.value;
    final members = membersAsync.value ?? const <Member>[];
    final activeMember = ref.watch(activeMemberProvider);
    final viewRole = ref.watch(effectiveViewRoleProvider);
    final selectedDate = ref.watch(selectedTodayDateProvider);
    final selectedYearMonth = formatYearMonth(selectedDate);

    final tripsAsync = ref.watch(monthTripsProvider(selectedYearMonth));
    final closedMonths =
        ref.watch(closedMonthsProvider).value ?? const <String>{};
    final liveFuelAsync = ref.watch(liveFuelProvider);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    if (group == null && groupAsync.isLoading) {
      return const Scaffold(
        body: SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (group == null) {
      return Scaffold(
        body: SafeArea(
          child: GroupLoadErrorCard(
            onRetry: () {
              ref.invalidate(currentGroupProvider);
              if (membersAsync.hasError) {
                ref.invalidate(groupMembersProvider);
              }
            },
            onBackToStart: () =>
                ref.read(sessionProvider.notifier).clearSession(),
          ),
        ),
      );
    }

    final activeMembers =
        members.where((m) => m.isActive).toList(growable: false);
    final hasTripsError = tripsAsync.hasError && !tripsAsync.hasValue;
    final monthTrips = tripsAsync.value ?? const <Trip>[];

    Trip? existingStandardTrip;
    final splitCarTripsOnDate = <Trip>[];
    final regularSpecialTripsOnDate = <Trip>[];
    for (final trip in monthTrips) {
      if (normalizeCalendarDate(trip.tripDate) != selectedDate) continue;
      if (trip.isSplitCar) {
        splitCarTripsOnDate.add(trip);
      } else if (trip.isSpecial) {
        regularSpecialTripsOnDate.add(trip);
      } else {
        existingStandardTrip ??= trip;
      }
    }

    final regularDriverId = members
            .cast<Member?>()
            .firstWhere((m) => m?.isDriver ?? false, orElse: () => null)
            ?.id ??
        '';
    final membersById = {for (final m in members) m.id: m};

    _syncDraftIfNeeded(
      selectedDate: selectedDate,
      activeMembers: activeMembers,
      hasMembersLoaded: membersAsync.hasValue,
      hasTripsLoaded: tripsAsync.hasValue,
      existingStandardTrip: existingStandardTrip,
      existingSplitCarTrips: splitCarTripsOnDate,
      regularDriverId: regularDriverId,
    );

    final existingInvolvedIds = <String>{
      if (existingStandardTrip != null) ...[
        ...existingStandardTrip.participants.map((p) => p.memberId),
        if (existingStandardTrip.driverMemberId != null)
          existingStandardTrip.driverMemberId!,
      ],
      for (final st in splitCarTripsOnDate) ...[
        ...st.participants.map((p) => p.memberId),
        if (st.driverMemberId != null) st.driverMemberId!,
      ],
    };
    final selectableMembers = existingStandardTrip == null &&
            splitCarTripsOnDate.isEmpty
        ? activeMembers
        : members
            .where(
              (m) => m.isActive || existingInvolvedIds.contains(m.id),
            )
            .toList(growable: false);
    final selectableIds = selectableMembers.map((m) => m.id).toSet();

    final isMonthClosed = closedMonths.contains(selectedYearMonth);
    final liveQuote = resolveFuelQuote(
      group: group,
      liveFuelAsync: liveFuelAsync,
      quickOverridePrice: _quickFuelPriceOverride,
    );

    final useFrozenTripPrice = existingStandardTrip != null &&
        _quickFuelPriceOverride == null &&
        !_useLivePriceOverride &&
        existingStandardTrip.fuelPricePerL > 0;
    final effectiveFuelPrice = useFrozenTripPrice
        ? existingStandardTrip.fuelPricePerL
        : liveQuote.pricePerL;
    final effectiveFuelSourceLabel = useFrozenTripPrice
        ? existingStandardTrip.fuelSourceLabel
        : liveQuote.sourceLabel;

    final effectiveTripDriverId =
        (_tripDriverId != null && _tripDriverId!.isNotEmpty)
            ? _tripDriverId!
            : regularDriverId;
    final customDriverName = (effectiveTripDriverId.isNotEmpty &&
            effectiveTripDriverId != regularDriverId)
        ? membersById[effectiveTripDriverId]?.name
        : null;

    final orderedOutboundIds = selectableMembers
        .where(
          (m) =>
              _outboundSelectedIds.contains(m.id) &&
              selectableIds.contains(m.id),
        )
        .map((m) => m.id)
        .toList(growable: false);
    final orderedReturnIds = selectableMembers
        .where(
          (m) =>
              _returnSelectedIds.contains(m.id) &&
              selectableIds.contains(m.id),
        )
        .map((m) => m.id)
        .toList(growable: false);
    final effectiveReturnIds = (_mode == TripMode.roundTrip && !_splitByLeg)
        ? orderedOutboundIds
        : orderedReturnIds;
    final activeLegRiderIds = switch (_mode) {
      TripMode.roundTrip => <String>{
          ...orderedOutboundIds,
          ...effectiveReturnIds,
        },
      TripMode.outbound => orderedOutboundIds.toSet(),
      TripMode.returnOnly => effectiveReturnIds.toSet(),
      TripMode.custom => orderedOutboundIds.toSet(),
    };
    final ridersCount = activeLegRiderIds.length;
    final consumptionProfile = group.effectiveConsumptionProfile;

    final calculation = TripCostCalculator.calculate(
      baseDistanceKm: group.baseDistanceKm,
      consumptionLPer100Km: group.consumptionLPer100Km,
      fuelPricePerL: effectiveFuelPrice,
      mode: _mode,
      outboundMemberIds: orderedOutboundIds,
      returnMemberIds: effectiveReturnIds,
      driverId: effectiveTripDriverId,
      allowEmptyDay: true,
      profile: consumptionProfile,
      ridersCount: ridersCount,
    );

    final extraCarCalculations = <TripCalculationResult>[
      for (final draft in _extraCarDrafts)
        TripCostCalculator.calculate(
          baseDistanceKm: group.baseDistanceKm,
          consumptionLPer100Km: group.consumptionLPer100Km,
          fuelPricePerL: effectiveFuelPrice,
          mode: draft.mode,
          outboundMemberIds: selectableMembers
              .where((m) => draft.memberIds.contains(m.id))
              .map((m) => m.id)
              .toList(growable: false),
          returnMemberIds: selectableMembers
              .where((m) => draft.memberIds.contains(m.id))
              .map((m) => m.id)
              .toList(growable: false),
          driverId: draft.driverId,
          profile: consumptionProfile,
          ridersCount: draft.memberIds.length,
        ),
    ];

    final allCarsValid = calculation.isValid &&
        (!_isSplitCars || extraCarCalculations.every((c) => c.isValid));

    final isNoTripSelected = !_isSplitCars &&
        calculation.isValid &&
        calculation.participantLegs.isEmpty &&
        calculation.totalCost == 0.0;

    final effectiveCardDistance = isNoTripSelected
        ? 0.0
        : (_mode == TripMode.roundTrip
            ? group.baseDistanceKm
            : group.baseDistanceKm / 2.0);

    final showUseLivePriceButton = useFrozenTripPrice &&
        !isMonthClosed &&
        !liveQuote.isFallbackEstimate &&
        (liveQuote.pricePerL - existingStandardTrip.fuelPricePerL).abs() >=
            0.0005;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            _TodayHeader(
              groupName: group.name,
              activeMember: activeMember,
              viewRole: viewRole,
              onOpenProfile: activeMember != null
                  ? () => showMemberProfileSheet(context)
                  : null,
              onToggleRolePreview: activeMember?.isDriver == true
                  ? () {
                      final next = viewRole == ActiveViewRole.driver
                          ? ActiveViewRole.passenger
                          : ActiveViewRole.driver;
                      ref
                          .read(activeViewRoleOverrideProvider.notifier)
                          .setRoleOverride(next);
                    }
                  : null,
            ),
            const SizedBox(height: 12),
            FuelBanner(
              quickPriceOverride: _quickFuelPriceOverride,
              onQuickPriceChanged: (price) {
                setState(() {
                  _quickFuelPriceOverride = price;
                  _useLivePriceOverride = false;
                });
              },
            ),
            const SizedBox(height: 12),
            _DateStepperBar(
              selectedDate: selectedDate,
              isMonthClosed: isMonthClosed,
              onStepDays: (delta) =>
                  ref.read(selectedTodayDateProvider.notifier).stepDays(delta),
              onPickDate: () => _pickDate(context, selectedDate),
              onAddSpecial: () =>
                  showSpecialTripSheet(context, date: selectedDate),
            ),
            if (isMonthClosed) ...[
              const SizedBox(height: 12),
              _ClosedMonthBanner(yearMonth: selectedYearMonth),
            ],
            const SizedBox(height: 14),
            if (hasTripsError)
              TripsLoadErrorBanner(
                message:
                    'No se pudieron cargar los viajes del mes. Reintenta para ver o editar el día.',
                onRetry: () =>
                    ref.invalidate(monthTripsProvider(selectedYearMonth)),
              )
            else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(
                                  existingStandardTrip != null
                                      ? Icons.check_circle_rounded
                                      : Icons.directions_car_rounded,
                                  size: 20,
                                  color: existingStandardTrip != null
                                      ? ext.paidColor
                                      : colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _isSplitCars
                                        ? 'Coche 1 · Por separado'
                                        : (existingStandardTrip != null
                                            ? 'Viaje estándar (guardado)'
                                            : 'Viaje estándar'),
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: ext.subtleBorderColor),
                            ),
                            child: Text(
                              '${effectiveCardDistance.toStringAsFixed(1)} km',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SegmentedButton<TripMode>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        segments: const [
                          ButtonSegment<TripMode>(
                            value: TripMode.roundTrip,
                            label: Text(
                              'Ida y vuelta',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ButtonSegment<TripMode>(
                            value: TripMode.outbound,
                            label: Text(
                              'Solo ida',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ButtonSegment<TripMode>(
                            value: TripMode.returnOnly,
                            label: Text(
                              'Solo vuelta',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: isMonthClosed || _isSaving
                            ? null
                            : (selection) =>
                                _onTripModeChanged(selection.first),
                      ),
                      const SizedBox(height: 14),
                      if (selectableMembers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'No hay miembros activos en este grupo.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else ...[
                        TripDriverSelector(
                          key: const ValueKey('trip_driver_selector'),
                          members: selectableMembers,
                          regularDriverId: regularDriverId,
                          selectedDriverId: _tripDriverId,
                          enabled: !isMonthClosed && !_isSaving,
                          onSelectDriver: (id) => _selectTripDriver(
                            memberId: id,
                            regularDriverId: regularDriverId,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _mode == TripMode.roundTrip && _splitByLeg
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _LegSectionHeader(
                                      label: 'Ida',
                                      count: orderedOutboundIds.length,
                                    ),
                                    const SizedBox(height: 8),
                                    MemberChipSelector(
                                      members: selectableMembers,
                                      selectedIds: _outboundSelectedIds,
                                      lockedMemberId: isNoTripSelected ||
                                              effectiveTripDriverId.isEmpty
                                          ? null
                                          : effectiveTripDriverId,
                                      enabled: !isMonthClosed && !_isSaving,
                                      onToggle: (id) => _toggleLegSelection(
                                        isOutbound: true,
                                        memberId: id,
                                        effectiveDriverId:
                                            effectiveTripDriverId,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _LegSectionHeader(
                                      label: 'Vuelta',
                                      count: orderedReturnIds.length,
                                    ),
                                    const SizedBox(height: 8),
                                    MemberChipSelector(
                                      members: selectableMembers,
                                      selectedIds: _returnSelectedIds,
                                      lockedMemberId: isNoTripSelected ||
                                              effectiveTripDriverId.isEmpty
                                          ? null
                                          : effectiveTripDriverId,
                                      enabled: !isMonthClosed && !_isSaving,
                                      onToggle: (id) => _toggleLegSelection(
                                        isOutbound: false,
                                        memberId: id,
                                        effectiveDriverId:
                                            effectiveTripDriverId,
                                      ),
                                    ),
                                  ],
                                )
                              : MemberChipSelector(
                                  members: selectableMembers,
                                  selectedIds: _mode == TripMode.returnOnly
                                      ? _returnSelectedIds
                                      : _outboundSelectedIds,
                                  lockedMemberId: isNoTripSelected ||
                                          effectiveTripDriverId.isEmpty
                                      ? null
                                      : effectiveTripDriverId,
                                  enabled: !isMonthClosed && !_isSaving,
                                  onToggle: (id) => _toggleSingleSelection(
                                    id,
                                    effectiveDriverId: effectiveTripDriverId,
                                  ),
                                ),
                        ),
                        if (_mode == TripMode.roundTrip && !_isSplitCars) ...[
                          const SizedBox(height: 10),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: isMonthClosed || _isSaving
                                ? null
                                : () => _toggleSplitByLeg(!_splitByLeg),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.alt_route_rounded,
                                    size: 18,
                                    color: colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Separar ida y vuelta por persona',
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: _splitByLeg,
                                    onChanged: isMonthClosed || _isSaving
                                        ? null
                                        : _toggleSplitByLeg,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilterChip(
                              key: const ValueKey('no_riders_today_button'),
                              selected: isNoTripSelected,
                              showCheckmark: false,
                              avatar: Icon(
                                isNoTripSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.event_busy_rounded,
                                size: 17,
                                color: isNoTripSelected
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                              ),
                              label: const Text('Hoy no fue nadie'),
                              onSelected: isMonthClosed || _isSaving
                                  ? null
                                  : (_) => _toggleNoRidersToday(
                                        isCurrentlyNoRiders: isNoTripSelected,
                                        selectableMembers: selectableMembers,
                                      ),
                            ),
                            FilterChip(
                              key: const ValueKey('split_cars_button'),
                              selected: _isSplitCars,
                              showCheckmark: false,
                              avatar: Icon(
                                _isSplitCars
                                    ? Icons.check_circle_rounded
                                    : Icons.commute_rounded,
                                size: 17,
                                color: _isSplitCars
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                              ),
                              label: const Text('Vamos por separado'),
                              onSelected: isMonthClosed || _isSaving
                                  ? null
                                  : (_) => _toggleSplitCars(
                                        selectableMembers: selectableMembers,
                                        regularDriverId: regularDriverId,
                                      ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      TripCostPreviewBanner(
                        calculation: calculation,
                        membersById: membersById,
                        driverId: effectiveTripDriverId,
                        customDriverName:
                            isNoTripSelected ? null : customDriverName,
                        consumptionProfile: consumptionProfile,
                        effectivePeopleCount: ridersCount,
                        showBreakdown: true,
                        subtitle: useFrozenTripPrice
                            ? 'Precio guardado: ${CurrencyFormat.pricePerLiter(effectiveFuelPrice)} · $effectiveFuelSourceLabel'
                            : '${CurrencyFormat.pricePerLiter(effectiveFuelPrice)} · $effectiveFuelSourceLabel',
                      ),
                      if (showUseLivePriceButton) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => setState(() {
                              _quickFuelPriceOverride = null;
                              _useLivePriceOverride = true;
                            }),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: Text(
                              'Usar precio actual (${CurrencyFormat.pricePerLiter(liveQuote.pricePerL)})',
                            ),
                          ),
                        ),
                      ],
                      if (_isSplitCars) ...[
                        const SizedBox(height: 14),
                        for (var i = 0; i < _extraCarDrafts.length; i++) ...[
                          _ExtraCarCard(
                            carNumber: i + 2,
                            draft: _extraCarDrafts[i],
                            calculation: extraCarCalculations[i],
                            selectableMembers: selectableMembers,
                            membersById: membersById,
                            regularDriverId: regularDriverId,
                            unavailableDriverIds: {
                              if (effectiveTripDriverId.isNotEmpty)
                                effectiveTripDriverId,
                              for (var j = 0;
                                  j < _extraCarDrafts.length;
                                  j++)
                                if (j != i) _extraCarDrafts[j].driverId,
                            },
                            enabled: !isMonthClosed && !_isSaving,
                            effectiveFuelPrice: effectiveFuelPrice,
                            effectiveFuelSourceLabel:
                                effectiveFuelSourceLabel,
                            consumptionProfile: consumptionProfile,
                            onSelectDriver: (id) => _selectExtraCarDriver(
                              index: i,
                              memberId: id,
                              car1DriverId: effectiveTripDriverId,
                            ),
                            onToggleMember: (id) => _toggleExtraCarMember(
                              index: i,
                              memberId: id,
                              car1DriverId: effectiveTripDriverId,
                            ),
                            onChangeMode: (nextMode) {
                              setState(() {
                                _extraCarDrafts[i].mode = nextMode;
                              });
                            },
                            onRemove: () => _removeExtraCar(i),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            key: const ValueKey('add_extra_car_button'),
                            onPressed: isMonthClosed || _isSaving
                                ? null
                                : () => _addExtraCar(
                                      selectableMembers: selectableMembers,
                                      car1DriverId: effectiveTripDriverId,
                                    ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Añadir otro coche'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: (!isMonthClosed &&
                                  allCarsValid &&
                                  !_isSaving &&
                                  selectableMembers.isNotEmpty)
                              ? () => _saveStandardTrip(
                                    group: group,
                                    selectedDate: selectedDate,
                                    calculation: calculation,
                                    extraCarCalculations: extraCarCalculations,
                                    effectiveFuelPrice: effectiveFuelPrice,
                                    effectiveFuelSourceLabel:
                                        effectiveFuelSourceLabel,
                                    existingStandardTrip: existingStandardTrip,
                                    existingSplitCarTrips: splitCarTripsOnDate,
                                    regularDriverId: regularDriverId,
                                    activeMember: activeMember,
                                  )
                              : null,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : Icon(
                                  existingStandardTrip != null
                                      ? Icons.update_rounded
                                      : Icons.check_rounded,
                                ),
                          label: Text(
                            _isSplitCars
                                ? (existingStandardTrip != null
                                    ? 'Actualizar (${_extraCarDrafts.length + 1} coches)'
                                    : 'Guardar (${_extraCarDrafts.length + 1} coches)')
                                : isNoTripSelected
                                    ? (existingStandardTrip != null
                                        ? 'Actualizar: no fue nadie'
                                        : 'Guardar: no fue nadie')
                                    : (existingStandardTrip != null
                                        ? 'Actualizar viaje'
                                        : 'Guardar viaje'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _SpecialTripsSection(
                date: selectedDate,
                specialTrips: regularSpecialTripsOnDate,
                isMonthClosed: isMonthClosed,
                onAdd: () => showSpecialTripSheet(context, date: selectedDate),
                onEdit: (trip) => showSpecialTripSheet(
                  context,
                  date: selectedDate,
                  existingTrip: trip,
                ),
              ),
            ],
            const SizedBox(height: 14),
            MonthlyGlanceCard(yearMonth: selectedYearMonth),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate(BuildContext context, DateTime current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      ref.read(selectedTodayDateProvider.notifier).setDate(picked);
    }
  }

  Future<void> _saveStandardTrip({
    required GroupConfig group,
    required DateTime selectedDate,
    required TripCalculationResult calculation,
    required List<TripCalculationResult> extraCarCalculations,
    required double effectiveFuelPrice,
    required String effectiveFuelSourceLabel,
    required Trip? existingStandardTrip,
    required List<Trip> existingSplitCarTrips,
    required String regularDriverId,
    required Member? activeMember,
  }) async {
    if (_isSaving || !calculation.isValid) return;
    if (_isSplitCars && extraCarCalculations.any((c) => !c.isValid)) return;

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final actorId = activeMember?.id ?? '';
    final actorName = activeMember?.name ?? 'Un miembro';

    final participants = calculation.participantLegs
        .map(
          (entry) => TripParticipant(
            memberId: entry.memberId,
            leg: entry.leg,
            shareAmount: entry.shareAmount,
          ),
        )
        .toList(growable: false);

    final isNoTrip =
        !_isSplitCars && participants.isEmpty && calculation.totalCost == 0.0;

    final trip = Trip(
      id: existingStandardTrip?.id ?? '',
      groupId: group.id,
      tripDate: selectedDate,
      isSpecial: false,
      mode: _mode,
      distanceKm: isNoTrip ? 0.0 : calculation.effectiveDistanceKm,
      fuelPricePerL: effectiveFuelPrice,
      fuelSourceLabel: effectiveFuelSourceLabel,
      totalCost: isNoTrip ? 0.0 : calculation.totalCost,
      driverMemberId: isNoTrip ? null : _tripDriverId,
      notes: isNoTrip
          ? 'Sin viaje'
          : (_isSplitCars ? '${Trip.splitCarNotesPrefix}1' : null),
      createdBy: existingStandardTrip?.createdBy ??
          (actorId.isEmpty ? null : actorId),
      updatedBy: actorId.isEmpty ? null : actorId,
    );

    final repo = ref.read(tripRepositoryProvider);
    try {
      await repo.upsertStandardTrip(
        trip: trip,
        participants: participants,
        actorMemberId: actorId,
        actorName: actorName,
      );

      final keptExtraIds = _isSplitCars
          ? _extraCarDrafts
              .map((d) => d.existingTripId)
              .whereType<String>()
              .toSet()
          : const <String>{};

      for (final oldSplit in existingSplitCarTrips) {
        if (!keptExtraIds.contains(oldSplit.id)) {
          await repo.deleteTrip(
            groupId: group.id,
            tripId: oldSplit.id,
            yearMonth: oldSplit.yearMonth,
            actorMemberId: actorId,
            actorName: actorName,
            tripSummary: oldSplit.notes ?? 'Coche extra',
          );
        }
      }

      if (_isSplitCars) {
        final existingById = {for (final t in existingSplitCarTrips) t.id: t};
        for (var i = 0; i < _extraCarDrafts.length; i++) {
          final draft = _extraCarDrafts[i];
          final calc = extraCarCalculations[i];
          final extraParticipants = calc.participantLegs
              .map(
                (e) => TripParticipant(
                  memberId: e.memberId,
                  leg: e.leg,
                  shareAmount: e.shareAmount,
                ),
              )
              .toList(growable: false);
          final prior = draft.existingTripId != null
              ? existingById[draft.existingTripId!]
              : null;
          final extraTrip = Trip(
            id: draft.existingTripId ?? '',
            groupId: group.id,
            tripDate: selectedDate,
            isSpecial: true,
            mode: draft.mode,
            distanceKm: calc.effectiveDistanceKm,
            fuelPricePerL: effectiveFuelPrice,
            fuelSourceLabel: effectiveFuelSourceLabel,
            totalCost: calc.totalCost,
            driverMemberId:
                draft.driverId == regularDriverId ? null : draft.driverId,
            notes: '${Trip.splitCarNotesPrefix}${i + 2}',
            createdBy: prior?.createdBy ?? (actorId.isEmpty ? null : actorId),
            updatedBy: actorId.isEmpty ? null : actorId,
          );
          if (prior != null) {
            await repo.updateTrip(
              trip: extraTrip,
              participants: extraParticipants,
              actorMemberId: actorId,
              actorName: actorName,
            );
          } else {
            await repo.createSpecialTrip(
              trip: extraTrip,
              participants: extraParticipants,
              actorMemberId: actorId,
              actorName: actorName,
            );
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _quickFuelPriceOverride = null;
        _useLivePriceOverride = false;
      });
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            _isSplitCars
                ? 'Viaje por separado guardado (${_extraCarDrafts.length + 1} coches)'
                : isNoTrip
                    ? 'Día guardado: hoy no fue nadie'
                    : (existingStandardTrip != null
                        ? 'Viaje actualizado correctamente'
                        : 'Viaje guardado correctamente'),
          ),
        ),
      );
    } on MonthClosedException {
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('El mes está cerrado y no permite modificar viajes.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar el viaje. Inténtalo de nuevo.'),
        ),
      );
    }
  }
}

class _TodayHeader extends StatelessWidget {
  const _TodayHeader({
    required this.groupName,
    required this.activeMember,
    required this.viewRole,
    required this.onOpenProfile,
    required this.onToggleRolePreview,
  });

  final String groupName;
  final Member? activeMember;
  final ActiveViewRole viewRole;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onToggleRolePreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDriverView = viewRole == ActiveViewRole.driver;
    final roleColor = isDriverView ? colorScheme.primary : colorScheme.tertiary;
    final memberColor = activeMember != null
        ? parseMemberColor(activeMember!.colorHex, colorScheme.primary)
        : colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                groupName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onToggleRolePreview,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: roleColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: roleColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDriverView
                            ? Icons.directions_car_rounded
                            : Icons.person_rounded,
                        size: 15,
                        color: roleColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isDriverView ? 'Vista Conductor' : 'Vista Pasajero',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: roleColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (activeMember != null) ...[
          const SizedBox(height: 6),
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('today_profile_chip'),
              borderRadius: BorderRadius.circular(999),
              onTap: onOpenProfile,
              child: Container(
                padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
                decoration: BoxDecoration(
                  color: memberColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: memberColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MemberAvatarBadge(
                      colorHex: activeMember!.colorHex,
                      avatarIcon: activeMember!.avatarIcon,
                      radius: 12,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        activeMember!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '· Mi perfil',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DateStepperBar extends StatelessWidget {
  const _DateStepperBar({
    required this.selectedDate,
    required this.isMonthClosed,
    required this.onStepDays,
    required this.onPickDate,
    required this.onAddSpecial,
  });

  final DateTime selectedDate;
  final bool isMonthClosed;
  final ValueChanged<int> onStepDays;
  final VoidCallback onPickDate;
  final VoidCallback onAddSpecial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: ext.surfaceCardColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ext.subtleBorderColor),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Día anterior',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onStepDays(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onPickDate,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              formatTodayStepperLabel(selectedDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Día siguiente',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onStepDays(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 46,
          child: FilledButton.tonal(
            onPressed: isMonthClosed ? null : onAddSpecial,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('+ Especial'),
          ),
        ),
      ],
    );
  }
}

class _ClosedMonthBanner extends StatelessWidget {
  const _ClosedMonthBanner({required this.yearMonth});

  final String yearMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = GasGroupThemeExtension.of(context);
    final monthName = CurrencyFormat.monthNameEs(yearMonth);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: ext.pendingColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ext.pendingColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: ext.pendingColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mes cerrado (solo lectura)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$monthName está cerrado y no permite guardar ni editar viajes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegSectionHeader extends StatelessWidget {
  const _LegSectionHeader({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _SpecialTripsSection extends StatelessWidget {
  const _SpecialTripsSection({
    required this.date,
    required this.specialTrips,
    required this.isMonthClosed,
    required this.onAdd,
    required this.onEdit,
  });

  final DateTime date;
  final List<Trip> specialTrips;
  final bool isMonthClosed;
  final VoidCallback onAdd;
  final ValueChanged<Trip> onEdit;

  @override
  Widget build(BuildContext context) {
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
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 18,
                  color: colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Viajes especiales hoy (${specialTrips.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: isMonthClosed ? null : onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Añadir'),
                ),
              ],
            ),
            if (specialTrips.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Sin viajes especiales en ${formatSpanishShortDate(date)}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < specialTrips.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onEdit(specialTrips[i]),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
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
                                      specialTrips[i].notes?.trim().isNotEmpty ==
                                              true
                                          ? specialTrips[i].notes!.trim()
                                          : 'Viaje especial',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${specialTrips[i].participants.length} pers. · ${specialTrips[i].distanceKm > 0 ? '${specialTrips[i].distanceKm.toStringAsFixed(1)} km' : 'Coste fijo'}',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                CurrencyFormat.euros(specialTrips[i].totalCost),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.primary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CarDraft {
  _CarDraft({
    this.existingTripId,
    required this.driverId,
    this.mode = TripMode.roundTrip,
    required this.memberIds,
  });

  String? existingTripId;
  String driverId;
  TripMode mode;
  Set<String> memberIds;
}

class _ExtraCarCard extends StatelessWidget {
  const _ExtraCarCard({
    required this.carNumber,
    required this.draft,
    required this.calculation,
    required this.selectableMembers,
    required this.membersById,
    required this.regularDriverId,
    required this.unavailableDriverIds,
    required this.enabled,
    required this.effectiveFuelPrice,
    required this.effectiveFuelSourceLabel,
    required this.consumptionProfile,
    required this.onSelectDriver,
    required this.onToggleMember,
    required this.onChangeMode,
    required this.onRemove,
  });

  final int carNumber;
  final _CarDraft draft;
  final TripCalculationResult calculation;
  final List<Member> selectableMembers;
  final Map<String, Member> membersById;
  final String regularDriverId;
  final Set<String> unavailableDriverIds;
  final bool enabled;
  final double effectiveFuelPrice;
  final String effectiveFuelSourceLabel;
  final ConsumptionProfile consumptionProfile;
  final ValueChanged<String> onSelectDriver;
  final ValueChanged<String> onToggleMember;
  final ValueChanged<TripMode> onChangeMode;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final driverName = membersById[draft.driverId]?.name ?? 'Conductor';
    final availableForDriver = selectableMembers
        .where((m) =>
            m.id == draft.driverId || !unavailableDriverIds.contains(m.id))
        .toList(growable: false);

    return Container(
      key: ValueKey('extra_car_card_$carNumber'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ext.subtleBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_filled_rounded,
                size: 18,
                color: colorScheme.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Coche $carNumber · Por separado',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('remove_extra_car_$carNumber'),
                tooltip: 'Quitar coche $carNumber',
                onPressed: enabled ? onRemove : null,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<TripMode>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            segments: const [
              ButtonSegment<TripMode>(
                value: TripMode.roundTrip,
                label: Text('Ida y vuelta', maxLines: 1),
              ),
              ButtonSegment<TripMode>(
                value: TripMode.outbound,
                label: Text('Solo ida', maxLines: 1),
              ),
              ButtonSegment<TripMode>(
                value: TripMode.returnOnly,
                label: Text('Solo vuelta', maxLines: 1),
              ),
            ],
            selected: {draft.mode},
            onSelectionChanged:
                enabled ? (s) => onChangeMode(s.first) : null,
          ),
          const SizedBox(height: 10),
          TripDriverSelector(
            key: ValueKey('extra_car_driver_$carNumber'),
            members: availableForDriver,
            regularDriverId: regularDriverId,
            selectedDriverId:
                draft.driverId == regularDriverId ? null : draft.driverId,
            enabled: enabled,
            onSelectDriver: onSelectDriver,
          ),
          const SizedBox(height: 10),
          MemberChipSelector(
            members: selectableMembers
                .where((m) =>
                    m.id == draft.driverId ||
                    !unavailableDriverIds.contains(m.id))
                .toList(growable: false),
            selectedIds: draft.memberIds,
            lockedMemberId: draft.driverId,
            enabled: enabled,
            onToggle: onToggleMember,
          ),
          const SizedBox(height: 10),
          TripCostPreviewBanner(
            calculation: calculation,
            membersById: membersById,
            driverId: draft.driverId,
            customDriverName: driverName,
            consumptionProfile: consumptionProfile,
            effectivePeopleCount: draft.memberIds.length,
            showBreakdown: false,
            subtitle:
                '${CurrencyFormat.pricePerLiter(effectiveFuelPrice)} · $effectiveFuelSourceLabel',
          ),
        ],
      ),
    );
  }
}
