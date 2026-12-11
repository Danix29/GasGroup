import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockGroupRepository extends Mock implements GroupRepository {}

class _MockTripRepository extends Mock implements TripRepository {}

class _MockSettlementRepository extends Mock implements SettlementRepository {}

class _MockFuelPriceService extends Mock implements FuelPriceService {}

void main() {
  const groupId = 'group-1';
  const driverId = 'member-driver';
  const anaId = 'member-ana';

  const sampleGroup = GroupConfig(
    id: groupId,
    inviteCode: 'GAS-429',
    name: 'GasGroup UAH',
    fuelType: FuelType.gasolina95,
    stationId: '1001',
    stationName: 'Plenoil Torrejón',
  );

  const sampleMembers = [
    Member(
      id: driverId,
      groupId: groupId,
      name: 'Carlos',
      role: MemberRole.driver,
      colorHex: '#2563EB',
      avatarIcon: 'directions_car',
    ),
    Member(
      id: anaId,
      groupId: groupId,
      name: 'Ana',
      role: MemberRole.passenger,
      colorHex: '#10B981',
      avatarIcon: 'face',
    ),
  ];

  final sampleTrips = [
    Trip(
      id: 'trip-1',
      groupId: groupId,
      tripDate: DateTime(2026, 12, 11),
      mode: TripMode.roundTrip,
      distanceKm: 24.0,
      fuelPricePerL: 1.5,
      fuelSourceLabel: 'Plenoil Torrejón',
      totalCost: 2.34,
      participants: const [
        TripParticipant(
          id: 'tp-1',
          tripId: 'trip-1',
          memberId: driverId,
          leg: TripLeg.both,
          shareAmount: 1.17,
        ),
        TripParticipant(
          id: 'tp-2',
          tripId: 'trip-1',
          memberId: anaId,
          leg: TripLeg.both,
          shareAmount: 1.17,
        ),
      ],
    ),
  ];

  Future<LocalPrefsStore> createPrefsStore() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return LocalPrefsStore(prefs);
  }

  group('Riverpod providers', () {
    test(
      'local preference & session notifiers read initial values and persist updates',
      () async {
        final store = await createPrefsStore();
        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(displayModeProvider), AppDisplayMode.system);
        expect(container.read(colorThemeProvider), AppColorTheme.minimal);
        expect(container.read(startTabProvider), StartTabPreference.today);
        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(container.read(sessionProvider).isConfigured, isFalse);

        await container
            .read(displayModeProvider.notifier)
            .setDisplayMode(AppDisplayMode.amoled);
        await container
            .read(colorThemeProvider.notifier)
            .setColorTheme(AppColorTheme.neon);
        await container
            .read(startTabProvider.notifier)
            .setStartTab(StartTabPreference.calendar);
        await container
            .read(activeViewRoleOverrideProvider.notifier)
            .setRoleOverride(ActiveViewRole.passenger);
        await container
            .read(sessionProvider.notifier)
            .setSession(groupId: groupId, memberId: driverId);

        expect(store.displayMode, AppDisplayMode.amoled);
        expect(store.colorTheme, AppColorTheme.neon);
        expect(store.startTab, StartTabPreference.calendar);
        expect(store.activeViewRoleOverride, ActiveViewRole.passenger);
        expect(container.read(sessionProvider).isConfigured, isTrue);
        expect(store.activeGroupId, groupId);
        expect(store.activeMemberId, driverId);

        await container.read(sessionProvider.notifier).clearSession();
        expect(container.read(sessionProvider).isConfigured, isFalse);
        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
      },
    );

    test(
      'derived stream, role, fuel, and monthlyBalanceReport providers wire repositories',
      () async {
        final store = await createPrefsStore();
        await store.setActiveGroupId(groupId);
        await store.setActiveMemberId(driverId);

        final groupRepo = _MockGroupRepository();
        final tripRepo = _MockTripRepository();
        final settlementRepo = _MockSettlementRepository();
        final fuelService = _MockFuelPriceService();

        when(() => groupRepo.watchGroup(groupId))
            .thenAnswer((_) => Stream.value(sampleGroup));
        when(() => groupRepo.watchMembers(groupId))
            .thenAnswer((_) => Stream.value(sampleMembers));
        when(() => tripRepo.watchMonthTrips(groupId, '2026-12'))
            .thenAnswer((_) => Stream.value(sampleTrips));
        when(() => settlementRepo.watchSettlements(groupId, '2026-12'))
            .thenAnswer((_) => Stream.value(const <MonthlySettlement>[]));
        when(
          () => fuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: '1001',
          ),
        ).thenAnswer(
          (_) async => FuelFetchResult(
            stations: const [
              FuelStation(
                stationId: '1001',
                name: 'Plenoil Torrejón',
                address: 'Av. Constitución 12',
                municipality: 'Torrejón de Ardoz',
                price: 1.489,
                schedule: '24H',
              ),
            ],
            municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.489},
            isFromCache: false,
            fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
          ),
        );

        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(groupRepo),
            tripRepositoryProvider.overrideWithValue(tripRepo),
            settlementRepositoryProvider.overrideWithValue(settlementRepo),
            fuelPriceServiceProvider.overrideWithValue(fuelService),
          ],
        );
        addTearDown(container.dispose);

        // Keep active subscriptions as widgets do with ref.watch(...) so
        // Riverpod 3.x does not pause StreamProviders on zero-listener read().
        final subs = [
          container.listen(currentGroupProvider, (_, _) {}),
          container.listen(groupMembersProvider, (_, _) {}),
          container.listen(monthTripsProvider('2026-12'), (_, _) {}),
          container.listen(monthSettlementsProvider('2026-12'), (_, _) {}),
          container.listen(liveFuelProvider, (_, _) {}),
        ];
        addTearDown(() {
          for (final sub in subs) {
            sub.close();
          }
        });

        final group = await container.read(currentGroupProvider.future);
        final members = await container.read(groupMembersProvider.future);
        await container.read(monthTripsProvider('2026-12').future);
        await container.read(monthSettlementsProvider('2026-12').future);
        final fuel = await container.read(liveFuelProvider.future);

        expect(group, sampleGroup);
        expect(members, hasLength(2));
        expect(container.read(activeMemberProvider)?.id, driverId);
        expect(container.read(effectiveViewRoleProvider), ActiveViewRole.driver);
        expect(fuel.stations.first.price, 1.489);

        final reportAsync = container.read(monthlyBalanceReportProvider('2026-12'));
        expect(reportAsync.hasValue, isTrue);
        final report = reportAsync.requireValue;
        expect(report.totalTrips, 1);
        expect(report.totalCarSpend, 2.34);
        expect(report.memberBalances.single.member.id, anaId);
        expect(report.memberBalances.single.totalOwed, 1.17);

        await container
            .read(activeViewRoleOverrideProvider.notifier)
            .setRoleOverride(ActiveViewRole.passenger);
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );
      },
    );

    test('date and yearMonth notifiers step cleanly across month boundaries', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(selectedTodayDateProvider.notifier).setDate(
            DateTime(2026, 12, 1, 18, 45),
          );
      expect(container.read(selectedTodayDateProvider), DateTime(2026, 12, 1));

      container.read(selectedTodayDateProvider.notifier).stepDays(-1);
      expect(container.read(selectedTodayDateProvider), DateTime(2026, 11, 30));

      container.read(selectedYearMonthProvider.notifier).setYearMonth('2026-01');
      container.read(selectedYearMonthProvider.notifier).stepMonths(-1);
      expect(container.read(selectedYearMonthProvider), '2025-12');

      container.read(selectedYearMonthProvider.notifier).stepMonths(1);
      expect(container.read(selectedYearMonthProvider), '2026-01');
    });
  });
}
