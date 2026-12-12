import 'dart:math' as math;

import '../../core/utils/currency_format.dart';
import '../models/consumption_profile.dart';
import '../models/trip_models.dart';

export '../models/consumption_profile.dart' show ConsumptionBreakdown;

const Object _unset = Object();

/// Output of [TripCostCalculator.calculate], including per-member shares
/// rounded to 4 decimal places and leg assignments.
class TripCalculationResult {
  const TripCalculationResult({
    required this.totalCost,
    required this.effectiveDistanceKm,
    required this.sharesByMemberId,
    required this.participantLegs,
    required this.isValid,
    this.validationError,
    this.breakdown,
  });

  final double totalCost;
  final double effectiveDistanceKm;
  final Map<String, double> sharesByMemberId;
  final List<({String memberId, TripLeg leg, double shareAmount})>
      participantLegs;
  final bool isValid;
  final String? validationError;
  final ConsumptionBreakdown? breakdown;

  TripCalculationResult copyWith({
    double? totalCost,
    double? effectiveDistanceKm,
    Map<String, double>? sharesByMemberId,
    List<({String memberId, TripLeg leg, double shareAmount})>? participantLegs,
    bool? isValid,
    String? validationError,
    Object? breakdown = _unset,
  }) {
    return TripCalculationResult(
      totalCost: totalCost ?? this.totalCost,
      effectiveDistanceKm: effectiveDistanceKm ?? this.effectiveDistanceKm,
      sharesByMemberId: sharesByMemberId ?? this.sharesByMemberId,
      participantLegs: participantLegs ?? this.participantLegs,
      isValid: isValid ?? this.isValid,
      validationError: validationError ?? this.validationError,
      breakdown: identical(breakdown, _unset)
          ? this.breakdown
          : breakdown as ConsumptionBreakdown?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TripCalculationResult &&
            other.totalCost == totalCost &&
            other.effectiveDistanceKm == effectiveDistanceKm &&
            _mapEquals(other.sharesByMemberId, sharesByMemberId) &&
            _listEquals(other.participantLegs, participantLegs) &&
            other.isValid == isValid &&
            other.validationError == validationError &&
            other.breakdown == breakdown;
  }

  @override
  int get hashCode => Object.hash(
        totalCost,
        effectiveDistanceKm,
        Object.hashAll(
          sharesByMemberId.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        Object.hashAll(participantLegs),
        isValid,
        validationError,
        breakdown,
      );

  @override
  String toString() =>
      'TripCalculationResult(isValid: $isValid, totalCost: $totalCost, participants: ${participantLegs.length})';

  static bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || a[key] != b[key]) return false;
    }
    return true;
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Pure calculation engine for splitting standard, single-leg, asymmetric,
/// and custom carpool trips to 4-decimal precision.
abstract final class TripCostCalculator {
  static TripCalculationResult calculate({
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required TripMode mode,
    double? customDistanceKm,
    double? customTotalCost,
    required List<String> outboundMemberIds,
    required List<String> returnMemberIds,
    required String driverId,
    bool allowEmptyDay = false,
    ConsumptionProfile? profile,
    int? ridersCount,
  }) {
    final outboundIds = _dedupIds(outboundMemberIds);
    final returnIds = _dedupIds(returnMemberIds);

    if (allowEmptyDay && outboundIds.isEmpty && returnIds.isEmpty) {
      return const TripCalculationResult(
        totalCost: 0.0,
        effectiveDistanceKm: 0.0,
        sharesByMemberId: {},
        participantLegs: [],
        isValid: true,
      );
    }

    switch (mode) {
      case TripMode.roundTrip:
        return _calculateRoundTrip(
          baseDistanceKm: baseDistanceKm,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          outboundIds: outboundIds,
          returnIds: returnIds,
          profile: profile,
          ridersCount: ridersCount ?? {...outboundIds, ...returnIds}.length,
        );
      case TripMode.outbound:
        return _calculateFormulaSingleLeg(
          distanceKm: baseDistanceKm / 2.0,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          memberIds: outboundIds,
          leg: TripLeg.outbound,
          emptyMembersError: 'Selecciona al menos una persona para la ida.',
          profile: profile,
          ridersCount: ridersCount ?? outboundIds.length,
        );
      case TripMode.returnOnly:
        return _calculateFormulaSingleLeg(
          distanceKm: baseDistanceKm / 2.0,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          memberIds: returnIds,
          leg: TripLeg.returnOnly,
          emptyMembersError: 'Selecciona al menos una persona para la vuelta.',
          profile: profile,
          ridersCount: ridersCount ?? returnIds.length,
        );
      case TripMode.custom:
        return _calculateCustomTrip(
          baseDistanceKm: baseDistanceKm,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          customDistanceKm: customDistanceKm,
          customTotalCost: customTotalCost,
          memberIds: outboundIds,
          profile: profile,
          ridersCount: ridersCount ?? outboundIds.length,
        );
    }
  }

