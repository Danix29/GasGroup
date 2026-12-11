import 'dart:async';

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
  setUpAll(() {
    registerFallbackValue(FuelType.gasolina95);
  });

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
        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
        expect(store.activeViewRoleOverride, isNull);
      },
    );

    test(
      'SessionNotifier clears activeViewRoleOverrideProvider on clearSession and on group change in setSession',
      () async {
        final store = await createPrefsStore();
        await store.setActiveGroupId(groupId);
        await store.setActiveMemberId(driverId);
        await store.setActiveViewRoleOverride(ActiveViewRole.passenger);

        final groupRepo = _MockGroupRepository();
        when(() => groupRepo.watchGroup(any()))
            .thenAnswer((_) => Stream.value(sampleGroup));
        when(() => groupRepo.watchMembers(any()))
            .thenAnswer((_) => Stream.value(sampleMembers));

        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(groupRepo),
          ],
        );
        addTearDown(container.dispose);

        final roleChanges = <ActiveViewRole?>[];
        final sub = container.listen(
          activeViewRoleOverrideProvider,
          (_, next) => roleChanges.add(next),
          fireImmediately: true,
        );
        final memberSub = container.listen(groupMembersProvider, (_, _) {});
        addTearDown(() {
          sub.close();
          memberSub.close();
        });

        await container.read(groupMembersProvider.future);
        expect(
          container.read(activeViewRoleOverrideProvider),
          ActiveViewRole.passenger,
        );
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );

        // Switching groups resets the override both in memory and LocalPrefsStore.
        await container
            .read(sessionProvider.notifier)
            .setSession(groupId: 'group-2', memberId: driverId);

        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(store.activeViewRoleOverride, isNull);
        expect(container.read(effectiveViewRoleProvider), ActiveViewRole.driver);
        expect(roleChanges.last, isNull);

        // Re-apply an override and verify clearSession resets in memory too.
        await container
            .read(activeViewRoleOverrideProvider.notifier)
            .setRoleOverride(ActiveViewRole.passenger);
        expect(
          container.read(activeViewRoleOverrideProvider),
          ActiveViewRole.passenger,
        );

        await container.read(sessionProvider.notifier).clearSession();
        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(store.activeViewRoleOverride, isNull);
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );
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

    test(
      'liveFuelProvider does not fetch gasolina95 while currentGroupProvider is loading a gasoleoA group',
      () async {
        final store = await createPrefsStore();
        const dieselGroupId = 'group-diesel';
        await store.setActiveGroupId(dieselGroupId);
        await store.setActiveMemberId(driverId);

        final groupController = StreamController<GroupConfig?>();
        addTearDown(groupController.close);

        final groupRepo = _MockGroupRepository();
        final fuelService = _MockFuelPriceService();

        when(() => groupRepo.watchGroup(dieselGroupId))
            .thenAnswer((_) => groupController.stream);
        when(
          () => fuelService.fetchMadridStations(
            fuelType: FuelType.gasoleoA,
            selectedStationId: '2002',
          ),
        ).thenAnswer(
          (_) async => FuelFetchResult(
            stations: const [
              FuelStation(
                stationId: '2002',
                name: 'Repsol Alcalá',
                address: 'Vía Complutense 44',
                municipality: 'Alcalá de Henares',
                price: 1.429,
                schedule: '24H',
              ),
            ],
            municipalityAverages: const {'ALCALÁ DE HENARES': 1.429},
            isFromCache: false,
            fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
          ),
        );

        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(groupRepo),
            fuelPriceServiceProvider.overrideWithValue(fuelService),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(liveFuelProvider, (_, _) {});
        addTearDown(sub.close);

        final fuelFuture = container.read(liveFuelProvider.future);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Must not call fetchMadridStations with default gasolina95 while loading.
        verifyNever(
          () => fuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: any(named: 'selectedStationId'),
          ),
        );
        verifyNever(
          () => fuelService.fetchMadridStations(
            fuelType: any(named: 'fuelType'),
            selectedStationId: any(named: 'selectedStationId'),
          ),
        );

        groupController.add(
          const GroupConfig(
            id: dieselGroupId,
            inviteCode: 'GAS-777',
            name: 'Grupo Diésel',
            fuelType: FuelType.gasoleoA,
            stationId: '2002',
            stationName: 'Repsol Alcalá',
          ),
        );

        final result = await fuelFuture;
        expect(result.stations.single.stationId, '2002');
        expect(result.stations.single.price, 1.429);

        verifyNever(
          () => fuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: any(named: 'selectedStationId'),
          ),
        );
        verify(
          () => fuelService.fetchMadridStations(
            fuelType: FuelType.gasoleoA,
            selectedStationId: '2002',
          ),
        ).called(1);
      },
    );

    test(
      'liveFuelProvider immediately fetches defaults during onboarding and on offline startup error',
      () async {
        // Onboarding: groupId == null fetches gasolina95 immediately.
        final onboardingStore = await createPrefsStore();
        final onboardingFuelService = _MockFuelPriceService();
        final fallbackResult = FuelFetchResult(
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
          isFromCache: true,
          fetchedAt: DateTime.utc(2026, 12, 11, 9, 0),
        );
        when(
          () => onboardingFuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: null,
          ),
        ).thenAnswer((_) async => fallbackResult);

        final onboardingContainer = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(onboardingStore),
            fuelPriceServiceProvider.overrideWithValue(onboardingFuelService),
          ],
        );
        addTearDown(onboardingContainer.dispose);

        final onboardingSub =
            onboardingContainer.listen(liveFuelProvider, (_, _) {});
        addTearDown(onboardingSub.close);

        final onboardingFuel =
            await onboardingContainer.read(liveFuelProvider.future);
        expect(onboardingFuel.isFromCache, isTrue);
        verify(
          () => onboardingFuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: null,
          ),
        ).called(1);

        // Offline startup error: currentGroupProvider hasError proceeds immediately.
        final offlineStore = await createPrefsStore();
        await offlineStore.setActiveGroupId(groupId);
        await offlineStore.setActiveMemberId(driverId);

        final offlineGroupRepo = _MockGroupRepository();
        final offlineFuelService = _MockFuelPriceService();
        when(() => offlineGroupRepo.watchGroup(groupId))
            .thenAnswer((_) => Stream<GroupConfig?>.error(Exception('offline')));
        when(
          () => offlineFuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: null,
          ),
        ).thenAnswer((_) async => fallbackResult);

        final offlineContainer = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(offlineStore),
            groupRepositoryProvider.overrideWithValue(offlineGroupRepo),
            fuelPriceServiceProvider.overrideWithValue(offlineFuelService),
          ],
        );
        addTearDown(offlineContainer.dispose);

        final groupSub =
            offlineContainer.listen(currentGroupProvider, (_, _) {});
        addTearDown(groupSub.close);
        await Future<void>.delayed(Duration.zero);
        expect(offlineContainer.read(currentGroupProvider).hasError, isTrue);

        final fuelSub = offlineContainer.listen(liveFuelProvider, (_, _) {});
        addTearDown(fuelSub.close);
        final offlineFuel =
            await offlineContainer.read(liveFuelProvider.future);
        expect(offlineFuel.isFromCache, isTrue);
        verify(
          () => offlineFuelService.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: null,
          ),
        ).called(1);

        // Also verify starting liveFuelProvider while group is loading and then
        // receiving a stream error resolves immediately without blocking on retries.
        final loadingErrorController = StreamController<GroupConfig?>();
        addTearDown(loadingErrorController.close);
        final loadingErrorRepo = _MockGroupRepository();
        final loadingErrorFuel = _MockFuelPriceService();
        when(() => loadingErrorRepo.watchGroup(groupId))
            .thenAnswer((_) => loadingErrorController.stream);
        when(
          () => loadingErrorFuel.fetchMadridStations(
            fuelType: FuelType.gasolina95,
            selectedStationId: null,
          ),
        ).thenAnswer((_) async => fallbackResult);

        final loadingErrorContainer = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(offlineStore),
            groupRepositoryProvider.overrideWithValue(loadingErrorRepo),
            fuelPriceServiceProvider.overrideWithValue(loadingErrorFuel),
          ],
        );
        addTearDown(loadingErrorContainer.dispose);

        final loadingErrorSub =
            loadingErrorContainer.listen(liveFuelProvider, (_, _) {});
        addTearDown(loadingErrorSub.close);
        final loadingErrorFuture =
            loadingErrorContainer.read(liveFuelProvider.future);
        await Future<void>.delayed(Duration.zero);

        loadingErrorController.addError(Exception('offline'));
        final recoveredFallback =
            await loadingErrorFuture.timeout(const Duration(seconds: 2));
        expect(recoveredFallback.isFromCache, isTrue);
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

    test(
      'effectiveViewRoleProvider never escalates a non-driver to driver via activeViewRoleOverrideProvider',
      () async {
        final store = await createPrefsStore();
        await store.setActiveGroupId(groupId);
        await store.setActiveMemberId(anaId);

        final groupRepo = _MockGroupRepository();
        when(() => groupRepo.watchGroup(groupId))
            .thenAnswer((_) => Stream.value(sampleGroup));
        when(() => groupRepo.watchMembers(groupId))
            .thenAnswer((_) => Stream.value(sampleMembers));

        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(groupRepo),
          ],
        );
        addTearDown(container.dispose);

        final memberSub = container.listen(groupMembersProvider, (_, _) {});
        addTearDown(memberSub.close);
        await container.read(groupMembersProvider.future);

        expect(container.read(activeMemberProvider)?.id, anaId);
        expect(container.read(activeMemberProvider)?.isDriver, isFalse);
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );

        // Attempting to force a driver override while logged in as passenger is ignored.
        await container
            .read(activeViewRoleOverrideProvider.notifier)
            .setRoleOverride(ActiveViewRole.driver);
        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(store.activeViewRoleOverride, isNull);
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );

        // Even if a stale/forged driver override exists in LocalPrefsStore,
        // effectiveViewRoleProvider still constrains non-drivers to passenger.
        await store.setActiveViewRoleOverride(ActiveViewRole.driver);
        container.invalidate(activeViewRoleOverrideProvider);
        expect(
          container.read(activeViewRoleOverrideProvider),
          ActiveViewRole.driver,
        );
        expect(
          container.read(effectiveViewRoleProvider),
          ActiveViewRole.passenger,
        );
      },
    );

    test(
      'fuelApiUrlProvider wires EdgeFuelPriceService cleanly and SessionNotifier.setActiveMember resets view role override',
      () async {
        final store = await createPrefsStore();
        await store.setActiveGroupId(groupId);
        await store.setActiveMemberId(driverId);
        await store.setActiveViewRoleOverride(ActiveViewRole.passenger);

        final container = ProviderContainer(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            fuelApiUrlProvider.overrideWithValue(
              'https://gasgroup-fuel.gasgroup-dani.workers.dev',
            ),
          ],
        );
        addTearDown(container.dispose);

        final service = container.read(fuelPriceServiceProvider);
        expect(service, isA<EdgeFuelPriceService>());
        expect(
          container.read(activeViewRoleOverrideProvider),
          ActiveViewRole.passenger,
        );

        await container.read(sessionProvider.notifier).setActiveMember(anaId);
        expect(store.activeMemberId, anaId);
        expect(container.read(activeViewRoleOverrideProvider), isNull);
        expect(store.activeViewRoleOverride, isNull);
      },
    );
  });
}
