import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/group_models.dart';

void main() {
  group('ConsumptionProfile', () {
    test('defaults match recommended realistic parameters', () {
      const profile = ConsumptionProfile.defaults;

      expect(profile.loadEnabled, isTrue);
      expect(profile.basePeople, equals(4));
      expect(profile.personWeightKg, equals(75));
      expect(profile.backpackKg, equals(6));
      expect(profile.referenceWeightKg, equals(75));
      expect(profile.percentPer100Kg, equals(2.0));
      expect(profile.scaleWithRiders, isFalse);
      expect(profile.airConditioningEnabled, isTrue);
      expect(profile.airConditioningPercent, equals(10.0));
      expect(profile.headlightsEnabled, isTrue);
      expect(profile.headlightsPercent, equals(1.0));
      expect(profile.windowsDownEnabled, isTrue);
      expect(profile.windowsDownPercent, equals(3.0));
      expect(profile.trafficEnabled, isTrue);
      expect(profile.trafficMinutesPerLeg, equals(7.5));
      expect(profile.idleLitersPerHour, equals(1.0));
      expect(profile, equals(const ConsumptionProfile()));
    });

    test('round-trips snake_case JSON with non-default and zero values', () {
      const custom = ConsumptionProfile(
        loadEnabled: false,
        basePeople: 2,
        personWeightKg: 68.5,
        backpackKg: 0.0,
        referenceWeightKg: 80.0,
        percentPer100Kg: 2.5,
        scaleWithRiders: true,
        airConditioningEnabled: false,
        airConditioningPercent: 12.5,
        headlightsEnabled: false,
        headlightsPercent: 0.0,
        windowsDownEnabled: false,
        windowsDownPercent: 4.5,
        trafficEnabled: false,
        trafficMinutesPerLeg: 0.0,
        idleLitersPerHour: 0.8,
      );

      final json = custom.toJson();
      expect(json, {
        'load_enabled': false,
        'base_people': 2,
        'person_weight_kg': 68.5,
        'backpack_kg': 0.0,
        'reference_weight_kg': 80.0,
        'percent_per_100kg': 2.5,
        'scale_with_riders': true,
        'air_conditioning_enabled': false,
        'air_conditioning_percent': 12.5,
        'headlights_enabled': false,
        'headlights_percent': 0.0,
        'windows_down_enabled': false,
        'windows_down_percent': 4.5,
        'traffic_enabled': false,
        'traffic_minutes_per_leg': 0.0,
        'idle_liters_per_hour': 0.8,
      });

      final parsed = ConsumptionProfile.fromJson(json);
      expect(parsed, equals(custom));
      expect(parsed.hashCode, equals(custom.hashCode));
    });

    test('falls back to defaults for missing, null, or invalid JSON values and ignores unknown keys', () {
      expect(
        ConsumptionProfile.fromJson(const <String, dynamic>{}),
        equals(ConsumptionProfile.defaults),
      );

      final partial = ConsumptionProfile.fromJson({
        'air_conditioning_enabled': false,
        'traffic_minutes_per_leg': 15.0,
        'base_people': 0, // invalid (< 1) -> fallback to default 4
        'person_weight_kg': -5, // invalid (< 0) -> fallback to default 75
        'headlights_percent': null,
        'future_unknown_field': 'ignored',
      });

      expect(partial.airConditioningEnabled, isFalse);
      expect(partial.trafficMinutesPerLeg, equals(15.0));
      expect(partial.basePeople, equals(4));
      expect(partial.personWeightKg, equals(75));
      expect(partial.headlightsPercent, equals(1.0));
      expect(partial.loadEnabled, isTrue);
    });

    test('copyWith, equality, and hashCode handle changes consistently', () {
      const a = ConsumptionProfile.defaults;
      final b = a.copyWith(airConditioningEnabled: false);
      final c = b.copyWith(airConditioningEnabled: true);

      expect(b, isNot(equals(a)));
      expect(c, equals(a));
      expect(c.hashCode, equals(a.hashCode));
    });
  });

  group('GroupConfig consumption_profile serialization', () {
    test('handles null, embedded map, and sentinel copyWith clearing', () {
      final legacyGroup = GroupConfig.fromJson({
        'id': 'g-1',
        'invite_code': 'GAS-100',
        'name': 'GasGroup UAH',
        'base_distance_km': 24.0,
        'consumption_l_per_100km': 6.5,
        'fuel_type': 'gasolina95',
      });
      expect(legacyGroup.consumptionProfile, isNull);
      expect(
        legacyGroup.effectiveConsumptionProfile,
        equals(ConsumptionProfile.defaults),
      );

      final customProfile = ConsumptionProfile.defaults.copyWith(
        airConditioningEnabled: false,
        trafficMinutesPerLeg: 9.0,
      );
      final updated = legacyGroup.copyWith(consumptionProfile: customProfile);
      expect(updated.consumptionProfile, equals(customProfile));
      expect(updated.effectiveConsumptionProfile, equals(customProfile));
      expect(updated, isNot(equals(legacyGroup)));

      final roundTripped = GroupConfig.fromJson(updated.toJson());
      expect(roundTripped, equals(updated));
      expect(roundTripped.hashCode, equals(updated.hashCode));

      final cleared = updated.copyWith(consumptionProfile: null);
      expect(cleared.consumptionProfile, isNull);
      expect(cleared, equals(legacyGroup));
    });
  });
}