  static TripCalculationResult _calculateRoundTrip({
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required List<String> outboundIds,
    required List<String> returnIds,
    required ConsumptionProfile? profile,
    required int ridersCount,
  }) {
    final formulaError = _validateFormulaInputs(
      distanceKm: baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );
    if (formulaError != null) return _invalid(formulaError);

    if (outboundIds.isEmpty) {
      return _invalid('Selecciona al menos una persona en el trayecto de ida.');
    }
    if (returnIds.isEmpty) {
      return _invalid(
        'Selecciona al menos una persona en el trayecto de vuelta.',
      );
    }

    final computed = _computeFormulaWithProfile(
      distanceKm: baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
      legs: 2,
      ridersCount: ridersCount,
      profile: profile,
    );
    final totalCost = computed.totalCost;

    final halfCost = totalCost / 2.0;
    final outboundRaw = halfCost / outboundIds.length;
    final returnRaw = halfCost / returnIds.length;

    final outboundSet = outboundIds.toSet();
    final returnSet = returnIds.toSet();
    final orderedIds = <String>[
      ...outboundIds,
      ...returnIds.where((id) => !outboundSet.contains(id)),
    ];

    final sharesByMemberId = <String, double>{};
    final participantLegs =
        <({String memberId, TripLeg leg, double shareAmount})>[];

    for (final memberId in orderedIds) {
      final inOut = outboundSet.contains(memberId);
      final inRet = returnSet.contains(memberId);

      final TripLeg leg;
      final double share;
      if (inOut && inRet) {
        leg = TripLeg.both;
        share = CurrencyFormat.round4(outboundRaw + returnRaw);
      } else if (inOut) {
        leg = TripLeg.outbound;
        share = CurrencyFormat.round4(outboundRaw);
      } else {
        leg = TripLeg.returnOnly;
        share = CurrencyFormat.round4(returnRaw);
      }

      sharesByMemberId[memberId] = share;
      participantLegs.add((memberId: memberId, leg: leg, shareAmount: share));
    }

    return TripCalculationResult(
      totalCost: totalCost,
      effectiveDistanceKm: baseDistanceKm,
      sharesByMemberId: Map.unmodifiable(sharesByMemberId),
      participantLegs: List.unmodifiable(participantLegs),
      isValid: true,
      breakdown: computed.breakdown,
    );
  }

  static TripCalculationResult _calculateFormulaSingleLeg({
    required double distanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required List<String> memberIds,
    required TripLeg leg,
    required String emptyMembersError,
    required ConsumptionProfile? profile,
    required int ridersCount,
  }) {
    final formulaError = _validateFormulaInputs(
      distanceKm: distanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );
    if (formulaError != null) return _invalid(formulaError);
    if (memberIds.isEmpty) return _invalid(emptyMembersError);

    final computed = _computeFormulaWithProfile(
      distanceKm: distanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
      legs: 1,
      ridersCount: ridersCount,
      profile: profile,
    );

    return _buildEqualSplitResult(
      totalCost: computed.totalCost,
      effectiveDistanceKm: distanceKm,
      memberIds: memberIds,
      leg: leg,
      breakdown: computed.breakdown,
    );
  }

  static TripCalculationResult _calculateCustomTrip({
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required double? customDistanceKm,
    required double? customTotalCost,
    required List<String> memberIds,
    required ConsumptionProfile? profile,
    required int ridersCount,
  }) {
    if (memberIds.isEmpty) {
      return _invalid('Selecciona al menos una persona para el viaje.');
    }

    if (customTotalCost != null) {
      if (!customTotalCost.isFinite || customTotalCost < 0) {
        return _invalid('El importe personalizado no puede ser negativo.');
      }
      if (customDistanceKm != null &&
          (!customDistanceKm.isFinite || customDistanceKm < 0)) {
        return _invalid('La distancia personalizada no puede ser negativa.');
      }
      final effectiveDistance = customDistanceKm ?? 0.0;
      return _buildEqualSplitResult(
        totalCost: CurrencyFormat.round4(customTotalCost),
        effectiveDistanceKm: effectiveDistance,
        memberIds: memberIds,
        leg: TripLeg.both,
      );
    }

    final effectiveDistance = customDistanceKm ?? baseDistanceKm;
    final formulaError = _validateFormulaInputs(
      distanceKm: effectiveDistance,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );
    if (formulaError != null) return _invalid(formulaError);

    final computed = _computeFormulaWithProfile(
      distanceKm: effectiveDistance,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
      legs: 0,
      ridersCount: ridersCount,
      profile: profile,
    );

    return _buildEqualSplitResult(
      totalCost: computed.totalCost,
      effectiveDistanceKm: effectiveDistance,
      memberIds: memberIds,
      leg: TripLeg.both,
      breakdown: computed.breakdown,
    );
  }

