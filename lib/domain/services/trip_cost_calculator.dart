import '../../core/utils/currency_format.dart';
import '../models/trip_models.dart';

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
  });

  final double totalCost;
  final double effectiveDistanceKm;
  final Map<String, double> sharesByMemberId;
  final List<({String memberId, TripLeg leg, double shareAmount})>
      participantLegs;
  final bool isValid;
  final String? validationError;

  TripCalculationResult copyWith({
    double? totalCost,
    double? effectiveDistanceKm,
    Map<String, double>? sharesByMemberId,
    List<({String memberId, TripLeg leg, double shareAmount})>? participantLegs,
    bool? isValid,
    String? validationError,
  }) {
    return TripCalculationResult(
      totalCost: totalCost ?? this.totalCost,
      effectiveDistanceKm: effectiveDistanceKm ?? this.effectiveDistanceKm,
      sharesByMemberId: sharesByMemberId ?? this.sharesByMemberId,
      participantLegs: participantLegs ?? this.participantLegs,
      isValid: isValid ?? this.isValid,
      validationError: validationError ?? this.validationError,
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
            other.validationError == validationError;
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
        );
      case TripMode.outbound:
        return _calculateFormulaSingleLeg(
          distanceKm: baseDistanceKm / 2.0,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          memberIds: outboundIds,
          leg: TripLeg.outbound,
          emptyMembersError: 'Selecciona al menos una persona para la ida.',
        );
      case TripMode.returnOnly:
        return _calculateFormulaSingleLeg(
          distanceKm: baseDistanceKm / 2.0,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          memberIds: returnIds,
          leg: TripLeg.returnOnly,
          emptyMembersError: 'Selecciona al menos una persona para la vuelta.',
        );
      case TripMode.custom:
        return _calculateCustomTrip(
          baseDistanceKm: baseDistanceKm,
          consumptionLPer100Km: consumptionLPer100Km,
          fuelPricePerL: fuelPricePerL,
          customDistanceKm: customDistanceKm,
          customTotalCost: customTotalCost,
          memberIds: outboundIds,
        );
    }
  }

  static TripCalculationResult _calculateRoundTrip({
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required List<String> outboundIds,
    required List<String> returnIds,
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

    final totalCost = _computeFormulaCost(
      distanceKm: baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );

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
    );
  }

  static TripCalculationResult _calculateFormulaSingleLeg({
    required double distanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required List<String> memberIds,
    required TripLeg leg,
    required String emptyMembersError,
  }) {
    final formulaError = _validateFormulaInputs(
      distanceKm: distanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );
    if (formulaError != null) return _invalid(formulaError);
    if (memberIds.isEmpty) return _invalid(emptyMembersError);

    final totalCost = _computeFormulaCost(
      distanceKm: distanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );

    return _buildEqualSplitResult(
      totalCost: totalCost,
      effectiveDistanceKm: distanceKm,
      memberIds: memberIds,
      leg: leg,
    );
  }

  static TripCalculationResult _calculateCustomTrip({
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required double fuelPricePerL,
    required double? customDistanceKm,
    required double? customTotalCost,
    required List<String> memberIds,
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

    final totalCost = _computeFormulaCost(
      distanceKm: effectiveDistance,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelPricePerL: fuelPricePerL,
    );

    return _buildEqualSplitResult(
      totalCost: totalCost,
      effectiveDistanceKm: effectiveDistance,
      memberIds: memberIds,
      leg: TripLeg.both,
    );
  }

  static TripCalculationResult _buildEqualSplitResult({
    required double totalCost,
    required double effectiveDistanceKm,
    required List<String> memberIds,
    required TripLeg leg,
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
