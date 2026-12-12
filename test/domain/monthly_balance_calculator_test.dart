import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/domain/services/monthly_balance_calculator.dart';

void main() {
  const groupId = 'group-1';
  const driverId = 'member-driver';
  const anaId = 'member-ana';
  const hugoId = 'member-hugo';
  const leoId = 'member-leo';
  const archivedId = 'member-sofia';

  Member buildMember(
    String id,
    String name, {
    MemberRole role = MemberRole.passenger,
    bool isActive = true,
    DateTime? archivedAt,
  }) {
    return Member(
      id: id,
      groupId: groupId,
      name: name,
      role: role,
      colorHex: '#2563EB',
      avatarIcon: 'person',
      isActive: isActive,
      archivedAt: archivedAt,
    );
  }

  Trip buildTrip({
    required String id,
    required DateTime date,
    required double totalCost,
    required double fuelPricePerL,
    required Map<String, double> shares,
    String? driverMemberId,
  }) {
    return Trip(
      id: id,
      groupId: groupId,
      tripDate: date,
      mode: TripMode.roundTrip,
      distanceKm: 24.0,
      fuelPricePerL: fuelPricePerL,
      fuelSourceLabel: 'Plenoil Torrejón',
      totalCost: totalCost,
      driverMemberId: driverMemberId,
      participants: [
        for (final entry in shares.entries)
          TripParticipant(
            id: 'tp-$id-${entry.key}',
            tripId: id,
            memberId: entry.key,
            leg: TripLeg.both,
            shareAmount: entry.value,
          ),
      ],
    );
  }

  group('MonthlyBalanceCalculator', () {
    final allMembers = [
      buildMember(driverId, 'Carlos', role: MemberRole.driver),
      buildMember(anaId, 'Ana'),
      buildMember(hugoId, 'Hugo'),
      buildMember(leoId, 'Leo'),
    ];

    test('handles empty month without NaN or negative zeros', () {
      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: const [],
        settlements: const [],
        driverId: driverId,
      );

      expect(report.yearMonth, equals('2026-12'));
      expect(report.totalTrips, equals(0));
      expect(report.totalCarSpend, equals(0.0));
      expect(report.averageFuelPrice, equals(0.0));
      expect(report.driverSavingsVsSolo, equals(0.0));
      expect(report.totalCollectibleFromFriends, equals(0.0));
      expect(report.paidFriendsCount, equals(0));
      expect(report.activeFriendsCount, equals(3));
      expect(report.memberBalances.length, equals(3));
      for (final balance in report.memberBalances) {
        expect(balance.totalOwedRaw, equals(0.0));
        expect(balance.totalOwed, equals(0.0));
        expect(balance.pendingDelta, equals(0.0));
        expect(balance.tripCount, equals(0));
        expect(balance.savingsVsSolo, equals(0.0));
      }
    });

    test('accumulates 4-decimal shares and rounds to 0.01 EUR at month end', () {
      // 3 trips where Ana's 4-decimal share is 0.3350 each -> raw 1.0050 -> 1.01
      // and Hugo's 4-decimal share is 0.3335 each -> raw 1.0005 -> 1.00
      final trips = [
        buildTrip(
          id: 't1',
          date: DateTime(2026, 12, 1),
          totalCost: 1.3400,
          fuelPricePerL: 1.480,
          shares: {driverId: 0.6715, anaId: 0.3350, hugoId: 0.3335},
        ),
        buildTrip(
          id: 't2',
          date: DateTime(2026, 12, 2),
          totalCost: 1.3400,
          fuelPricePerL: 1.500,
          shares: {driverId: 0.6715, anaId: 0.3350, hugoId: 0.3335},
        ),
        buildTrip(
          id: 't3',
          date: DateTime(2026, 12, 3),
          totalCost: 1.3400,
          fuelPricePerL: 1.520,
          shares: {driverId: 0.6715, anaId: 0.3350, hugoId: 0.3335},
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: trips,
        settlements: const [],
        driverId: driverId,
      );

      final ana = report.memberBalances.firstWhere((b) => b.member.id == anaId);
      final hugo = report.memberBalances.firstWhere((b) => b.member.id == hugoId);
      final leo = report.memberBalances.firstWhere((b) => b.member.id == leoId);

      expect(ana.totalOwedRaw, equals(1.0050));
      expect(ana.totalOwed, equals(1.01));
      expect(hugo.totalOwedRaw, equals(1.0005));
      expect(hugo.totalOwed, equals(1.00));
      expect(leo.totalOwed, equals(0.0));
      expect(report.averageFuelPrice, equals(1.500));
      expect(report.totalCarSpend, equals(4.02));
      expect(report.totalCollectibleFromFriends, equals(2.01));
    });

    test('computes savingsVsSolo for both driver and attending passengers', () {
      // Trip 1: total 2.34, 4 riders -> 0.5850 each -> solo savings 1.755 per person
      // Trip 2: total 2.34, 2 riders (driver + Ana) -> 1.1700 each -> solo savings 1.17 each
      // Trip 3: total 2.34, solo driver -> 2.34 -> solo savings 0.0
      final trips = [
        buildTrip(
          id: 't1',
          date: DateTime(2026, 12, 1),
          totalCost: 2.3400,
          fuelPricePerL: 1.500,
          shares: {
            driverId: 0.5850,
            anaId: 0.5850,
            hugoId: 0.5850,
            leoId: 0.5850,
          },
        ),
        buildTrip(
          id: 't2',
          date: DateTime(2026, 12, 2),
          totalCost: 2.3400,
          fuelPricePerL: 1.500,
          shares: {driverId: 1.1700, anaId: 1.1700},
        ),
        buildTrip(
          id: 't3',
          date: DateTime(2026, 12, 3),
          totalCost: 2.3400,
          fuelPricePerL: 1.500,
          shares: {driverId: 2.3400},
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: trips,
        settlements: const [],
        driverId: driverId,
      );

      final ana = report.memberBalances.firstWhere((b) => b.member.id == anaId);
      final hugo = report.memberBalances.firstWhere((b) => b.member.id == hugoId);

      // Driver: (2.34 - 0.585) + (2.34 - 1.17) + (2.34 - 2.34) = 1.755 + 1.17 = 2.925 -> 2.93
      expect(report.driverSavingsVsSolo, equals(2.93));
      // Ana: (2.34 - 0.585) + (2.34 - 1.17) = 2.925 -> 2.93 (2 trips)
      expect(ana.tripCount, equals(2));
      expect(ana.savingsVsSolo, equals(2.93));
      // Hugo: (2.34 - 0.585) = 1.755 -> 1.76 (1 trip)
      expect(hugo.tripCount, equals(1));
      expect(hugo.savingsVsSolo, equals(1.76));
    });

    test('computes positive and negative pendingDelta after payment', () {
      // Ana owed 13.60 after paying 12.40 (+1.20 extra owed)
      // Hugo owed 11.00 after paying 12.40 (-1.40 overpaid credit)
      // Leo unpaid 10.00 (10.00 pending)
      final trips = [
        buildTrip(
          id: 't1',
          date: DateTime(2026, 12, 4),
          totalCost: 40.0000,
          fuelPricePerL: 1.500,
          shares: {
            driverId: 5.4000,
            anaId: 13.6000,
            hugoId: 11.0000,
            leoId: 10.0000,
          },
        ),
      ];

      final settlements = [
        MonthlySettlement(
          id: 's1',
          groupId: groupId,
          yearMonth: '2026-12',
          memberId: anaId,
          isPaid: true,
          paidAmount: 12.40,
          paidAt: DateTime.utc(2026, 12, 3),
        ),
        MonthlySettlement(
          id: 's2',
          groupId: groupId,
          yearMonth: '2026-12',
          memberId: hugoId,
          isPaid: true,
          paidAmount: 12.40,
          paidAt: DateTime.utc(2026, 12, 3),
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: trips,
        settlements: settlements,
        driverId: driverId,
      );

      final ana = report.memberBalances.firstWhere((b) => b.member.id == anaId);
      final hugo = report.memberBalances.firstWhere((b) => b.member.id == hugoId);
      final leo = report.memberBalances.firstWhere((b) => b.member.id == leoId);

      expect(ana.isPaid, isTrue);
      expect(ana.paidAmount, equals(12.40));
      expect(ana.pendingDelta, equals(1.20));

      expect(hugo.isPaid, isTrue);
      expect(hugo.paidAmount, equals(12.40));
      expect(hugo.pendingDelta, equals(-1.40));

      expect(leo.isPaid, isFalse);
      expect(leo.pendingDelta, equals(10.00));

      expect(report.paidFriendsCount, equals(2));
      expect(report.totalCollectibleFromFriends, equals(11.20));
    });

    test('preserves archived member with trips or settlements, excludes inactive without history', () {
      const inactiveNoHistoryId = 'member-old';
      const archivedSettlementOnlyId = 'member-settled-old';
      final membersWithArchived = [
        ...allMembers,
        buildMember(
          archivedId,
          'Sofía',
          isActive: false,
          archivedAt: DateTime.utc(2026, 12, 10),
        ),
        buildMember(
          archivedSettlementOnlyId,
          'Lucía',
          isActive: false,
          archivedAt: DateTime.utc(2026, 12, 2),
        ),
        buildMember(
          inactiveNoHistoryId,
          'Marta',
          isActive: false,
          archivedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      final trips = [
        buildTrip(
          id: 't1',
          date: DateTime(2026, 12, 5),
          totalCost: 2.3400,
          fuelPricePerL: 1.500,
          shares: {
            driverId: 1.1700,
            archivedId: 1.1700,
          },
        ),
      ];

      final settlements = [
        MonthlySettlement(
          id: 's-old',
          groupId: groupId,
          yearMonth: '2026-12',
          memberId: archivedSettlementOnlyId,
          isPaid: true,
          paidAmount: 5.00,
          paidAt: DateTime.utc(2026, 12, 3),
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: membersWithArchived,
        monthTrips: trips,
        settlements: settlements,
        driverId: driverId,
      );

      final ids = report.memberBalances.map((b) => b.member.id).toList();
      expect(ids, contains(archivedId));
      expect(ids, contains(archivedSettlementOnlyId));
      expect(ids, isNot(contains(inactiveNoHistoryId)));
      expect(ids, isNot(contains(driverId)));

      final sofia = report.memberBalances.firstWhere((b) => b.member.id == archivedId);
      expect(sofia.totalOwed, equals(1.17));
      expect(sofia.tripCount, equals(1));

      final lucia = report.memberBalances
          .firstWhere((b) => b.member.id == archivedSettlementOnlyId);
      expect(lucia.totalOwed, equals(0.0));
      expect(lucia.pendingDelta, equals(-5.0));
    });

    test('excludes isNoTrip entries from totalTrips, averageFuelPrice, and totalCarSpend', () {
      final realTrip = buildTrip(
        id: 't-real',
        date: DateTime(2026, 12, 10),
        totalCost: 2.34,
        fuelPricePerL: 1.500,
        shares: {driverId: 1.17, anaId: 1.17},
      );
      final noTrip = Trip(
        id: 't-none',
        groupId: groupId,
        tripDate: DateTime(2026, 12, 11),
        isSpecial: false,
        mode: TripMode.roundTrip,
        distanceKm: 0.0,
        fuelPricePerL: 1.999,
        fuelSourceLabel: 'Plenoil',
        totalCost: 0.0,
        notes: 'Sin viaje',
        participants: const [],
      );

      expect(realTrip.isNoTrip, isFalse);
      expect(noTrip.isNoTrip, isTrue);

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: [realTrip, noTrip],
        settlements: const [],
        driverId: driverId,
      );

      expect(report.totalTrips, equals(1));
      expect(report.totalCarSpend, equals(2.34));
      expect(report.averageFuelPrice, equals(1.500));
    });

    test('nets cross-driver debts at 4-decimal precision and computes otherDebts between non-regular members', () {
      // A (driverId) drives 3 days with B (anaId), C (hugoId): 0.3350 each per day -> B owes A 1.0050, C owes A 1.0050
      // B (anaId) drives 1 day with A, B, C: 0.5000 each -> A owes B 0.5000, C owes B 0.5000
      // Net B vs A = 1.0050 - 0.5000 = 0.5050 -> rounds to 0.51
      // Net C vs A = 1.0050 -> rounds to 1.01
      // C vs B in otherDebts = 0.50
      final trips = [
        for (var day = 1; day <= 3; day++)
          buildTrip(
            id: 'ta-$day',
            date: DateTime(2026, 12, day),
            totalCost: 1.0050,
            fuelPricePerL: 1.500,
            shares: {driverId: 0.3350, anaId: 0.3350, hugoId: 0.3350},
          ),
        buildTrip(
          id: 'tb-1',
          date: DateTime(2026, 12, 4),
          totalCost: 1.5000,
          fuelPricePerL: 1.500,
          driverMemberId: anaId,
          shares: {driverId: 0.5000, anaId: 0.5000, hugoId: 0.5000},
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: trips,
        settlements: const [],
        driverId: driverId,
      );

      final ana = report.memberBalances.firstWhere((b) => b.member.id == anaId);
      final hugo = report.memberBalances.firstWhere((b) => b.member.id == hugoId);

      expect(ana.totalOwedRaw, equals(0.5050));
      expect(ana.totalOwed, equals(0.51));
      expect(ana.pendingDelta, equals(0.51));
      expect(ana.tripCount, equals(4));

      expect(hugo.totalOwedRaw, equals(1.0050));
      expect(hugo.totalOwed, equals(1.01));
      expect(hugo.tripCount, equals(4));

      expect(report.totalCollectibleFromFriends, equals(1.52));
      expect(report.totalOwedByRegularDriver, equals(0.0));
      expect(report.otherDebts, hasLength(1));
      expect(report.otherDebts.single.debtor.id, equals(hugoId));
      expect(report.otherDebts.single.creditor.id, equals(anaId));
      expect(report.otherDebts.single.amount, equals(0.50));
    });

    test('computes negative net balance when non-regular drives more, totalOwedByRegularDriver, and bidirectional otherDebts netting', () {
      // Carlos drives Ana once (Ana owes Carlos 0.5000)
      // Ana drives Carlos 3 times (Carlos owes Ana 3.0000) -> Ana net = -2.50
      // Ana drives Hugo once (Hugo owes Ana 1.0050)
      // Hugo drives Ana once (Ana owes Hugo 0.5000) -> Hugo->Ana net = 0.5050 -> 0.51
      // Leo drives Hugo once (0.0040) -> below 0.004 threshold -> excluded from otherDebts
      final trips = [
        buildTrip(
          id: 't1',
          date: DateTime(2026, 12, 1),
          totalCost: 1.0000,
          fuelPricePerL: 1.500,
          shares: {driverId: 0.5000, anaId: 0.5000},
        ),
        buildTrip(
          id: 't2',
          date: DateTime(2026, 12, 2),
          totalCost: 6.0000,
          fuelPricePerL: 1.500,
          driverMemberId: anaId,
          shares: {driverId: 3.0000, anaId: 3.0000},
        ),
        buildTrip(
          id: 't3',
          date: DateTime(2026, 12, 3),
          totalCost: 2.0100,
          fuelPricePerL: 1.500,
          driverMemberId: anaId,
          shares: {anaId: 1.0050, hugoId: 1.0050},
        ),
        buildTrip(
          id: 't4',
          date: DateTime(2026, 12, 4),
          totalCost: 1.0000,
          fuelPricePerL: 1.500,
          driverMemberId: hugoId,
          shares: {anaId: 0.5000, hugoId: 0.5000},
        ),
        buildTrip(
          id: 't5',
          date: DateTime(2026, 12, 5),
          totalCost: 0.0080,
          fuelPricePerL: 1.500,
          driverMemberId: leoId,
          shares: {leoId: 0.0040, hugoId: 0.0040},
        ),
      ];

      final report = MonthlyBalanceCalculator.compute(
        yearMonth: '2026-12',
        allMembers: allMembers,
        monthTrips: trips,
        settlements: const [],
        driverId: driverId,
      );

      final ana = report.memberBalances.firstWhere((b) => b.member.id == anaId);
      expect(ana.totalOwedRaw, equals(-2.5000));
      expect(ana.totalOwed, equals(-2.50));
      expect(ana.pendingDelta, equals(-2.50));
      expect(report.totalCollectibleFromFriends, equals(0.0));
      expect(report.totalOwedByRegularDriver, equals(2.50));
      expect(report.otherDebts, hasLength(1));
      expect(report.otherDebts.single.debtor.id, equals(hugoId));
      expect(report.otherDebts.single.creditor.id, equals(anaId));
      expect(report.otherDebts.single.amount, equals(0.51));
    });
  });

  group('Group, Member, Settlement, and Activity models', () {
    test('MonthlyBalanceReport and MemberMonthlyBalance round-trip JSON', () {
      final report = MonthlyBalanceReport(
        yearMonth: '2026-12',
        memberBalances: [
          MemberMonthlyBalance(
            member: buildMember(anaId, 'Ana'),
            totalOwedRaw: 1.005,
            totalOwed: 1.01,
            isPaid: true,
            paidAmount: 1.01,
            pendingDelta: 0.0,
            tripCount: 3,
            savingsVsSolo: 2.0,
          ),
        ],
        driverSavingsVsSolo: 2.0,
        totalCarSpend: 4.02,
        totalTrips: 3,
        averageFuelPrice: 1.5,
        totalCollectibleFromFriends: 0.0,
        totalOwedByRegularDriver: 2.50,
        paidFriendsCount: 1,
        activeFriendsCount: 1,
        otherDebts: [
          MemberDebt(
            debtor: buildMember(hugoId, 'Hugo'),
            creditor: buildMember(anaId, 'Ana'),
            amount: 1.50,
          ),
        ],
      );

      final decoded = MonthlyBalanceReport.fromJson(report.toJson());
      expect(decoded, equals(report));
      expect(decoded.totalOwedByRegularDriver, equals(2.50));
      expect(decoded.otherDebts.single.amount, equals(1.50));
      expect(decoded.copyWith(totalTrips: 4).totalTrips, equals(4));
    });
    test('GroupConfig defaults, JSON round-trip, and nullable copyWith', () {
      const config = GroupConfig(
        id: 'g1',
        inviteCode: 'GAS-429',
        name: 'GasGroup UAH',
        manualPriceOverride: 1.529,
        driverPinHash: 'abc',
      );

      expect(config.baseDistanceKm, equals(24.0));
      expect(config.consumptionLPer100Km, equals(6.5));
      expect(config.fuelType, equals(FuelType.gasolina95));

      final roundTripped = GroupConfig.fromJson(config.toJson());
      expect(roundTripped, equals(config));

      final cleared = config.copyWith(
        manualPriceOverride: null,
        driverPinHash: null,
      );
      expect(cleared.manualPriceOverride, isNull);
      expect(cleared.driverPinHash, isNull);
      expect(cleared.name, equals('GasGroup UAH'));
    });

    test('Member, MonthlySettlement, and ActivityLogEntry JSON round-trip', () {
      final member = Member(
        id: 'm1',
        groupId: 'g1',
        name: 'Ana',
        role: MemberRole.passenger,
        colorHex: '#10B981',
        avatarIcon: 'face',
        isActive: false,
        archivedAt: DateTime.utc(2026, 12, 10, 12, 0),
      );
      expect(Member.fromJson(member.toJson()), equals(member));
      expect(member.copyWith(isActive: true, archivedAt: null).archivedAt, isNull);

      final settlement = MonthlySettlement(
        id: 's1',
        groupId: 'g1',
        yearMonth: '2026-12',
        memberId: 'm1',
        isPaid: true,
        paidAmount: 12.40,
        paidAt: DateTime.utc(2026, 12, 11, 9, 0),
      );
      expect(MonthlySettlement.fromJson(settlement.toJson()), equals(settlement));

      final log = ActivityLogEntry(
        id: 'log1',
        groupId: 'g1',
        tripId: 't1',
        actorMemberId: 'm1',
        action: 'trip_updated',
        summary: 'Ana actualizó Hoy (Ida y vuelta · 3 personas)',
        createdAt: DateTime.utc(2026, 12, 11, 8, 30),
      );
      expect(ActivityLogEntry.fromJson(log.toJson()), equals(log));
    });
  });
}