  static TripCalculationResult _buildEqualSplitResult({
    required double totalCost,
    required double effectiveDistanceKm,
    required List<String> memberIds,
    required TripLeg leg,
    ConsumptionBreakdown? breakdown,
  }) {
    final share = CurrencyFormat.round4(totalCost / memberIds.length);
    final sharesByMemberId = <String, double>{};
    final participantLegs =
        <({String memberId, TripLeg leg, double shareAmount})>[];

    for (final memberId in memberIds) {
      sharesByMemberId[memberId] = share;
      participantLegs.add((memberId: memberId, leg: leg, shareAmount: share));
    }

    return TripCalculationResult(
      totalCost: totalCost,
      effectiveDistanceKm: effectiveDistanceKm,
      sharesByMemberId: Map.unmodifiable(sharesByMemberId),
      participantLegs: List.unmodifiable(participantLegs),
      isValid: true,
      breakdown: breakdown,
    );
  }

  static ({double totalCost, ConsumptionBreakdown? breakdown})
      _computeFormulaWithProfile({
    required double distanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required int legs,
    required int ridersCount,
    required ConsumptionProfile? profile,
  }) {
    if (profile == null) {
      return (
        totalCost: _computeFormulaCost(
          distanceKm: distanceKm,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
        ),
        breakdown: null,
      );
    }

    final people = profile.scaleWithRiders
        ? math.max(1, ridersCount)
        : math.max(1, profile.basePeople);
    final loadKg =
        people.toDouble() * math.max<double>(0.0, profile.personWeightKg) +
            people.toDouble() * math.max<double>(0.0, profile.backpackKg);
    final loadPercent = profile.loadEnabled
        ? math.max<double>(
              0.0,
              loadKg - math.max<double>(0.0, profile.referenceWeightKg),
            ) /
            100.0 *
            math.max<double>(0.0, profile.percentPer100Kg)
        : 0.0;
    final acPercent = profile.airConditioningEnabled
        ? math.max(0.0, profile.airConditioningPercent)
        : 0.0;
    final headlightsPercent = profile.headlightsEnabled
        ? math.max(0.0, profile.headlightsPercent)
        : 0.0;
    final windowsPercent = profile.windowsDownEnabled
        ? math.max(0.0, profile.windowsDownPercent)
        : 0.0;
    final extraPercentTotal =
        loadPercent + acPercent + headlightsPercent + windowsPercent;
    final factor = 1.0 + extraPercentTotal / 100.0;

    final baseLiters = (distanceKm / 100.0) * consumptionLPer100Km;
    final trafficLiters = (profile.trafficEnabled && legs > 0)
        ? legs *
            (math.max(0.0, profile.trafficMinutesPerLeg) /
                60.0 *
                math.max(0.0, profile.idleLitersPerHour))
        : 0.0;
    final totalLiters = baseLiters * factor + trafficLiters;
    final effectiveLPer100Km =
        distanceKm > 0 ? (totalLiters / distanceKm) * 100.0 : 0.0;

    return (
      totalCost: CurrencyFormat.round4(totalLiters * fuelPricePerL),
      breakdown: ConsumptionBreakdown(
        baseLiters: baseLiters,
        loadPercent: loadPercent,
        acPercent: acPercent,
        headlightsPercent: headlightsPercent,
        windowsPercent: windowsPercent,
        trafficLiters: trafficLiters,
        totalLiters: totalLiters,
        effectiveLPer100Km: effectiveLPer100Km,
        loadKg: loadKg,
        extraPercentTotal: extraPercentTotal,
      ),
    );
  }

  static String? _validateFormulaInputs({
    required double distanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
  }) {
    if (!distanceKm.isFinite || distanceKm <= 0) {
      return 'La distancia debe ser mayor que 0 km.';
    }
    if (!consumptionLPer100Km.isFinite || consumptionLPer100Km <= 0) {
      return 'El consumo debe ser mayor que 0 L/100 km.';
    }
    if (!fuelPricePerL.isFinite || fuelPricePerL < 0) {
      return 'El precio del combustible no es válido.';
    }
    return null;
  }

  static double _computeFormulaCost({
    required double distanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
  }) {
    return CurrencyFormat.round4(
      (distanceKm / 100.0) * consumptionLPer100Km * fuelPricePerL,
    );
  }

  static List<String> _dedupIds(List<String> ids) {
    final seen = <String>{};
    final result = <String>[];
    for (final rawId in ids) {
      final id = rawId.trim();
      if (id.isEmpty) continue;
      if (seen.add(id)) {
        result.add(id);
      }
    }
    return result;
  }

  static TripCalculationResult _invalid(String message) {
    return TripCalculationResult(
      totalCost: 0.0,
      effectiveDistanceKm: 0.0,
      sharesByMemberId: const {},
      participantLegs: const [],
      isValid: false,
      validationError: message,
    );
  }
}
