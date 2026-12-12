/// Realistic fuel consumption adjustments applied on top of a car's base
/// homologated L/100 km rating (passengers + backpacks, A/C, headlights,
/// open windows, and traffic idling per leg).
class ConsumptionProfile {
  const ConsumptionProfile({
    this.loadEnabled = true,
    this.basePeople = 4,
    this.personWeightKg = 75.0,
    this.backpackKg = 6.0,
    this.referenceWeightKg = 75.0,
    this.percentPer100Kg = 2.0,
    this.scaleWithRiders = false,
    this.airConditioningEnabled = true,
    this.airConditioningPercent = 10.0,
    this.headlightsEnabled = true,
    this.headlightsPercent = 1.0,
    this.windowsDownEnabled = true,
    this.windowsDownPercent = 3.0,
    this.trafficEnabled = true,
    this.trafficMinutesPerLeg = 7.5,
    this.idleLitersPerHour = 1.0,
  });

  /// Default realistic profile: all factors enabled with recommended values.
  static const ConsumptionProfile defaults = ConsumptionProfile();

  final bool loadEnabled;
  final int basePeople;
  final double personWeightKg;
  final double backpackKg;
  final double referenceWeightKg;
  final double percentPer100Kg;
  final bool scaleWithRiders;

  final bool airConditioningEnabled;
  final double airConditioningPercent;

  final bool headlightsEnabled;
  final double headlightsPercent;

  final bool windowsDownEnabled;
  final double windowsDownPercent;

  final bool trafficEnabled;
  final double trafficMinutesPerLeg;
  final double idleLitersPerHour;

