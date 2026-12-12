import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/data/local/local_gasgroup_store.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/domain/services/monthly_balance_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalGasGroupStore', () {
    Future<SharedPreferences> createPrefs([
      Map<String, Object> initialValues = const {},
    ]) async {
      SharedPreferences.setMockInitialValues(initialValues);
      return SharedPreferences.getInstance();
    }

    test(
      'persists groups, members, trips, settlements, closed months, activity logs, and fuel history across store restarts',
      () async {
        var now = DateTime.utc(2026, 12, 11, 10, 0);
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs, clock: () => now);
        addTearDown(store.dispose);

        final createdGroup = await store.groups.createGroup(
          groupId: 'local-group-1',
          name: '  GasGroup S23  ',
          baseDistanceKm: 24.5,
          consumptionLPer100Km: 6.4,
          fuelType: FuelType.gasoleoA,
          driverName: ' Carlos ',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [
            (
              name: ' Ana ',
              colorHex: '#10B981',
              avatarIcon: 'face',
            ),
          ],
          driverPinHash: 'hash-1234',
        );

        expect(createdGroup.id, 'local-group-1');
        expect(createdGroup.inviteCode, startsWith('GAS-'));
        expect(createdGroup.name, 'GasGroup S23');
        expect(createdGroup.fuelType, FuelType.gasoleoA);
        expect(createdGroup.driverPinHash, 'hash-1234');

        final foundByCode = await store.groups.findGroupByInviteCode(
          ' ${createdGroup.inviteCode.toLowerCase()} ',
        );
        expect(foundByCode, createdGroup);

        final members = await store.groups.watchMembers(createdGroup.id).first;
        expect(members, hasLength(2));
        final driver = members.firstWhere((m) => m.isDriver);
        final ana = members.firstWhere((m) => !m.isDriver);

        await store.groups.updateGroupConfig(
          createdGroup.copyWith(
            stationId: '15161',
            stationName: 'PLENOIL TORREJÓN',
          ),
        );

        final trip = await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: createdGroup.id,
            tripDate: DateTime(2026, 12, 11, 18, 30),
            mode: TripMode.roundTrip,
            distanceKm: 24.5,
            fuelPricePerL: 1.489,
            fuelSourceLabel: 'PLENOIL TORREJÓN',
            totalCost: 2.34,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
          actorMemberId: driver.id,
          actorName: driver.name,
        );

        await store.settlements.setMemberPaid(
          groupId: createdGroup.id,
          yearMonth: '2026-12',
          memberId: ana.id,
          isPaid: true,
          paidAmount: 1.17,
        );
        await store.settlements.setMonthClosed(
          groupId: createdGroup.id,
          yearMonth: '2026-12',
          closed: true,
          driverId: driver.id,
        );

        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasoleoA,
            price: 1.489,
            recordedDate: DateTime(2026, 12, 11, 14, 0),
          ),
        );

        expect(prefs.getString(LocalGasGroupStore.storageKey), isNotEmpty);

        // Simulate app restart with a brand new store reading SharedPreferences.
        final restarted = LocalGasGroupStore(prefs, clock: () => now);
        addTearDown(restarted.dispose);

        final restoredGroup = await restarted.groups.getGroupById(createdGroup.id);
        expect(restoredGroup, isNotNull);
        expect(restoredGroup!.inviteCode, createdGroup.inviteCode);
        expect(restoredGroup.stationId, '15161');
        expect(restoredGroup.stationName, 'PLENOIL TORREJÓN');

        final restoredMembers =
            await restarted.groups.watchMembers(createdGroup.id).first;
        expect(restoredMembers, members);

        final restoredTrips =
            await restarted.trips.watchMonthTrips(createdGroup.id, '2026-12').first;
        expect(restoredTrips, hasLength(1));
        expect(restoredTrips.single, trip);

        final restoredLogs =
            await restarted.trips.watchActivityLogs(createdGroup.id).first;
        expect(restoredLogs, hasLength(1));
        expect(restoredLogs.single.action, 'trip_created');

        final restoredSettlements = await restarted.settlements
            .watchSettlements(createdGroup.id, '2026-12')
            .first;
        expect(restoredSettlements, hasLength(1));
        expect(restoredSettlements.single.isPaid, isTrue);
        expect(restoredSettlements.single.paidAmount, 1.17);

        final restoredClosed =
            await restarted.settlements.watchClosedMonths(createdGroup.id).first;
        expect(restoredClosed, {'2026-12'});

        final restoredHistory = await restarted.settlements.fetchFuelHistory(
          stationId: '15161',
          fuelType: FuelType.gasoleoA,
          limitDays: 30,
        );
        expect(restoredHistory, [
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasoleoA,
            price: 1.489,
            recordedDate: DateTime(2026, 12, 11),
          ),
        ]);
      },
    );

    test(
      'broadcast streams emit initial snapshot on listen and emit updates on every mutation',
      () async {
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs);
        addTearDown(store.dispose);

        final groupEmissions = <GroupConfig?>[];
        final groupStream = store.groups.watchGroup('g-stream');
        expect(groupStream.isBroadcast, isTrue);

        final groupSub = groupStream.listen(groupEmissions.add);
        addTearDown(groupSub.cancel);
        await Future<void>.delayed(Duration.zero);
        expect(groupEmissions, [isNull]);

        final group = await store.groups.createGroup(
          groupId: 'g-stream',
          name: 'Grupo Broadcast',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [],
        );
        await Future<void>.delayed(Duration.zero);
        expect(groupEmissions.last, group);

        final memberEmissionsA = <List<Member>>[];
        final memberEmissionsB = <List<Member>>[];
        final subA = store.groups
            .watchMembers(group.id)
            .listen(memberEmissionsA.add);
        final subB = store.groups
            .watchMembers(group.id)
            .listen(memberEmissionsB.add);
        addTearDown(() async {
          await subA.cancel();
          await subB.cancel();
        });
        await Future<void>.delayed(Duration.zero);
        expect(memberEmissionsA.last, hasLength(1));
        expect(memberEmissionsB.last, hasLength(1));

        await store.groups.addMember(
          groupId: group.id,
          name: 'Lucía',
          colorHex: '#EC4899',
          avatarIcon: 'star',
        );
        await Future<void>.delayed(Duration.zero);
        expect(memberEmissionsA.last, hasLength(2));
        expect(memberEmissionsB.last, hasLength(2));
      },
    );

    test(
      'upsertStandardTrip enforces 1 standard trip per date without duplicates while allowing special trips',
      () async {
        var now = DateTime.utc(2026, 12, 11, 8, 0);
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs, clock: () => now);
        addTearDown(store.dispose);

        final group = await store.groups.createGroup(
          name: 'Grupo Diario',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [
            (name: 'Ana', colorHex: '#10B981', avatarIcon: 'face'),
            (name: 'Hugo', colorHex: '#F59E0B', avatarIcon: 'school'),
          ],
        );
        final members = await store.groups.watchMembers(group.id).first;
        final driver = members[0];
        final ana = members[1];
        final hugo = members[2];

        final firstSaved = await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 11),
            isSpecial: true, // must be forced to false
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.5,
            fuelSourceLabel: 'Plenoil',
            totalCost: 2.34,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
          actorMemberId: ana.id,
          actorName: 'Ana',
        );
        expect(firstSaved.isSpecial, isFalse);

        now = DateTime.utc(2026, 12, 11, 9, 0);
        final secondSaved = await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 11, 21, 15),
            mode: TripMode.outbound,
            distanceKm: 12.0,
            fuelPricePerL: 1.5,
            fuelSourceLabel: 'Plenoil',
            totalCost: 1.17,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.outbound,
              shareAmount: 0.39,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.outbound,
              shareAmount: 0.39,
            ),
            TripParticipant(
              memberId: hugo.id,
              leg: TripLeg.outbound,
              shareAmount: 0.39,
            ),
          ],
          actorMemberId: driver.id,
          actorName: 'Carlos',
        );

        expect(secondSaved.id, firstSaved.id);
        expect(secondSaved.mode, TripMode.outbound);
        expect(secondSaved.participants, hasLength(3));

        now = DateTime.utc(2026, 12, 11, 10, 0);
        final special = await store.trips.createSpecialTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 11),
            mode: TripMode.custom,
            distanceKm: 18.0,
            fuelPricePerL: 1.5,
            fuelSourceLabel: 'Repsol',
            totalCost: 1.80,
            notes: 'Biblioteca',
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 0.90,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 0.90,
            ),
          ],
          actorMemberId: driver.id,
          actorName: 'Carlos',
        );

        final monthTrips =
            await store.trips.watchMonthTrips(group.id, '2026-12').first;
        expect(monthTrips, hasLength(2));
        expect(monthTrips.where((t) => !t.isSpecial), hasLength(1));
        expect(monthTrips.where((t) => t.isSpecial).single.id, special.id);

        final logs = await store.trips.watchActivityLogs(group.id).first;
        expect(logs, hasLength(3));
        expect(logs[0].action, 'special_trip_created');
        expect(logs[0].summary, contains('Carlos añadió viaje especial'));
        expect(logs[1].action, 'trip_updated');
        expect(logs[1].summary, contains('Carlos guardó viaje'));
        expect(logs[1].summary, contains('3 personas'));
        expect(logs[2].action, 'trip_created');
        expect(logs[2].summary, contains('Ana guardó viaje'));
      },
    );

    test(
      'closed month throws MonthClosedException on all trip mutations and reopening unlocks',
      () async {
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs);
        addTearDown(store.dispose);

        final group = await store.groups.createGroup(
          name: 'Grupo Cerrado',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [
            (name: 'Ana', colorHex: '#10B981', avatarIcon: 'face'),
          ],
        );
        final members = await store.groups.watchMembers(group.id).first;
        final driver = members[0];
        final ana = members[1];

        final existingTrip = await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 10),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.5,
            fuelSourceLabel: 'Plenoil',
            totalCost: 2.34,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
          actorMemberId: driver.id,
          actorName: 'Carlos',
        );

        await store.settlements.setMonthClosed(
          groupId: group.id,
          yearMonth: '2026-12',
          closed: true,
          driverId: driver.id,
        );

        await expectLater(
          () => store.trips.upsertStandardTrip(
            trip: Trip(
              groupId: group.id,
              tripDate: DateTime(2026, 12, 12),
              mode: TripMode.roundTrip,
              distanceKm: 24.0,
              fuelPricePerL: 1.5,
              fuelSourceLabel: 'Plenoil',
              totalCost: 2.34,
            ),
            participants: existingTrip.participants,
            actorMemberId: driver.id,
            actorName: 'Carlos',
          ),
          throwsA(
            isA<MonthClosedException>()
                .having((e) => e.yearMonth, 'yearMonth', '2026-12'),
          ),
        );

        await expectLater(
          () => store.trips.createSpecialTrip(
            trip: Trip(
              groupId: group.id,
              tripDate: DateTime(2026, 12, 12),
              mode: TripMode.custom,
              distanceKm: 10.0,
              fuelPricePerL: 1.5,
              fuelSourceLabel: 'Plenoil',
              totalCost: 1.0,
            ),
            participants: existingTrip.participants,
            actorMemberId: driver.id,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        // Moving a trip out of a closed month is also forbidden.
        await expectLater(
          () => store.trips.updateTrip(
            trip: existingTrip.copyWith(tripDate: DateTime(2027, 1, 5)),
            participants: existingTrip.participants,
            actorMemberId: driver.id,
            actorName: 'Carlos',
          ),
          throwsA(
            isA<MonthClosedException>()
                .having((e) => e.yearMonth, 'yearMonth', '2026-12'),
          ),
        );

        await expectLater(
          () => store.trips.deleteTrip(
            groupId: group.id,
            tripId: existingTrip.id,
            yearMonth: '2026-12',
            actorMemberId: driver.id,
            actorName: 'Carlos',
            tripSummary: 'viaje del 10/12',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        expect(
          await store.trips.watchMonthTrips(group.id, '2026-12').first,
          hasLength(1),
        );
        expect(
          await store.trips.watchActivityLogs(group.id).first,
          hasLength(1),
        );

        // Reopening allows update & delete.
        await store.settlements.setMonthClosed(
          groupId: group.id,
          yearMonth: '2026-12',
          closed: false,
          driverId: driver.id,
        );

        await store.trips.deleteTrip(
          groupId: group.id,
          tripId: existingTrip.id,
          yearMonth: '2026-12',
          actorMemberId: driver.id,
          actorName: 'Carlos',
          tripSummary: 'viaje del 10/12',
        );
        expect(
          await store.trips.watchMonthTrips(group.id, '2026-12').first,
          isEmpty,
        );
      },
    );

    test(
      'settlement paid status and pendingDelta track post-payment trip additions accurately',
      () async {
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs);
        addTearDown(store.dispose);

        final group = await store.groups.createGroup(
          name: 'Grupo Bizum',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [
            (name: 'Ana', colorHex: '#10B981', avatarIcon: 'face'),
          ],
        );
        final members = await store.groups.watchMembers(group.id).first;
        final driver = members[0];
        final ana = members[1];

        await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 1),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.5,
            fuelSourceLabel: 'Plenoil',
            totalCost: 2.34,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
          actorMemberId: driver.id,
          actorName: 'Carlos',
        );

        await store.settlements.setMemberPaid(
          groupId: group.id,
          yearMonth: '2026-12',
          memberId: ana.id,
          isPaid: true,
          paidAmount: 1.17,
        );

        var monthTrips =
            await store.trips.watchMonthTrips(group.id, '2026-12').first;
        var settlements = await store.settlements
            .watchSettlements(group.id, '2026-12')
            .first;

        var report = MonthlyBalanceCalculator.compute(
          yearMonth: '2026-12',
          allMembers: members,
          monthTrips: monthTrips,
          settlements: settlements,
          driverId: driver.id,
        );
        expect(report.memberBalances.single.isPaid, isTrue);
        expect(report.memberBalances.single.paidAmount, 1.17);
        expect(report.memberBalances.single.pendingDelta, 0.0);

        // Add another trip after Ana already paid -> pendingDelta reflects +1.25.
        await store.trips.upsertStandardTrip(
          trip: Trip(
            groupId: group.id,
            tripDate: DateTime(2026, 12, 2),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.6,
            fuelSourceLabel: 'Plenoil',
            totalCost: 2.50,
          ),
          participants: [
            TripParticipant(
              memberId: driver.id,
              leg: TripLeg.both,
              shareAmount: 1.25,
            ),
            TripParticipant(
              memberId: ana.id,
              leg: TripLeg.both,
              shareAmount: 1.25,
            ),
          ],
          actorMemberId: driver.id,
          actorName: 'Carlos',
        );

        monthTrips =
            await store.trips.watchMonthTrips(group.id, '2026-12').first;
        settlements = await store.settlements
            .watchSettlements(group.id, '2026-12')
            .first;
        report = MonthlyBalanceCalculator.compute(
          yearMonth: '2026-12',
          allMembers: members,
          monthTrips: monthTrips,
          settlements: settlements,
          driverId: driver.id,
        );
        expect(report.memberBalances.single.totalOwed, 2.42);
        expect(report.memberBalances.single.paidAmount, 1.17);
        expect(report.memberBalances.single.pendingDelta, 1.25);

        await store.settlements.setMemberPaid(
          groupId: group.id,
          yearMonth: '2026-12',
          memberId: ana.id,
          isPaid: false,
          paidAmount: 99.99,
        );
        final resetSettlements = await store.settlements
            .watchSettlements(group.id, '2026-12')
            .first;
        expect(resetSettlements.single.isPaid, isFalse);
        expect(resetSettlements.single.paidAmount, 0.0);
        expect(resetSettlements.single.paidAt, isNull);
      },
    );

    test(
      'supports adding, editing, archiving, and reactivating members with persistence',
      () async {
        final fixedNow = DateTime.utc(2026, 12, 11, 15, 0);
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs, clock: () => fixedNow);
        addTearDown(store.dispose);

        final group = await store.groups.createGroup(
          name: 'Grupo Miembros',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [],
        );

        final added = await store.groups.addMember(
          groupId: group.id,
          name: '  Sofía  ',
          colorHex: '#EC4899',
          avatarIcon: 'star',
        );
        expect(added.name, 'Sofía');
        expect(added.role, MemberRole.passenger);
        expect(added.isActive, isTrue);

        await store.groups.updateMember(
          added.copyWith(name: 'Sofía G.', avatarIcon: 'bolt'),
        );
        await store.groups.setMemberArchived(added.id, archived: true);

        var members = await store.groups.watchMembers(group.id).first;
        var sofia = members.firstWhere((m) => m.id == added.id);
        expect(sofia.name, 'Sofía G.');
        expect(sofia.avatarIcon, 'bolt');
        expect(sofia.isActive, isFalse);
        expect(sofia.archivedAt, fixedNow);

        // Reactivate across restart.
        final restarted = LocalGasGroupStore(prefs, clock: () => fixedNow);
        addTearDown(restarted.dispose);
        await restarted.groups.setMemberArchived(added.id, archived: false);

        members = await restarted.groups.watchMembers(group.id).first;
        sofia = members.firstWhere((m) => m.id == added.id);
        expect(sofia.isActive, isTrue);
        expect(sofia.archivedAt, isNull);
      },
    );

    test(
      'recordFuelSnapshot upserts daily snapshots and fetchFuelHistory filters by station, fuelType, and lookback',
      () async {
        final now = DateTime.utc(2026, 12, 11, 12, 0);
        final prefs = await createPrefs();
        final store = LocalGasGroupStore(prefs, clock: () => now);
        addTearDown(store.dispose);

        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.489,
            recordedDate: DateTime(2026, 12, 11),
          ),
        );
        // Same day update replaces previous price instead of duplicating.
        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.495,
            recordedDate: DateTime(2026, 12, 11),
          ),
        );
        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.479,
            recordedDate: DateTime(2026, 12, 5),
          ),
        );
        // Outside 10-day lookback window:
        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.450,
            recordedDate: DateTime(2026, 11, 15),
          ),
        );
        // Different fuel type:
        store.recordFuelSnapshot(
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasoleoA,
            price: 1.419,
            recordedDate: DateTime(2026, 12, 11),
          ),
        );

        final history = await store.settlements.fetchFuelHistory(
          stationId: '15161',
          fuelType: FuelType.gasolina95,
          limitDays: 10,
        );
        expect(history, [
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.479,
            recordedDate: DateTime(2026, 12, 5),
          ),
          FuelPriceSnapshot(
            stationId: '15161',
            fuelType: FuelType.gasolina95,
            price: 1.495,
            recordedDate: DateTime(2026, 12, 11),
          ),
        ]);
      },
    );

    test('handles corrupted SharedPreferences JSON gracefully', () async {
      final prefs = await createPrefs({
        LocalGasGroupStore.storageKey: '{not valid json',
      });
      final store = LocalGasGroupStore(prefs);
      addTearDown(store.dispose);

      expect(await store.groups.getGroupById('any'), isNull);
      expect(await store.trips.watchAllTrips('any').first, isEmpty);
    });

    test('persists and restores driverMemberId on standard and special trips across restarts', () async {
      final prefs = await createPrefs();
      final store = LocalGasGroupStore(prefs);
      addTearDown(store.dispose);

      final group = await store.groups.createGroup(
        groupId: 'g-driver',
        name: 'Grupo Driver',
        baseDistanceKm: 24.0,
        consumptionLPer100Km: 6.5,
        fuelType: FuelType.gasolina95,
        driverName: 'Carlos',
        driverColorHex: '#2563EB',
        driverAvatarIcon: 'directions_car',
        initialFriends: const [
          (name: 'Ana', colorHex: '#10B981', avatarIcon: 'face'),
        ],
      );
      final members = await store.groups.watchMembers(group.id).first;
      final carlos = members.firstWhere((m) => m.isDriver);
      final ana = members.firstWhere((m) => !m.isDriver);

      final stdSaved = await store.trips.upsertStandardTrip(
        trip: Trip(
          groupId: group.id,
          tripDate: DateTime(2026, 12, 11),
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil',
          totalCost: 2.34,
          driverMemberId: ana.id,
        ),
        participants: [
          TripParticipant(memberId: carlos.id, leg: TripLeg.both, shareAmount: 1.17),
          TripParticipant(memberId: ana.id, leg: TripLeg.both, shareAmount: 1.17),
        ],
        actorMemberId: carlos.id,
        actorName: 'Carlos',
      );
      expect(stdSaved.driverMemberId, ana.id);

      final specialSaved = await store.trips.createSpecialTrip(
        trip: Trip(
          groupId: group.id,
          tripDate: DateTime(2026, 12, 12),
          mode: TripMode.custom,
          distanceKm: 10.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Manual',
          totalCost: 1.00,
          driverMemberId: ana.id,
          notes: 'Recado',
        ),
        participants: [
          TripParticipant(memberId: ana.id, leg: TripLeg.both, shareAmount: 1.00),
        ],
        actorMemberId: ana.id,
        actorName: 'Ana',
      );
      expect(specialSaved.driverMemberId, ana.id);

      final logs = await store.trips.watchActivityLogs(group.id).first;
      expect(logs.any((l) => l.summary.contains('conduce Ana')), isTrue);

      final restarted = LocalGasGroupStore(prefs);
      addTearDown(restarted.dispose);
      final restoredTrips = await restarted.trips.watchAllTrips(group.id).first;
      expect(restoredTrips, hasLength(2));
      expect(
        restoredTrips.firstWhere((t) => !t.isSpecial).driverMemberId,
        ana.id,
      );
      expect(
        restoredTrips.firstWhere((t) => t.isSpecial).driverMemberId,
        ana.id,
      );

      // Updating back to regular driver sets driverMemberId to null.
      final cleared = await restarted.trips.upsertStandardTrip(
        trip: stdSaved.copyWith(driverMemberId: null),
        participants: stdSaved.participants,
        actorMemberId: carlos.id,
        actorName: 'Carlos',
      );
      expect(cleared.driverMemberId, isNull);
    });

    test('hydrates legacy trips JSON missing driver_member_id key as null', () async {
      final legacyJson =
          '{"version":1,"groups":[],"members":[],"trips":[{"id":"t-legacy","group_id":"g1","trip_date":"2026-12-01","is_special":false,"mode":"round_trip","distance_km":24.0,"fuel_price_per_l":1.5,"fuel_source_label":"Plenoil","total_cost":2.34,"notes":null,"created_by":null,"updated_by":null,"trip_participants":[]}],"monthly_settlements":[],"closed_months":[],"activity_logs":[],"fuel_price_history":[]}';
      final prefs = await createPrefs({
        LocalGasGroupStore.storageKey: legacyJson,
      });
      final store = LocalGasGroupStore(prefs);
      addTearDown(store.dispose);

      final trips = await store.trips.watchAllTrips('g1').first;
      expect(trips, hasLength(1));
      expect(trips.single.id, 't-legacy');
      expect(trips.single.driverMemberId, isNull);
    });

    test('persists consumption_profile across restarts and hydrates legacy groups missing it', () async {
      final legacyGroupsJson =
          '{"version":1,"groups":[{"id":"g-legacy","invite_code":"GAS-111","name":"Legacy Group","base_distance_km":24.0,"consumption_l_per_100km":6.5,"fuel_type":"gasolina95","station_id":null,"station_name":null,"manual_price_override":null,"driver_pin_hash":null}],"members":[],"trips":[],"monthly_settlements":[],"closed_months":[],"activity_logs":[],"fuel_price_history":[]}';
      final prefs = await createPrefs({
        LocalGasGroupStore.storageKey: legacyGroupsJson,
      });
      final store = LocalGasGroupStore(prefs);
      addTearDown(store.dispose);

      final legacyGroup = await store.groups.getGroupById('g-legacy');
      expect(legacyGroup, isNotNull);
      expect(legacyGroup!.consumptionProfile, isNull);
      expect(
        legacyGroup.effectiveConsumptionProfile,
        equals(ConsumptionProfile.defaults),
      );

      final customProfile = ConsumptionProfile.defaults.copyWith(
        airConditioningEnabled: false,
        windowsDownEnabled: false,
        trafficMinutesPerLeg: 8.5,
        scaleWithRiders: true,
      );
      await store.groups.updateGroupConfig(
        legacyGroup.copyWith(consumptionProfile: customProfile),
      );

      final restarted = LocalGasGroupStore(prefs);
      addTearDown(restarted.dispose);

      final restored = await restarted.groups.getGroupById('g-legacy');
      expect(restored?.consumptionProfile, equals(customProfile));
      expect(restored?.effectiveConsumptionProfile, equals(customProfile));
    });
  });
}
