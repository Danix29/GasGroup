import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/domain/services/trip_cost_calculator.dart';

void main() {
  group('TripCostCalculator', () {
    const driverId = 'driver-1';
    const anaId = 'friend-ana';
    const hugoId = 'friend-hugo';
    const leoId = 'friend-leo';

    test('calculates standard round-trip with 4 equal riders at 4 decimals', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId, leoId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.validationError, isNull);
      expect(result.effectiveDistanceKm, equals(24.0));
      expect(result.totalCost, equals(2.3400));
      expect(result.sharesByMemberId, {
        driverId: 0.5850,
        anaId: 0.5850,
        hugoId: 0.5850,
        leoId: 0.5850,
      });
      expect(result.participantLegs, [
        (memberId: driverId, leg: TripLeg.both, shareAmount: 0.5850),
        (memberId: anaId, leg: TripLeg.both, shareAmount: 0.5850),
        (memberId: hugoId, leg: TripLeg.both, shareAmount: 0.5850),
        (memberId: leoId, leg: TripLeg.both, shareAmount: 0.5850),
      ]);
    });

    test('handles solo driver without NaN or friend debt', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.totalCost, equals(2.3400));
      expect(result.totalCost.isNaN, isFalse);
      expect(result.sharesByMemberId, {driverId: 2.3400});
      expect(result.participantLegs, [
        (memberId: driverId, leg: TripLeg.both, shareAmount: 2.3400),
      ]);
    });

    test('splits asymmetric round-trip legs (4 outbound, 3 return)', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.totalCost, equals(2.3400));
      expect(result.sharesByMemberId, {
        driverId: 0.6825,
        anaId: 0.6825,
        hugoId: 0.6825,
        leoId: 0.2925,
      });
      expect(result.participantLegs, [
        (memberId: driverId, leg: TripLeg.both, shareAmount: 0.6825),
        (memberId: anaId, leg: TripLeg.both, shareAmount: 0.6825),
        (memberId: hugoId, leg: TripLeg.both, shareAmount: 0.6825),
        (memberId: leoId, leg: TripLeg.outbound, shareAmount: 0.2925),
      ]);
    });

    test('handles return-only participant in asymmetric round-trip', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: [driverId, leoId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.sharesByMemberId, {
        driverId: 1.1700,
        anaId: 0.5850,
        leoId: 0.5850,
      });
      expect(result.participantLegs, [
        (memberId: driverId, leg: TripLeg.both, shareAmount: 1.1700),
        (memberId: anaId, leg: TripLeg.outbound, shareAmount: 0.5850),
        (memberId: leoId, leg: TripLeg.returnOnly, shareAmount: 0.5850),
      ]);
    });

    test('deduplicates repeated member IDs per leg', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, anaId],
        returnMemberIds: [driverId, driverId, anaId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.sharesByMemberId, {
        driverId: 1.1700,
        anaId: 1.1700,
      });
    });

    test('rejects roundTrip when returnMemberIds is empty', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: const [],
        driverId: driverId,
      );

      expect(result.isValid, isFalse);
      expect(result.validationError, isNotNull);
      expect(result.validationError, isNotEmpty);
      expect(result.sharesByMemberId, isEmpty);
      expect(result.participantLegs, isEmpty);
    });

    test('rejects roundTrip when outboundMemberIds is empty', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: const [],
        returnMemberIds: [driverId],
        driverId: driverId,
      );

      expect(result.isValid, isFalse);
      expect(result.validationError, isNotNull);
    });

    test('TripMode.outbound uses 50% distance and ignores returnMemberIds', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.outbound,
        outboundMemberIds: [driverId, anaId, hugoId],
        returnMemberIds: const [],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.effectiveDistanceKm, equals(12.0));
      expect(result.totalCost, equals(1.1700));
      expect(result.sharesByMemberId, {
        driverId: 0.3900,
        anaId: 0.3900,
        hugoId: 0.3900,
      });
      expect(
        result.participantLegs.every((e) => e.leg == TripLeg.outbound),
        isTrue,
      );
    });

    test('TripMode.returnOnly uses 50% distance and ignores outboundMemberIds', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.returnOnly,
        outboundMemberIds: const [],
        returnMemberIds: [driverId, leoId],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.effectiveDistanceKm, equals(12.0));
      expect(result.totalCost, equals(1.1700));
      expect(result.sharesByMemberId, {
        driverId: 0.5850,
        leoId: 0.5850,
      });
      expect(
        result.participantLegs.every((e) => e.leg == TripLeg.returnOnly),
        isTrue,
      );
    });

    test('TripMode.custom honors customTotalCost directly', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.custom,
        customDistanceKm: 35.0,
        customTotalCost: 6.0,
        outboundMemberIds: [driverId, anaId, hugoId],
        returnMemberIds: const [],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.effectiveDistanceKm, equals(35.0));
      expect(result.totalCost, equals(6.0));
      expect(result.sharesByMemberId, {
        driverId: 2.0,
        anaId: 2.0,
        hugoId: 2.0,
      });
      expect(
        result.participantLegs.every((e) => e.leg == TripLeg.both),
        isTrue,
      );
    });

    test('TripMode.custom with customDistanceKm computes formula cost', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.custom,
        customDistanceKm: 10.0,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: const [],
        driverId: driverId,
      );

      expect(result.isValid, isTrue);
      expect(result.effectiveDistanceKm, equals(10.0));
      expect(result.totalCost, equals(0.9750));
      expect(result.sharesByMemberId, {
        driverId: 0.4875,
        anaId: 0.4875,
      });
    });

    test('rejects invalid distance, consumption, or negative price', () {
      final zeroDistance = TripCostCalculator.calculate(
        baseDistanceKm: 0.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
      );
      expect(zeroDistance.isValid, isFalse);
      expect(zeroDistance.validationError, isNotNull);

      final negativePrice = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: -1.0,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
      );
      expect(negativePrice.isValid, isFalse);
      expect(negativePrice.validationError, isNotNull);
    });

    test('allowEmptyDay: true allows 0 participants with 0.0 cost while still rejecting asymmetric single-empty roundTrip legs', () {
      final noRiders = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: const [],
        returnMemberIds: const [],
        driverId: driverId,
        allowEmptyDay: true,
      );
      expect(noRiders.isValid, isTrue);
      expect(noRiders.totalCost, equals(0.0));
      expect(noRiders.effectiveDistanceKm, equals(0.0));
      expect(noRiders.sharesByMemberId, isEmpty);
      expect(noRiders.participantLegs, isEmpty);

      final asymmetricEmpty = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.50,
        mode: TripMode.roundTrip,
        outboundMemberIds: const [driverId],
        returnMemberIds: const [],
        driverId: driverId,
        allowEmptyDay: true,
      );
      expect(asymmetricEmpty.isValid, isFalse);
      expect(asymmetricEmpty.validationError, isNotNull);
    });
  });

  group('TripCostCalculator with ConsumptionProfile', () {
    const driverId = 'driver-1';
    const anaId = 'friend-ana';
    const hugoId = 'friend-hugo';
    const leoId = 'friend-leo';

    test('computes exact default realistic round-trip formula (24 km, 6.5 L/100km, 1.395 €/L)', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId, leoId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults,
        ridersCount: 4,
      );

      expect(result.isValid, isTrue);
      expect(result.totalCost, equals(2.9380));
      expect(result.breakdown, isNotNull);
      final b = result.breakdown!;
      expect(b.baseLiters, closeTo(1.56, 1e-6));
      expect(b.loadKg, equals(324.0));
      expect(b.loadPercent, closeTo(4.98, 1e-6));
      expect(b.acPercent, equals(10.0));
      expect(b.headlightsPercent, equals(1.0));
      expect(b.windowsPercent, equals(3.0));
      expect(b.extraPercentTotal, closeTo(18.98, 1e-6));
      expect(b.trafficLiters, closeTo(0.25, 1e-6));
      expect(b.totalLiters, closeTo(2.1061, 1e-4));
      expect(b.effectiveLPer100Km, closeTo(2.106088 / 24.0 * 100.0, 1e-4));
    });

    test('disabling each factor individually removes only its contribution', () {
      final noLoad = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults.copyWith(loadEnabled: false),
      );
      expect(noLoad.breakdown!.loadPercent, equals(0.0));
      // liters = 1.56 * 1.14 + 0.25 = 2.0284 -> 2.0284 * 1.395 = 2.829618 -> 2.8296
      expect(noLoad.totalCost, equals(2.8296));

      final noAc = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults.copyWith(
          airConditioningEnabled: false,
        ),
      );
      expect(noAc.breakdown!.acPercent, equals(0.0));
      // liters = 1.56 * 1.0898 + 0.25 = 1.950088 -> * 1.395 = 2.72037276 -> 2.7204
      expect(noAc.totalCost, equals(2.7204));

      final noHeadlights = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults.copyWith(headlightsEnabled: false),
      );
      expect(noHeadlights.breakdown!.headlightsPercent, equals(0.0));
      // liters = 1.56 * 1.1798 + 0.25 = 2.090488 -> * 1.395 = 2.91623076 -> 2.9162
      expect(noHeadlights.totalCost, equals(2.9162));

      final noWindows = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults.copyWith(
          windowsDownEnabled: false,
        ),
      );
      expect(noWindows.breakdown!.windowsPercent, equals(0.0));
      // liters = 1.56 * 1.1598 + 0.25 = 2.059288 -> * 1.395 = 2.87270676 -> 2.8727
      expect(noWindows.totalCost, equals(2.8727));

      final noTraffic = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults.copyWith(trafficEnabled: false),
      );
      expect(noTraffic.breakdown!.trafficLiters, equals(0.0));
      // liters = 1.56 * 1.1898 = 1.856088 -> * 1.395 = 2.58924276 -> 2.5892
      expect(noTraffic.totalCost, equals(2.5892));
    });

    test('scaleWithRiders uses distinct ridersCount with min 1', () {
      final profile = ConsumptionProfile.defaults.copyWith(
        scaleWithRiders: true,
      );

      final oneRider = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId],
        returnMemberIds: [driverId],
        driverId: driverId,
        profile: profile,
        ridersCount: 1,
      );
      // loadKg = 81, loadPercent = (81-75)/100*2 = 0.12, factor = 1.1412
      // liters = 1.56*1.1412 + 0.25 = 2.030272 -> *1.395 = 2.83222944 -> 2.8322
      expect(oneRider.breakdown!.loadKg, equals(81.0));
      expect(oneRider.breakdown!.loadPercent, closeTo(0.12, 1e-6));
      expect(oneRider.totalCost, equals(2.8322));

      final threeRiders = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId],
        returnMemberIds: [driverId, anaId],
        driverId: driverId,
        profile: profile,
        ridersCount: 3,
      );
      // loadKg = 243, loadPercent = (243-75)/100*2 = 3.36, factor = 1.1736
      // liters = 1.56*1.1736 + 0.25 = 2.080816 -> *1.395 = 2.90273832 -> 2.9027
      expect(threeRiders.breakdown!.loadKg, equals(243.0));
      expect(threeRiders.breakdown!.loadPercent, closeTo(3.36, 1e-6));
      expect(threeRiders.totalCost, equals(2.9027));
    });

    test('applies 1 traffic leg for outbound/returnOnly and 0 traffic legs for custom mode', () {
      final outbound = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.outbound,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: const [],
        driverId: driverId,
        profile: ConsumptionProfile.defaults,
      );
      expect(outbound.effectiveDistanceKm, equals(12.0));
      expect(outbound.breakdown!.trafficLiters, closeTo(0.125, 1e-6));
      // liters = 0.78*1.1898 + 0.125 = 1.053044 -> *1.395 = 1.46899638 -> 1.4690
      expect(outbound.totalCost, equals(1.4690));

      final customByKm = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.custom,
        customDistanceKm: 10.0,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: const [],
        driverId: driverId,
        profile: ConsumptionProfile.defaults,
      );
      expect(customByKm.effectiveDistanceKm, equals(10.0));
      expect(customByKm.breakdown!.trafficLiters, equals(0.0));
      // liters = 0.65*1.1898 = 0.77337 -> *1.395 = 1.07885115 -> 1.0789
      expect(customByKm.totalCost, equals(1.0789));

      final customFixed = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.custom,
        customDistanceKm: 10.0,
        customTotalCost: 6.0,
        outboundMemberIds: [driverId, anaId],
        returnMemberIds: const [],
        driverId: driverId,
        profile: ConsumptionProfile.defaults,
      );
      expect(customFixed.totalCost, equals(6.0));
      expect(customFixed.breakdown, isNull);
    });

    test('asymmetric round-trip still halves totalCost between outbound and return legs', () {
      final result = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId],
        driverId: driverId,
        profile: ConsumptionProfile.defaults,
      );

      expect(result.totalCost, equals(2.9380));
      // halfCost = 1.4690; outboundRaw = 0.36725; returnRaw = 0.489666...
      expect(result.sharesByMemberId[driverId], equals(0.8569));
      expect(result.sharesByMemberId[anaId], equals(0.8569));
      expect(result.sharesByMemberId[hugoId], equals(0.8569));
      expect(result.sharesByMemberId[leoId], equals(0.3673));
    });

    test('null profile produces identical legacy output and null breakdown', () {
      final legacy = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId],
        driverId: driverId,
      );
      final explicitNull = TripCostCalculator.calculate(
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelPricePerL: 1.395,
        mode: TripMode.roundTrip,
        outboundMemberIds: [driverId, anaId, hugoId, leoId],
        returnMemberIds: [driverId, anaId, hugoId],
        driverId: driverId,
        profile: null,
      );

      expect(explicitNull, equals(legacy));
      expect(explicitNull.breakdown, isNull);
    });
  });

  group('Fuel & Trip models serialization', () {
    test('FuelType, TripMode, and TripLeg convert dbValue cleanly', () {
      for (final fuel in FuelType.values) {
        expect(FuelType.fromDbValue(fuel.dbValue), equals(fuel));
      }
      expect(FuelType.gasolina95.label, equals('Gasolina 95 E5'));
      expect(FuelType.glp.label, equals('GLP'));

      expect(TripMode.fromDbValue('round_trip'), equals(TripMode.roundTrip));
      expect(TripMode.fromDbValue('return'), equals(TripMode.returnOnly));
      expect(TripLeg.fromDbValue('return'), equals(TripLeg.returnOnly));
      expect(() => FuelType.fromDbValue('invalid'), throwsArgumentError);
    });

    test('FuelStation matches Edge Function camelCase DTO', () {
      final json = {
        'stationId': '4398',
        'name': 'PLENOIL TORREJON',
        'address': 'AVDA CONSTITUCION 100',
        'municipality': 'Torrejón de Ardoz',
        'price': 1.489,
        'schedule': 'L-D: 24H',
      };

      final station = FuelStation.fromJson(json);
      expect(station.stationId, equals('4398'));
      expect(station.price, equals(1.489));
      expect(station.toJson(), equals(json));
      expect(
        station.copyWith(price: 1.499),
        equals(FuelStation.fromJson({...json, 'price': 1.499})),
      );
    });

    test('FuelPriceSnapshot matches snake_case DB columns', () {
      final json = {
        'station_id': '4398',
        'fuel_type': 'gasolina95',
        'price': 1.489,
        'recorded_date': '2026-12-11',
      };
      final snapshot = FuelPriceSnapshot.fromJson(json);
      expect(snapshot.fuelType, equals(FuelType.gasolina95));
      expect(snapshot.recordedDate, equals(DateTime(2026, 12, 11)));
      expect(snapshot.toJson(), equals(json));
    });

    test('Trip and TripParticipant round-trip Supabase JSON', () {
      final json = {
        'id': 'trip-1',
        'group_id': 'group-1',
        'trip_date': '2026-12-11',
        'is_special': true,
        'mode': 'round_trip',
        'distance_km': 24.0,
        'fuel_price_per_l': 1.489,
        'fuel_source_label': 'Plenoil Torrejón',
        'total_cost': 2.3228,
        'notes': 'Examen tarde',
        'created_by': 'driver-1',
        'updated_by': 'friend-ana',
        'updated_at': '2026-12-11T14:30:00.000Z',
        'trip_participants': [
          {
            'id': 'tp-1',
            'trip_id': 'trip-1',
            'member_id': 'driver-1',
            'leg': 'both',
            'share_amount': 1.1614,
          },
          {
            'id': 'tp-2',
            'trip_id': 'trip-1',
            'member_id': 'friend-ana',
            'leg': 'both',
            'share_amount': 1.1614,
          },
        ],
      };

      final trip = Trip.fromJson(json);
      expect(trip.isSpecial, isTrue);
      expect(trip.mode, equals(TripMode.roundTrip));
      expect(trip.driverMemberId, isNull);
      expect(trip.participants.length, equals(2));
      expect(trip.participants.first.shareAmount, equals(1.1614));
      expect(Trip.fromJson(trip.toJson()), equals(trip));
    });

    test('Trip JSON round-trip, copyWith, equality, and effectiveDriverId handle driver_member_id', () {
      final jsonWithDriver = {
        'id': 'trip-2',
        'group_id': 'group-1',
        'trip_date': '2026-12-12',
        'is_special': false,
        'mode': 'round_trip',
        'distance_km': 24.0,
        'fuel_price_per_l': 1.500,
        'fuel_source_label': 'Plenoil',
        'total_cost': 2.34,
        'driver_member_id': 'friend-ana',
        'trip_participants': const <Map<String, dynamic>>[],
      };

      final tripWithDriver = Trip.fromJson(jsonWithDriver);
      expect(tripWithDriver.driverMemberId, equals('friend-ana'));
      expect(tripWithDriver.toDbJson()['driver_member_id'], equals('friend-ana'));
      expect(Trip.fromJson(tripWithDriver.toJson()), equals(tripWithDriver));
      expect(effectiveDriverId(tripWithDriver, 'driver-1'), equals('friend-ana'));

      final cleared = tripWithDriver.copyWith(driverMemberId: null);
      expect(cleared.driverMemberId, isNull);
      expect(cleared.toDbJson()['driver_member_id'], isNull);
      expect(cleared, isNot(equals(tripWithDriver)));
      expect(effectiveDriverId(cleared, 'driver-1'), equals('driver-1'));

      final blankDriver = Trip.fromJson({
        ...jsonWithDriver,
        'driver_member_id': '   ',
      });
      expect(blankDriver.driverMemberId, isNull);
    });

    test('TripParticipant.toJson omits empty id/trip_id and includes non-empty values', () {
      const unsaved = TripParticipant(
        memberId: 'friend-ana',
        leg: TripLeg.outbound,
        shareAmount: 0.2925,
      );

      final unsavedJson = unsaved.toJson();
      expect(unsavedJson.containsKey('id'), isFalse);
      expect(unsavedJson.containsKey('trip_id'), isFalse);
      expect(unsavedJson, {
        'member_id': 'friend-ana',
        'leg': 'outbound',
        'share_amount': 0.2925,
      });
      expect(TripParticipant.fromJson(unsavedJson), equals(unsaved));

      const persisted = TripParticipant(
        id: 'tp-uuid-1',
        tripId: 'trip-uuid-1',
        memberId: 'friend-ana',
        leg: TripLeg.both,
        shareAmount: 0.5850,
      );

      final persistedJson = persisted.toJson();
      expect(persistedJson['id'], equals('tp-uuid-1'));
      expect(persistedJson['trip_id'], equals('trip-uuid-1'));
      expect(TripParticipant.fromJson(persistedJson), equals(persisted));
    });
  });
}