  factory ConsumptionProfile.fromJson(Map<String, dynamic> json) {
    return ConsumptionProfile(
      loadEnabled: _parseBool(json['load_enabled'], defaults.loadEnabled),
      basePeople: _parseIntMin(
        json['base_people'],
        defaults.basePeople,
        min: 1,
      ),
      personWeightKg: _parseNonNegDouble(
        json['person_weight_kg'],
        defaults.personWeightKg,
      ),
      backpackKg: _parseNonNegDouble(
        json['backpack_kg'],
        defaults.backpackKg,
      ),
      referenceWeightKg: _parseNonNegDouble(
        json['reference_weight_kg'],
        defaults.referenceWeightKg,
      ),
      percentPer100Kg: _parseNonNegDouble(
        json['percent_per_100kg'] ?? json['percent_per_100_kg'],
        defaults.percentPer100Kg,
      ),
      scaleWithRiders: _parseBool(
        json['scale_with_riders'],
        defaults.scaleWithRiders,
      ),
      airConditioningEnabled: _parseBool(
        json['air_conditioning_enabled'],
        defaults.airConditioningEnabled,
      ),
      airConditioningPercent: _parseNonNegDouble(
        json['air_conditioning_percent'],
        defaults.airConditioningPercent,
      ),
      headlightsEnabled: _parseBool(
        json['headlights_enabled'],
        defaults.headlightsEnabled,
      ),
      headlightsPercent: _parseNonNegDouble(
        json['headlights_percent'],
        defaults.headlightsPercent,
      ),
      windowsDownEnabled: _parseBool(
        json['windows_down_enabled'],
        defaults.windowsDownEnabled,
      ),
      windowsDownPercent: _parseNonNegDouble(
        json['windows_down_percent'],
        defaults.windowsDownPercent,
      ),
      trafficEnabled: _parseBool(
        json['traffic_enabled'],
        defaults.trafficEnabled,
      ),
      trafficMinutesPerLeg: _parseNonNegDouble(
        json['traffic_minutes_per_leg'],
        defaults.trafficMinutesPerLeg,
      ),
      idleLitersPerHour: _parseNonNegDouble(
        json['idle_liters_per_hour'],
        defaults.idleLitersPerHour,
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'load_enabled': loadEnabled,
      'base_people': basePeople,
      'person_weight_kg': personWeightKg,
      'backpack_kg': backpackKg,
      'reference_weight_kg': referenceWeightKg,
      'percent_per_100kg': percentPer100Kg,
      'scale_with_riders': scaleWithRiders,
      'air_conditioning_enabled': airConditioningEnabled,
      'air_conditioning_percent': airConditioningPercent,
      'headlights_enabled': headlightsEnabled,
      'headlights_percent': headlightsPercent,
      'windows_down_enabled': windowsDownEnabled,
      'windows_down_percent': windowsDownPercent,
      'traffic_enabled': trafficEnabled,
      'traffic_minutes_per_leg': trafficMinutesPerLeg,
      'idle_liters_per_hour': idleLitersPerHour,
    };
  }

  ConsumptionProfile copyWith({
    bool? loadEnabled,
    int? basePeople,
    double? personWeightKg,
    double? backpackKg,
    double? referenceWeightKg,
    double? percentPer100Kg,
    bool? scaleWithRiders,
    bool? airConditioningEnabled,
    double? airConditioningPercent,
    bool? headlightsEnabled,
    double? headlightsPercent,
    bool? windowsDownEnabled,
    double? windowsDownPercent,
    bool? trafficEnabled,
    double? trafficMinutesPerLeg,
    double? idleLitersPerHour,
  }) {
    return ConsumptionProfile(
      loadEnabled: loadEnabled ?? this.loadEnabled,
      basePeople: basePeople ?? this.basePeople,
      personWeightKg: personWeightKg ?? this.personWeightKg,
      backpackKg: backpackKg ?? this.backpackKg,
      referenceWeightKg: referenceWeightKg ?? this.referenceWeightKg,
      percentPer100Kg: percentPer100Kg ?? this.percentPer100Kg,
      scaleWithRiders: scaleWithRiders ?? this.scaleWithRiders,
      airConditioningEnabled:
          airConditioningEnabled ?? this.airConditioningEnabled,
      airConditioningPercent:
          airConditioningPercent ?? this.airConditioningPercent,
      headlightsEnabled: headlightsEnabled ?? this.headlightsEnabled,
      headlightsPercent: headlightsPercent ?? this.headlightsPercent,
      windowsDownEnabled: windowsDownEnabled ?? this.windowsDownEnabled,
      windowsDownPercent: windowsDownPercent ?? this.windowsDownPercent,
      trafficEnabled: trafficEnabled ?? this.trafficEnabled,
      trafficMinutesPerLeg: trafficMinutesPerLeg ?? this.trafficMinutesPerLeg,
      idleLitersPerHour: idleLitersPerHour ?? this.idleLitersPerHour,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ConsumptionProfile &&
            other.loadEnabled == loadEnabled &&
            other.basePeople == basePeople &&
            other.personWeightKg == personWeightKg &&
            other.backpackKg == backpackKg &&
            other.referenceWeightKg == referenceWeightKg &&
            other.percentPer100Kg == percentPer100Kg &&
            other.scaleWithRiders == scaleWithRiders &&
            other.airConditioningEnabled == airConditioningEnabled &&
            other.airConditioningPercent == airConditioningPercent &&
            other.headlightsEnabled == headlightsEnabled &&
            other.headlightsPercent == headlightsPercent &&
            other.windowsDownEnabled == windowsDownEnabled &&
            other.windowsDownPercent == windowsDownPercent &&
            other.trafficEnabled == trafficEnabled &&
            other.trafficMinutesPerLeg == trafficMinutesPerLeg &&
            other.idleLitersPerHour == idleLitersPerHour;
  }

  @override
  int get hashCode => Object.hash(
        loadEnabled,
        basePeople,
        personWeightKg,
        backpackKg,
        referenceWeightKg,
        percentPer100Kg,
        scaleWithRiders,
        airConditioningEnabled,
        airConditioningPercent,
        headlightsEnabled,
        headlightsPercent,
        windowsDownEnabled,
        windowsDownPercent,
        trafficEnabled,
        trafficMinutesPerLeg,
        idleLitersPerHour,
      );

  @override
  String toString() =>
      'ConsumptionProfile(loadEnabled: $loadEnabled, basePeople: $basePeople, '
      'scaleWithRiders: $scaleWithRiders, ac: $airConditioningEnabled, '
      'headlights: $headlightsEnabled, windows: $windowsDownEnabled, '
      'traffic: $trafficEnabled)';

  static bool _parseBool(Object? raw, bool fallback) {
    if (raw is bool) return raw;
    return fallback;
  }

  static int _parseIntMin(Object? raw, int fallback, {required int min}) {
    final int? parsed;
    if (raw is int) {
      parsed = raw;
    } else if (raw is num && raw.isFinite) {
      parsed = raw.toInt();
    } else if (raw is String) {
      parsed = int.tryParse(raw.trim()) ?? double.tryParse(raw.trim())?.toInt();
    } else {
      parsed = null;
    }
    if (parsed == null || parsed < min) return fallback;
    return parsed;
  }

  static double _parseNonNegDouble(Object? raw, double fallback) {
    final double? parsed;
    if (raw is num) {
      parsed = raw.toDouble();
    } else if (raw is String) {
      parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
    } else {
      parsed = null;
    }
    if (parsed == null || !parsed.isFinite || parsed < 0) return fallback;
    return parsed;
  }
}

/// Detailed fuel breakdown returned alongside [TripCalculationResult] when
/// a [ConsumptionProfile] is applied.
class ConsumptionBreakdown {
  const ConsumptionBreakdown({
    required this.baseLiters,
    required this.loadPercent,
    required this.acPercent,
    required this.headlightsPercent,
    required this.windowsPercent,
    required this.trafficLiters,
    required this.totalLiters,
    required this.effectiveLPer100Km,
    required this.loadKg,
    required this.extraPercentTotal,
  });

  final double baseLiters;
  final double loadPercent;
  final double acPercent;
  final double headlightsPercent;
  final double windowsPercent;
  final double trafficLiters;
  final double totalLiters;
  final double effectiveLPer100Km;
  final double loadKg;
  final double extraPercentTotal;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ConsumptionBreakdown &&
            other.baseLiters == baseLiters &&
            other.loadPercent == loadPercent &&
            other.acPercent == acPercent &&
            other.headlightsPercent == headlightsPercent &&
            other.windowsPercent == windowsPercent &&
            other.trafficLiters == trafficLiters &&
            other.totalLiters == totalLiters &&
            other.effectiveLPer100Km == effectiveLPer100Km &&
            other.loadKg == loadKg &&
            other.extraPercentTotal == extraPercentTotal;
  }

  @override
  int get hashCode => Object.hash(
        baseLiters,
        loadPercent,
        acPercent,
        headlightsPercent,
        windowsPercent,
        trafficLiters,
        totalLiters,
        effectiveLPer100Km,
        loadKg,
        extraPercentTotal,
      );

  @override
  String toString() =>
      'ConsumptionBreakdown(baseLiters: $baseLiters, totalLiters: $totalLiters, '
      'effectiveLPer100Km: $effectiveLPer100Km)';
}
