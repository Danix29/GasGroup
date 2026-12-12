import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/features/profile/member_profile_sheet.dart';
import 'package:gasgroup/features/today/fuel_banner.dart';
import 'package:gasgroup/features/today/monthly_glance_card.dart';
import 'package:gasgroup/features/today/special_trip_sheet.dart';
import 'package:gasgroup/features/today/today_screen.dart';
import 'package:gasgroup/features/today/today_shared_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  _FakeGroupRepository({
    required this.group,
    required this.members,
  });

  GroupConfig group;
  List<Member> members;
  bool failWatchGroup = false;
  final _groupController = StreamController<GroupConfig?>.broadcast();
  final _membersController = StreamController<List<Member>>.broadcast();

  void dispose() {
    _groupController.close();
    _membersController.close();
  }

  @override
  Stream<GroupConfig?> watchGroup(String groupId) {
    Future<void>.microtask(() {
      if (!_groupController.isClosed) {
        if (failWatchGroup) {
          _groupController.addError(Exception('offline'));
        } else {
          _groupController.add(group.id == groupId ? group : null);
        }
      }
    });
    return _groupController.stream;
  }

  @override
  Stream<List<Member>> watchMembers(String groupId) {
    Future<void>.microtask(() {
      if (!_membersController.isClosed) {
        _membersController.add(
          group.id == groupId ? List<Member>.unmodifiable(members) : const [],
        );
      }
    });
    return _membersController.stream;
  }

  @override
  Future<GroupConfig?> getGroupById(String groupId) async =>
      group.id == groupId ? group : null;

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async => null;

  @override
  Future<GroupConfig> createGroup({
    required String name,
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required FuelType fuelType,
    required String driverName,
    required String driverColorHex,
    required String driverAvatarIcon,
    required List<({String name, String colorHex, String avatarIcon})>
        initialFriends,
    String? driverPinHash,
    String? groupId,
    ConsumptionProfile? consumptionProfile,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {
    group = config;
    if (!_groupController.isClosed) {
      _groupController.add(group);
    }
  }

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> updateMember(Member member) => throw UnimplementedError();

  @override
  Future<void> setMemberArchived(String memberId, {required bool archived}) =>
      throw UnimplementedError();
}

class _FakeTripRepository implements TripRepository {
  _FakeTripRepository({
    List<Trip> initialTrips = const [],
    Set<String> closedMonths = const {},
    this.failWatchMonthTrips = false,
  })  : _trips = List<Trip>.from(initialTrips),
        _closedMonths = Set<String>.from(closedMonths);

  final List<Trip> _trips;
  final Set<String> _closedMonths;
  bool failWatchMonthTrips;
  final Map<String, StreamController<List<Trip>>> _monthControllers = {};
  final List<Trip> upsertedStandardTrips = [];
  final List<Trip> createdSpecialTrips = [];
  final List<Trip> updatedTrips = [];
  int _seq = 100;

  void dispose() {
    for (final c in _monthControllers.values) {
      c.close();
    }
  }

  List<Trip> _tripsForMonth(String yearMonth) {
    return _trips
        .where((t) => t.yearMonth == yearMonth)
        .toList(growable: false);
  }

  void _emitMonth(String yearMonth) {
    final controller = _monthControllers[yearMonth];
    if (controller != null && !controller.isClosed) {
      controller.add(_tripsForMonth(yearMonth));
    }
  }

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) {
    final controller = _monthControllers.putIfAbsent(
      yearMonth,
      () => StreamController<List<Trip>>.broadcast(),
    );
    Future<void>.microtask(() {
      if (!controller.isClosed) {
        if (failWatchMonthTrips) {
          controller.addError(Exception('trips offline'));
        } else {
          controller.add(_tripsForMonth(yearMonth));
        }
      }
    });
    return controller.stream;
  }

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) =>
      Stream.value(List<Trip>.unmodifiable(_trips));

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    if (_closedMonths.contains(trip.yearMonth)) {
      throw MonthClosedException(trip.yearMonth);
    }

    final existingIdx = _trips.indexWhere(
      (t) =>
          !t.isSpecial &&
          t.tripDate.year == trip.tripDate.year &&
          t.tripDate.month == trip.tripDate.month &&
          t.tripDate.day == trip.tripDate.day,
    );

    final id = existingIdx >= 0
        ? _trips[existingIdx].id
        : (trip.id.isNotEmpty ? trip.id : 'trip-${++_seq}');

    final saved = trip.copyWith(
      id: id,
      isSpecial: false,
      participants: participants
          .map((p) => p.copyWith(tripId: id))
          .toList(growable: false),
      updatedAt: DateTime.utc(2026, 12, 11, 14, 0),
    );

    if (existingIdx >= 0) {
      _trips[existingIdx] = saved;
    } else {
      _trips.add(saved);
    }
    upsertedStandardTrips.add(saved);
    _emitMonth(saved.yearMonth);
    return saved;
  }

  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    if (_closedMonths.contains(trip.yearMonth)) {
      throw MonthClosedException(trip.yearMonth);
    }

    final id = 'special-${++_seq}';
    final saved = trip.copyWith(
      id: id,
      isSpecial: true,
      participants: participants
          .map((p) => p.copyWith(tripId: id))
          .toList(growable: false),
      updatedAt: DateTime.utc(2026, 12, 11, 15, 0),
    );
    _trips.add(saved);
    createdSpecialTrips.add(saved);
    _emitMonth(saved.yearMonth);
    return saved;
  }

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    if (_closedMonths.contains(trip.yearMonth)) {
      throw MonthClosedException(trip.yearMonth);
    }

    final idx = _trips.indexWhere((t) => t.id == trip.id);
    final saved = trip.copyWith(
      participants: participants
          .map((p) => p.copyWith(tripId: trip.id))
          .toList(growable: false),
      updatedAt: DateTime.utc(2026, 12, 11, 16, 0),
    );
    if (idx >= 0) {
      _trips[idx] = saved;
    } else {
      _trips.add(saved);
    }
    updatedTrips.add(saved);
    _emitMonth(saved.yearMonth);
    return saved;
  }

  @override
  Future<void> deleteTrip({
    required String groupId,
    required String tripId,
    required String yearMonth,
    required String actorMemberId,
    required String actorName,
    required String tripSummary,
  }) async {
    if (_closedMonths.contains(yearMonth)) {
      throw MonthClosedException(yearMonth);
    }
    _trips.removeWhere((t) => t.id == tripId);
    _emitMonth(yearMonth);
  }

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) =>
      Stream.value(const <ActivityLogEntry>[]);
}

class _FakeSettlementRepository implements SettlementRepository {
  _FakeSettlementRepository({
    this.closedMonths = const {},
    this.settlements = const [],
    this.fuelHistory = const [],
  });

  final Set<String> closedMonths;
  final List<MonthlySettlement> settlements;
  final List<FuelPriceSnapshot> fuelHistory;

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) =>
      Stream.value(closedMonths);

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) =>
      Stream.value(
        settlements
            .where((s) => s.yearMonth == yearMonth)
            .toList(growable: false),
      );

  @override
  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  }) async =>
      fuelHistory;

  @override
  Future<void> setMemberPaid({
    required String groupId,
    required String yearMonth,
    required String memberId,
    required bool isPaid,
    required double paidAmount,
  }) async {}

  @override
  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  }) async {}
}

class _FakeFuelPriceService implements FuelPriceService {
  _FakeFuelPriceService({
    this.result,
    this.error,
  });

  final FuelFetchResult? result;
  final Object? error;

  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  }) async {
    if (error != null) throw error!;
    return result ??
        FuelFetchResult(
          stations: const [
            FuelStation(
              stationId: '1001',
              name: 'Plenoil Torrejón',
              address: 'Av. Constitución 12',
              municipality: 'TORREJÓN DE ARDOZ',
              price: 1.500,
              schedule: '24H',
            ),
          ],
          municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.500},
          isFromCache: false,
          fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
        );
  }
}

void main() {
  const groupId = 'group-1';
  const driverId = 'm-carlos';
  const anaId = 'm-ana';
  const hugoId = 'm-hugo';
  const leoId = 'm-leo';
  const archivedId = 'm-marta';

  final targetDate = DateTime(2026, 12, 11);

  const sampleGroup = GroupConfig(
    id: groupId,
    inviteCode: 'GAS-429',
    name: 'GasGroup UAH',
    baseDistanceKm: 24.0,
    consumptionLPer100Km: 6.5,
    fuelType: FuelType.gasolina95,
    stationId: '1001',
    stationName: 'Plenoil Torrejón',
  );

  final sampleMembers = <Member>[
    const Member(
      id: driverId,
      groupId: groupId,
      name: 'Carlos',
      role: MemberRole.driver,
      colorHex: '#2563EB',
      avatarIcon: 'directions_car',
      isActive: true,
    ),
    const Member(
      id: anaId,
      groupId: groupId,
      name: 'Ana',
      role: MemberRole.passenger,
      colorHex: '#10B981',
      avatarIcon: 'face',
      isActive: true,
    ),
    const Member(
      id: hugoId,
      groupId: groupId,
      name: 'Hugo',
      role: MemberRole.passenger,
      colorHex: '#F59E0B',
      avatarIcon: 'school',
      isActive: true,
    ),
    const Member(
      id: leoId,
      groupId: groupId,
      name: 'Leo',
      role: MemberRole.passenger,
      colorHex: '#EC4899',
      avatarIcon: 'bolt',
      isActive: true,
    ),
    Member(
      id: archivedId,
      groupId: groupId,
      name: 'Marta Archivada',
      role: MemberRole.passenger,
      colorHex: '#8B5CF6',
      avatarIcon: 'person',
      isActive: false,
      archivedAt: DateTime.utc(2026, 11, 15),
    ),
  ];

  Future<Widget> buildTodayTestApp({
    required _FakeGroupRepository groupRepo,
    required _FakeTripRepository tripRepo,
    required _FakeSettlementRepository settlementRepo,
    required _FakeFuelPriceService fuelService,
    String activeMemberId = driverId,
    ActiveViewRole? viewRoleOverride,
    DateTime? selectedDate,
    AppDisplayMode displayMode = AppDisplayMode.light,
  }) async {
    SharedPreferences.setMockInitialValues({
      'gasgroup.active_group_id': groupRepo.group.id,
      'gasgroup.active_member_id': activeMemberId,
      if (viewRoleOverride != null)
        'gasgroup.active_view_role_override': viewRoleOverride.key,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LocalPrefsStore(prefs);

    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        localPrefsStoreProvider.overrideWithValue(store),
        groupRepositoryProvider.overrideWithValue(groupRepo),
        tripRepositoryProvider.overrideWithValue(tripRepo),
        settlementRepositoryProvider.overrideWithValue(settlementRepo),
        fuelPriceServiceProvider.overrideWithValue(fuelService),
      ],
      child: _InitialDateBootstrapper(
        initialDate: selectedDate ?? targetDate,
        child: MaterialApp(
          theme: ThemeEngine.buildTheme(
            colorTheme: AppColorTheme.minimal,
            displayMode: displayMode,
            platformBrightness: Brightness.light,
          ),
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
  }

  group('TodayScreen & Components', () {
    testWidgets(
      'displays live fuel pill (€/L + station name + cached badge) and still allows saving when liveFuelProvider errors',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        final settlementRepo = _FakeSettlementRepository(
          fuelHistory: [
            FuelPriceSnapshot(
              stationId: '1001',
              fuelType: FuelType.gasolina95,
              price: 1.520,
              recordedDate: DateTime(2026, 12, 10),
            ),
          ],
        );
        final cachedFuelService = _FakeFuelPriceService(
          result: FuelFetchResult(
            stations: const [
              FuelStation(
                stationId: '1001',
                name: 'Plenoil Torrejón',
                address: 'Av. Constitución 12',
                municipality: 'TORREJÓN DE ARDOZ',
                price: 1.489,
                schedule: '24H',
              ),
            ],
            municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.489},
            isFromCache: true,
            fetchedAt: DateTime.utc(2026, 12, 11, 9, 0),
          ),
        );
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            fuelService: cachedFuelService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FuelBanner), findsOneWidget);
        expect(find.text('Plenoil Torrejón'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FuelBanner),
            matching: find.text('1,489 €/L'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Caché'), findsOneWidget);
        expect(find.textContaining('↓'), findsOneWidget);

        // Now simulate a fuel API failure with zero cache and verify saving still works.
        final errorGroupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final errorTripRepo = _FakeTripRepository();
        final failingFuelService = _FakeFuelPriceService(
          error: const FuelPriceUnavailableException(),
        );
        addTearDown(() {
          errorGroupRepo.dispose();
          errorTripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: errorGroupRepo,
            tripRepo: errorTripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: failingFuelService,
          ),
        );
        await tester.pumpAndSettle();

        // Tap FuelBanner to enter a quick one-off price for this trip.
        await tester.tap(find.byType(FuelBanner));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).first, '1.50');
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(FuelBanner),
            matching: find.text('1,500 €/L'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(FuelBanner),
            matching: find.text('Manual'),
          ),
          findsOneWidget,
        );

        final saveBtn = find.text('Guardar viaje');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(errorTripRepo.upsertedStandardTrips, hasLength(1));
        expect(errorTripRepo.upsertedStandardTrips.single.fuelPricePerL, 1.50);
        expect(errorTripRepo.upsertedStandardTrips.single.totalCost, 3.1591);
      },
    );

    testWidgets(
      'renders only active members in selectable chips and hides archived members',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Carlos'), findsWidgets);
        expect(find.text('Ana'), findsWidgets);
        expect(find.text('Hugo'), findsWidgets);
        expect(find.text('Leo'), findsWidgets);
        expect(find.text('Marta Archivada'), findsNothing);
      },
    );

    testWidgets(
      'preloads existing standard trip on selectedDate and shows "Actualizar viaje"',
      (tester) async {
        final existingTrip = Trip(
          id: 'trip-existing',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: false,
          mode: TripMode.outbound,
          distanceKm: 12.0,
          fuelPricePerL: 1.450,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 1.131,
          participants: const [
            TripParticipant(
              id: 'tp-1',
              tripId: 'trip-existing',
              memberId: driverId,
              leg: TripLeg.outbound,
              shareAmount: 0.5655,
            ),
            TripParticipant(
              id: 'tp-2',
              tripId: 'trip-existing',
              memberId: anaId,
              leg: TripLeg.outbound,
              shareAmount: 0.5655,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingTrip]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Viaje estándar (guardado)'), findsOneWidget);
        expect(find.text('Actualizar viaje'), findsOneWidget);
        expect(find.text('Guardar viaje'), findsNothing);
        expect(find.textContaining('1,53 €'), findsWidgets);

        final updateBtn = find.text('Actualizar viaje');
        await tester.ensureVisible(updateBtn);
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final updated = tripRepo.upsertedStandardTrips.single;
        expect(updated.mode, TripMode.outbound);
        expect(updated.fuelPricePerL, 1.450);
        expect(
          updated.participants.map((p) => p.memberId).toList(),
          [driverId, anaId],
        );
      },
    );

    testWidgets(
      'toggling "Separar ida y vuelta por persona" reveals Ida/Vuelta rows and updates live cost preview via TripCostCalculator',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        // Initially symmetric round trip with 4 people at 1.500 €/L -> 3.16 € total, 0.79 € / person.
        expect(find.textContaining('3,16 €'), findsWidgets);
        expect(find.text('Ida'), findsNothing);
        expect(find.text('Vuelta'), findsNothing);

        final splitToggle = find.text('Separar ida y vuelta por persona');
        await tester.ensureVisible(splitToggle);
        await tester.tap(splitToggle);
        await tester.pumpAndSettle();

        // Two distinct rows: Ida and Vuelta appear.
        expect(find.text('Ida'), findsOneWidget);
        expect(find.text('Vuelta'), findsOneWidget);

        // Deselect Leo from Vuelta (the second Leo chip).
        final leoChips = find.descendant(
          of: find.byType(MemberChipSelector),
          matching: find.text('Leo'),
        );
        expect(leoChips, findsNWidgets(2));
        await tester.ensureVisible(leoChips.last);
        await tester.tap(leoChips.last);
        await tester.pumpAndSettle();

        // Asymmetric shares (3.1591 total): Carlos/Ana/Hugo = 0.9214 (0,92 €), Leo = 0.3949 (0,39 €).
        expect(find.textContaining('0,92 €'), findsWidgets);
        expect(find.textContaining('0,39 €'), findsOneWidget);

        final saveBtn = find.text('Guardar viaje');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final saved = tripRepo.upsertedStandardTrips.single;
        final leoParticipant =
            saved.participants.firstWhere((p) => p.memberId == leoId);
        expect(leoParticipant.leg, TripLeg.outbound);
        expect(leoParticipant.shareAmount, 0.3949);
      },
    );

    testWidgets(
      'tapping "+ Especial" opens SpecialTripSheet and saves an isSpecial == true trip',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ Especial'));
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsOneWidget);
        expect(find.text('Por kilómetros'), findsOneWidget);
        expect(find.text('Coste fijo (€)'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Concepto o nota (opcional)'),
          'Examen tarde',
        );

        await tester.tap(find.text('Coste fijo (€)'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Importe total (€)'),
          '8.00',
        );
        await tester.pumpAndSettle();

        final saveSpecialBtn = find.text('Guardar viaje especial');
        await tester.ensureVisible(saveSpecialBtn);
        await tester.tap(saveSpecialBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsNothing);
        expect(tripRepo.createdSpecialTrips, hasLength(1));
        final savedSpecial = tripRepo.createdSpecialTrips.single;
        expect(savedSpecial.isSpecial, isTrue);
        expect(savedSpecial.mode, TripMode.custom);
        expect(savedSpecial.notes, 'Examen tarde');
        expect(savedSpecial.totalCost, 8.0);
        expect(find.text('Viajes especiales hoy (1)'), findsOneWidget);
        expect(find.text('Examen tarde'), findsOneWidget);
      },
    );

    testWidgets(
      'MonthlyGlanceCard shows "Te deben" in driver role and "Tu acumulado" in passenger role',
      (tester) async {
        final existingTrip = Trip(
          id: 'trip-dec',
          groupId: groupId,
          tripDate: targetDate,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 2.34,
          participants: const [
            TripParticipant(
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingTrip]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        // 1) Driver perspective
        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: driverId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(MonthlyGlanceCard), findsOneWidget);
        expect(find.text('Vista Conductor'), findsOneWidget);
        expect(find.text('Resumen de Diciembre'), findsOneWidget);
        expect(find.textContaining('Te deben'), findsOneWidget);
        expect(find.textContaining('1,17 €'), findsWidgets);

        // 2) Passenger perspective (Ana)
        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: anaId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Vista Pasajero'), findsOneWidget);
        expect(find.text('Tu acumulado en Diciembre'), findsOneWidget);
        expect(find.text('Pendiente'), findsOneWidget);
        expect(find.textContaining('1,17 €'), findsWidgets);
      },
    );

    testWidgets(
      'closed month disables save CTA and displays "Mes cerrado"',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(closedMonths: {'2026-12'});
        final settlementRepo =
            _FakeSettlementRepository(closedMonths: {'2026-12'});
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Mes cerrado'), findsOneWidget);

        final saveFinder = find.widgetWithText(FilledButton, 'Guardar viaje');
        expect(saveFinder, findsOneWidget);
        final saveButton = tester.widget<FilledButton>(saveFinder);
        expect(saveButton.onPressed, isNull);
        expect(tripRepo.upsertedStandardTrips, isEmpty);
      },
    );

    testWidgets(
      'MonthlyGlanceCard shows Pagado and Ajuste +X,XX € pills for settled passenger',
      (tester) async {
        final existingTrip = Trip(
          id: 'trip-dec',
          groupId: groupId,
          tripDate: targetDate,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 2.34,
          participants: const [
            TripParticipant(
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingTrip]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        // Exact paid
        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(
              settlements: const [
                MonthlySettlement(
                  id: 's-1',
                  groupId: groupId,
                  yearMonth: '2026-12',
                  memberId: anaId,
                  isPaid: true,
                  paidAmount: 1.17,
                ),
              ],
            ),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: anaId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pagado'), findsOneWidget);
        expect(find.textContaining('Ahorro vs ir solo: 1,17 €'), findsOneWidget);

        // Post-payment positive adjustment (+0,67 €)
        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(
              settlements: const [
                MonthlySettlement(
                  id: 's-1',
                  groupId: groupId,
                  yearMonth: '2026-12',
                  memberId: anaId,
                  isPaid: true,
                  paidAmount: 0.50,
                ),
              ],
            ),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: anaId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ajuste +0,67 €'), findsOneWidget);
      },
    );

    testWidgets(
      'handles solo driver preview, empty asymmetric leg validation, and date stepper across days',
      (tester) async {
        final dec10Trip = Trip(
          id: 'trip-dec10',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 10),
          mode: TripMode.returnOnly,
          distanceKm: 12.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 1.17,
          participants: const [
            TripParticipant(
              memberId: driverId,
              leg: TripLeg.returnOnly,
              shareAmount: 1.17,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [dec10Trip]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        // Deselect Ana, Hugo, Leo -> Solo driver
        await tester.tap(
          find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text('Ana'),
          ).first,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text('Hugo'),
          ).first,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text('Leo'),
          ).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Solo conductor · 0,00 € a amigos'), findsOneWidget);

        // Toggle asymmetric split: Carlos is locked as trip driver so tapping him in Vuelta keeps him selected.
        final splitToggle = find.text('Separar ida y vuelta por persona');
        await tester.ensureVisible(splitToggle);
        await tester.tap(splitToggle);
        await tester.pumpAndSettle();

        final carlosVuelta = find.descendant(
          of: find.byType(MemberChipSelector),
          matching: find.text('Carlos'),
        ).last;
        await tester.ensureVisible(carlosVuelta);
        await tester.tap(carlosVuelta);
        await tester.pumpAndSettle();

        expect(find.text('Solo conductor · 0,00 € a amigos'), findsOneWidget);
        final saveBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Guardar viaje'),
        );
        expect(saveBtn.onPressed, isNotNull);

        // Step to previous day (Dec 10) where a trip exists
        await tester.ensureVisible(find.byTooltip('Día anterior'));
        await tester.tap(find.byTooltip('Día anterior'));
        await tester.pumpAndSettle();

        expect(find.text('Viaje estándar (guardado)'), findsOneWidget);
        expect(find.text('Actualizar viaje'), findsOneWidget);
        expect(find.text('Solo conductor · 0,00 € a amigos'), findsOneWidget);
      },
    );

    testWidgets(
      'editing an existing special trip updates it and renders cleanly on 360px AMOLED mobile viewport',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final existingSpecial = Trip(
          id: 'special-1',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: true,
          mode: TripMode.custom,
          distanceKm: 15.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 1.4625,
          notes: 'Tutoría',
          participants: const [
            TripParticipant(
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 0.7313,
            ),
            TripParticipant(
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 0.7313,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingSpecial]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
            displayMode: AppDisplayMode.amoled,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Viajes especiales hoy (1)'), findsOneWidget);
        final specialCard = find.text('Tutoría');
        await tester.ensureVisible(specialCard);
        await tester.tap(specialCard);
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsOneWidget);
        expect(find.text('Editar viaje especial'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Concepto o nota (opcional)'),
          'Tutoría ampliada',
        );
        await tester.ensureVisible(find.text('Actualizar viaje especial'));
        await tester.tap(find.text('Actualizar viaje especial'));
        await tester.pumpAndSettle();

        expect(tripRepo.updatedTrips, hasLength(1));
        expect(tripRepo.updatedTrips.single.notes, 'Tutoría ampliada');
        expect(find.text('Tutoría ampliada'), findsOneWidget);
      },
    );

    testWidgets(
      'syncs leg selections across SegmentedButton transitions after asymmetric split with empty Vuelta',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        // Enable asymmetric split and deselect passengers from Vuelta while driver stays locked.
        final splitToggle = find.text('Separar ida y vuelta por persona');
        await tester.ensureVisible(splitToggle);
        await tester.tap(splitToggle);
        await tester.pumpAndSettle();

        for (final name in ['Carlos', 'Ana', 'Hugo', 'Leo']) {
          final chip = find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text(name),
          ).last;
          await tester.ensureVisible(chip);
          await tester.tap(chip);
          await tester.pumpAndSettle();
        }

        // Carlos remained locked in Vuelta, so asymmetric shares appear (Carlos 1,97 €, others 0,39 €).
        expect(find.text('Reparto asimétrico por trayecto'), findsOneWidget);
        expect(find.textContaining('1,97 €'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Guardar viaje'),
              )
              .onPressed,
          isNotNull,
        );

        // Switch to Solo ida, then back to Ida y vuelta -> symmetric again.
        await tester.ensureVisible(find.text('Solo ida'));
        await tester.tap(find.text('Solo ida'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Selecciona al menos una persona'),
          findsNothing,
        );
        expect(find.text('0,39 € / pers.'), findsOneWidget);

        await tester.ensureVisible(find.text('Ida y vuelta'));
        await tester.tap(find.text('Ida y vuelta'));
        await tester.pumpAndSettle();

        expect(find.text('Vuelta'), findsNothing);
        expect(
          find.textContaining('Selecciona al menos una persona'),
          findsNothing,
        );
        expect(find.text('Reparto equitativo (4 personas)'), findsOneWidget);
        expect(find.text('0,79 € / pers.'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Guardar viaje'),
              )
              .onPressed,
          isNotNull,
        );

        // Switch Solo ida -> deselect Leo -> Solo vuelta -> Ida y vuelta -> save.
        await tester.ensureVisible(find.text('Solo ida'));
        await tester.tap(find.text('Solo ida'));
        await tester.pumpAndSettle();

        final leoInChips = find.descendant(
          of: find.byType(MemberChipSelector),
          matching: find.text('Leo'),
        );
        await tester.ensureVisible(leoInChips);
        await tester.tap(leoInChips);
        await tester.pumpAndSettle();
        expect(find.text('0,53 € / pers.'), findsOneWidget);

        await tester.ensureVisible(find.text('Solo vuelta'));
        await tester.tap(find.text('Solo vuelta'));
        await tester.pumpAndSettle();
        expect(find.text('0,53 € / pers.'), findsOneWidget);

        await tester.ensureVisible(find.text('Ida y vuelta'));
        await tester.tap(find.text('Ida y vuelta'));
        await tester.pumpAndSettle();

        expect(find.text('Reparto equitativo (3 personas)'), findsOneWidget);
        expect(find.text('1,05 € / pers.'), findsOneWidget);

        final saveBtn = find.text('Guardar viaje');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final saved = tripRepo.upsertedStandardTrips.single;
        expect(saved.mode, TripMode.roundTrip);
        expect(saved.totalCost, 3.1591);
        expect(saved.participants, hasLength(3));
        expect(
          saved.participants.every((p) => p.leg == TripLeg.both),
          isTrue,
        );
        expect(
          saved.participants.every((p) => p.shareAmount == 1.053),
          isTrue,
        );
      },
    );

    testWidgets(
      '"Usar precio actual" switches to live price while preserving live station fuelSourceLabel without relabeling as manual',
      (tester) async {
        final existingTrip = Trip(
          id: 'trip-frozen',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.450,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 2.262,
          participants: const [
            TripParticipant(
              id: 'tp-1',
              tripId: 'trip-frozen',
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 1.131,
            ),
            TripParticipant(
              id: 'tp-2',
              tripId: 'trip-frozen',
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 1.131,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingTrip]);
        final liveFuelService = _FakeFuelPriceService(
          result: FuelFetchResult(
            stations: const [
              FuelStation(
                stationId: '1001',
                name: 'Plenoil Torrejón',
                address: 'Av. Constitución 12',
                municipality: 'TORREJÓN DE ARDOZ',
                price: 1.520,
                schedule: '24H',
              ),
            ],
            municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.520},
            isFromCache: false,
            fetchedAt: DateTime.utc(2026, 12, 11, 11, 0),
          ),
        );
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: liveFuelService,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Precio guardado: 1,450 €/L · Plenoil Torrejón'),
          findsOneWidget,
        );
        final useLiveBtn = find.text('Usar precio actual (1,520 €/L)');
        expect(useLiveBtn, findsOneWidget);

        await tester.ensureVisible(useLiveBtn);
        await tester.tap(useLiveBtn);
        await tester.pumpAndSettle();

        expect(find.text('1,520 €/L · Plenoil Torrejón'), findsOneWidget);
        expect(find.textContaining('3,20 €'), findsWidgets);
        expect(find.textContaining('Manual (este viaje)'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(FuelBanner),
            matching: find.text('Manual'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(FuelBanner),
            matching: find.text('Plenoil Torrejón'),
          ),
          findsOneWidget,
        );
        expect(find.text('Usar precio actual (1,520 €/L)'), findsNothing);

        // Explicit manual quick-price edit resets the live-price flag.
        await tester.ensureVisible(find.byType(FuelBanner));
        await tester.tap(find.byType(FuelBanner));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).first, '1.600');
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();

        expect(
          find.text('1,600 €/L · Manual (este viaje)'),
          findsOneWidget,
        );

        await tester.tap(find.byType(FuelBanner));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usar automático'));
        await tester.pumpAndSettle();

        expect(
          find.text('Precio guardado: 1,450 €/L · Plenoil Torrejón'),
          findsOneWidget,
        );

        // Re-apply live price and persist update.
        await tester.ensureVisible(useLiveBtn);
        await tester.tap(useLiveBtn);
        await tester.pumpAndSettle();

        expect(find.text('1,520 €/L · Plenoil Torrejón'), findsOneWidget);
        expect(find.textContaining('Manual (este viaje)'), findsNothing);

        final updateBtn = find.text('Actualizar viaje');
        await tester.ensureVisible(updateBtn);
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final saved = tripRepo.upsertedStandardTrips.single;
        expect(saved.fuelPricePerL, 1.520);
        expect(saved.fuelSourceLabel, 'Plenoil Torrejón');
        expect(saved.totalCost, 3.2013);
        expect(
          find.text('Precio guardado: 1,520 €/L · Plenoil Torrejón'),
          findsOneWidget,
        );
        expect(find.text('Usar precio actual (1,520 €/L)'), findsNothing);
      },
    );

    testWidgets(
      'editing an existing standard trip preserves archived participants in chips and saved payload while hiding non-participant archived members',
      (tester) async {
        const otherArchivedId = 'm-pablo-archived';
        final membersWithTwoArchived = [
          ...sampleMembers,
          Member(
            id: otherArchivedId,
            groupId: groupId,
            name: 'Pablo Archivado',
            role: MemberRole.passenger,
            colorHex: '#06B6D4',
            avatarIcon: 'person',
            isActive: false,
            archivedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        final existingTripWithArchived = Trip(
          id: 'trip-archived-std',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 2.34,
          participants: const [
            TripParticipant(
              id: 'tp-a1',
              tripId: 'trip-archived-std',
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              id: 'tp-a2',
              tripId: 'trip-archived-std',
              memberId: archivedId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
        );

        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: membersWithTwoArchived,
        );
        final tripRepo = _FakeTripRepository(
          initialTrips: [existingTripWithArchived],
        );
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Viaje estándar (guardado)'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text('Marta Archivada'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(MemberChipSelector),
            matching: find.text('(archivado)'),
          ),
          findsOneWidget,
        );
        expect(find.text('Pablo Archivado'), findsNothing);
        expect(find.text('Reparto equitativo (2 personas)'), findsOneWidget);
        expect(find.text('1,58 € / pers.'), findsOneWidget);

        final updateBtn = find.text('Actualizar viaje');
        await tester.ensureVisible(updateBtn);
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final saved = tripRepo.upsertedStandardTrips.single;
        expect(
          saved.participants.map((p) => p.memberId).toList(),
          [driverId, archivedId],
        );

        // New trip on another day still hides all archived members.
        await tester.ensureVisible(find.byTooltip('Día siguiente'));
        await tester.tap(find.byTooltip('Día siguiente'));
        await tester.pumpAndSettle();

        expect(find.text('Guardar viaje'), findsOneWidget);
        expect(find.text('Marta Archivada'), findsNothing);
        expect(find.text('Pablo Archivado'), findsNothing);
      },
    );

    testWidgets(
      'SpecialTripSheet editing a special trip whose participants are all archived preserves them instead of falling back to active members',
      (tester) async {
        final archivedOnlySpecial = Trip(
          id: 'special-archived-only',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: true,
          mode: TripMode.custom,
          distanceKm: 0.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 6.00,
          notes: 'Viaje histórico',
          participants: const [
            TripParticipant(
              id: 'tp-sp-arch',
              tripId: 'special-archived-only',
              memberId: archivedId,
              leg: TripLeg.both,
              shareAmount: 6.00,
            ),
          ],
        );

        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: sampleMembers,
        );
        final tripRepo = _FakeTripRepository(
          initialTrips: [archivedOnlySpecial],
        );
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        final specialCard = find.text('Viaje histórico');
        await tester.ensureVisible(specialCard);
        await tester.tap(specialCard);
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsOneWidget);
        final sheetChips = find.descendant(
          of: find.byType(SpecialTripSheet),
          matching: find.byType(MemberChipSelector),
        );
        expect(
          find.descendant(
            of: sheetChips,
            matching: find.text('Marta Archivada'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheetChips,
            matching: find.text('(archivado)'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(SpecialTripSheet),
            matching: find.text('Reparto equitativo (1 personas)'),
          ),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Actualizar viaje especial'));
        await tester.tap(find.text('Actualizar viaje especial'));
        await tester.pumpAndSettle();

        expect(tripRepo.updatedTrips, hasLength(1));
        expect(
          tripRepo.updatedTrips.single.participants
              .map((p) => p.memberId)
              .toList(),
          [archivedId],
        );
      },
    );

    testWidgets(
      'shows Spanish error banner with Reintentar when monthTripsProvider fails and error card with Volver al inicio when currentGroupProvider fails',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: sampleMembers,
        );
        final tripRepo = _FakeTripRepository(
          failWatchMonthTrips: true,
        );
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        SharedPreferences.setMockInitialValues({
          'gasgroup.active_group_id': groupRepo.group.id,
          'gasgroup.active_member_id': driverId,
        });
        final prefs = await SharedPreferences.getInstance();
        final store = LocalPrefsStore(prefs);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(groupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider
                  .overrideWithValue(_FakeSettlementRepository()),
              fuelPriceServiceProvider
                  .overrideWithValue(_FakeFuelPriceService()),
            ],
            child: _InitialDateBootstrapper(
              initialDate: targetDate,
              child: MaterialApp(
                theme: ThemeEngine.buildTheme(
                  colorTheme: AppColorTheme.minimal,
                  displayMode: AppDisplayMode.light,
                  platformBrightness: Brightness.light,
                ),
                home: const TodayScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Trip stream error shows error banner + Reintentar instead of silent unsaved card.
        expect(
          find.textContaining('No se pudieron cargar los viajes del mes'),
          findsOneWidget,
        );
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Guardar viaje'), findsNothing);

        // Retry after trip stream recovers.
        tripRepo.failWatchMonthTrips = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.text('Guardar viaje'), findsOneWidget);

        // Now simulate currentGroupProvider failing offline on startup -> shows Reintentar + Volver al inicio.
        final offlineGroupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: sampleMembers,
        )..failWatchGroup = true;
        addTearDown(offlineGroupRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(offlineGroupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider
                  .overrideWithValue(_FakeSettlementRepository()),
              fuelPriceServiceProvider
                  .overrideWithValue(_FakeFuelPriceService()),
            ],
            child: _InitialDateBootstrapper(
              initialDate: targetDate,
              child: MaterialApp(
                theme: ThemeEngine.buildTheme(
                  colorTheme: AppColorTheme.minimal,
                  displayMode: AppDisplayMode.light,
                  platformBrightness: Brightness.light,
                ),
                home: const TodayScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No se pudo cargar el grupo activo'), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Volver al inicio'), findsOneWidget);

        // Retry after group connection recovers.
        offlineGroupRepo.failWatchGroup = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.text('GasGroup UAH'), findsOneWidget);

        // Fail on a fresh startup and tap Volver al inicio -> clears session.
        final logoutGroupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: sampleMembers,
        )..failWatchGroup = true;
        addTearDown(logoutGroupRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(logoutGroupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider
                  .overrideWithValue(_FakeSettlementRepository()),
              fuelPriceServiceProvider
                  .overrideWithValue(_FakeFuelPriceService()),
            ],
            child: _InitialDateBootstrapper(
              initialDate: targetDate,
              child: MaterialApp(
                theme: ThemeEngine.buildTheme(
                  colorTheme: AppColorTheme.minimal,
                  displayMode: AppDisplayMode.light,
                  platformBrightness: Brightness.light,
                ),
                home: const TodayScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Volver al inicio'));
        await tester.pumpAndSettle();

        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
      },
    );

    testWidgets(
      'tapping profile chip opens Mi Perfil and "Hoy no fue nadie" saves and restores 0,00 € no-trip day',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: anaId,
          ),
        );
        await tester.pumpAndSettle();

        // Tap profile avatar chip in header to open Mi Perfil.
        final profileChip = find.byKey(const ValueKey('today_profile_chip'));
        expect(profileChip, findsOneWidget);
        await tester.tap(profileChip);
        await tester.pumpAndSettle();
        expect(find.byType(MemberProfileSheet), findsOneWidget);
        expect(find.text('Mi Perfil'), findsOneWidget);
        Navigator.of(tester.element(find.byType(MemberProfileSheet))).pop();
        await tester.pumpAndSettle();

        // Tap "Hoy no fue nadie" toggle.
        final noRidersBtn = find.byKey(const ValueKey('no_riders_today_button'));
        await tester.ensureVisible(noRidersBtn);
        await tester.tap(noRidersBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('Sin viaje hoy · 0,00 € (no fue nadie)'),
          findsOneWidget,
        );
        expect(find.text('0.0 km'), findsOneWidget);
        expect(find.text('Guardar: no fue nadie'), findsOneWidget);

        await tester.ensureVisible(find.text('Guardar: no fue nadie'));
        await tester.tap(find.text('Guardar: no fue nadie'));
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final saved = tripRepo.upsertedStandardTrips.single;
        expect(saved.isNoTrip, isTrue);
        expect(saved.totalCost, 0.0);
        expect(saved.distanceKm, 0.0);
        expect(saved.participants, isEmpty);
        expect(saved.notes, 'Sin viaje');

        // Re-mount TodayScreen with existing isNoTrip -> restores empty state cleanly.
        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
            activeMemberId: driverId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Actualizar: no fue nadie'), findsOneWidget);
        expect(
          find.text('Sin viaje hoy · 0,00 € (no fue nadie)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'per-trip driver selector locks chosen driver, auto-includes them, persists driverMemberId, resets to null for regular driver, and clears on no-riders',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('trip_driver_selector')), findsOneWidget);
        expect(find.text('Habitual · Carlos'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('member_driver_badge_$driverId')),
          findsOneWidget,
        );

        // Deselect Ana from participants first.
        final anaParticipant = find.descendant(
          of: find.byType(MemberChipSelector),
          matching: find.text('Ana'),
        );
        await tester.tap(anaParticipant);
        await tester.pumpAndSettle();
        expect(find.text('Reparto equitativo (3 personas)'), findsOneWidget);

        // Select Ana as trip driver -> auto-adds Ana, locks her chip, shows Conduce Ana badge.
        final anaDriverChip = find.descendant(
          of: find.byKey(const ValueKey('trip_driver_selector')),
          matching: find.byKey(const ValueKey('trip_driver_chip_$anaId')),
        );
        await tester.ensureVisible(anaDriverChip);
        await tester.tap(anaDriverChip);
        await tester.pumpAndSettle();

        expect(find.text('Reparto equitativo (4 personas)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('member_driver_badge_$anaId')),
          findsOneWidget,
        );
        expect(find.text('Conduce Ana'), findsOneWidget);

        // Attempting to deselect Ana while she is driver does nothing.
        await tester.tap(anaParticipant);
        await tester.pumpAndSettle();
        expect(find.text('Reparto equitativo (4 personas)'), findsOneWidget);

        // Regular driver Carlos can now be deselected when Ana drives.
        final carlosParticipant = find.descendant(
          of: find.byType(MemberChipSelector),
          matching: find.text('Carlos'),
        );
        await tester.tap(carlosParticipant);
        await tester.pumpAndSettle();
        expect(find.text('Reparto equitativo (3 personas)'), findsOneWidget);

        // Save trip -> driverMemberId == anaId, Carlos not in participants.
        final saveBtn = find.text('Guardar viaje');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        final savedCustom = tripRepo.upsertedStandardTrips.last;
        expect(savedCustom.driverMemberId, anaId);
        expect(
          savedCustom.participants.map((p) => p.memberId).toList(),
          [anaId, hugoId, leoId],
        );

        // Switch back to regular driver -> resets driverMemberId to null and auto-includes Carlos.
        final carlosDriverChip = find.descendant(
          of: find.byKey(const ValueKey('trip_driver_selector')),
          matching: find.byKey(const ValueKey('trip_driver_chip_$driverId')),
        );
        await tester.ensureVisible(carlosDriverChip);
        await tester.tap(carlosDriverChip);
        await tester.pumpAndSettle();

        expect(find.text('Conduce Ana'), findsNothing);
        expect(find.text('Reparto equitativo (4 personas)'), findsOneWidget);

        final updateBtn = find.text('Actualizar viaje');
        await tester.ensureVisible(updateBtn);
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips.last.driverMemberId, isNull);

        // Select Ana again, then tap "Hoy no fue nadie" -> clears custom driver.
        await tester.ensureVisible(anaDriverChip);
        await tester.tap(anaDriverChip);
        await tester.pumpAndSettle();
        expect(find.text('Conduce Ana'), findsOneWidget);

        final noRidersBtn = find.byKey(const ValueKey('no_riders_today_button'));
        await tester.ensureVisible(noRidersBtn);
        await tester.tap(noRidersBtn);
        await tester.pumpAndSettle();
        expect(find.text('Conduce Ana'), findsNothing);
      },
    );

    testWidgets(
      'restores custom driver on existing standard trip and supports custom driver in SpecialTripSheet',
      (tester) async {
        final existingCustomTrip = Trip(
          id: 'trip-ana-drove',
          groupId: groupId,
          tripDate: targetDate,
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 2.34,
          driverMemberId: anaId,
          participants: const [
            TripParticipant(
              id: 'tp-ana',
              tripId: 'trip-ana-drove',
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
            TripParticipant(
              id: 'tp-hugo',
              tripId: 'trip-ana-drove',
              memberId: hugoId,
              leg: TripLeg.both,
              shareAmount: 1.17,
            ),
          ],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(initialTrips: [existingCustomTrip]);
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Conduce Ana'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('member_driver_badge_$anaId')),
          findsOneWidget,
        );

        // Open SpecialTripSheet and select Ana as driver.
        await tester.ensureVisible(find.text('+ Especial'));
        await tester.tap(find.text('+ Especial'));
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsOneWidget);
        final specialDriverChip = find.descendant(
          of: find.byKey(const ValueKey('special_trip_driver_selector')),
          matching: find.byKey(const ValueKey('trip_driver_chip_$anaId')),
        );
        await tester.ensureVisible(specialDriverChip);
        await tester.tap(specialDriverChip);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(SpecialTripSheet),
            matching: find.text('Conduce Ana'),
          ),
          findsOneWidget,
        );

        // Tapping Ana inside SpecialTripSheet's MemberChipSelector cannot deselect her.
        final specialAnaChip = find.descendant(
          of: find.descendant(
            of: find.byType(SpecialTripSheet),
            matching: find.byType(MemberChipSelector),
          ),
          matching: find.text('Ana'),
        );
        await tester.ensureVisible(specialAnaChip);
        await tester.tap(specialAnaChip);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(SpecialTripSheet),
            matching: find.text('Reparto equitativo (4 personas)'),
          ),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Guardar viaje especial'));
        await tester.tap(find.text('Guardar viaje especial'));
        await tester.pumpAndSettle();

        expect(tripRepo.createdSpecialTrips, hasLength(1));
        expect(tripRepo.createdSpecialTrips.single.driverMemberId, anaId);
      },
    );

    testWidgets(
      'displays expandable realistic consumption breakdown ("Ver desglose") matching exact default formula and hides disabled factors',
      (tester) async {
        final fixedPriceFuelService = _FakeFuelPriceService(
          result: FuelFetchResult(
            stations: const [
              FuelStation(
                stationId: '1001',
                name: 'Plenoil Torrejón',
                address: 'Av. Constitución 12',
                municipality: 'TORREJÓN DE ARDOZ',
                price: 1.395,
                schedule: '24H',
              ),
            ],
            municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.395},
            isFromCache: false,
            fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
          ),
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: fixedPriceFuelService,
          ),
        );
        await tester.pumpAndSettle();

        // 24 km, 6.5 L/100km, 1.395 €/L, defaults -> 2.9380 € -> "2,94 €"
        expect(find.text('2,94 €'), findsOneWidget);
        final toggle = find.byKey(const ValueKey('consumption_breakdown_toggle'));
        expect(toggle, findsOneWidget);
        expect(find.text('Ver desglose'), findsOneWidget);
        expect(find.textContaining('Consumo efectivo'), findsNothing);
        expect(find.text('Aire acondicionado'), findsNothing);

        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(find.text('Consumo efectivo 8,8 L/100 km'), findsOneWidget);
        expect(find.text('Base'), findsOneWidget);
        expect(find.text('1,56 L'), findsOneWidget);
        expect(
          find.text('Peso (4 personas + mochilas ≈ 324 kg)'),
          findsOneWidget,
        );
        expect(find.text('+5,0 %'), findsOneWidget);
        expect(find.text('Aire acondicionado'), findsOneWidget);
        expect(find.text('+10 %'), findsOneWidget);
        expect(find.text('Luces de cruce'), findsOneWidget);
        expect(find.text('+1 %'), findsOneWidget);
        expect(find.text('Ventanillas bajadas'), findsOneWidget);
        expect(find.text('+3 %'), findsOneWidget);
        expect(find.text('Tráfico (7,5 min/trayecto)'), findsOneWidget);
        expect(find.text('+0,25 L'), findsOneWidget);
        expect(find.text('Total'), findsOneWidget);
        expect(find.text('2,11 L'), findsOneWidget);

        // Save and verify exact 2.9380 € persisted.
        final saveBtn = find.text('Guardar viaje');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        expect(tripRepo.upsertedStandardTrips.single.totalCost, equals(2.9380));

        // Disable A/C and traffic on group profile -> lines disappear from breakdown.
        await groupRepo.updateGroupConfig(
          sampleGroup.copyWith(
            consumptionProfile: ConsumptionProfile.defaults.copyWith(
              airConditioningEnabled: false,
              trafficEnabled: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Aire acondicionado'), findsNothing);
        expect(find.textContaining('Tráfico'), findsNothing);
        expect(find.text('Luces de cruce'), findsOneWidget);
        expect(find.text('Ventanillas bajadas'), findsOneWidget);

        // SpecialTripSheet byDistance uses realistic profile (no traffic add-on).
        await groupRepo.updateGroupConfig(sampleGroup);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('+ Especial'));
        await tester.tap(find.text('+ Especial'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Distancia (km)'),
          '10',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Guardar viaje especial'));
        await tester.tap(find.text('Guardar viaje especial'));
        await tester.pumpAndSettle();

        expect(tripRepo.createdSpecialTrips, hasLength(1));
        // 10/100 * 6.5 * 1.1898 * 1.395 = 1.07885115 -> 1.0789
        expect(tripRepo.createdSpecialTrips.single.totalCost, equals(1.0789));
      },
    );

    testWidgets(
      'Vamos por separado splits into 2+ cars with independent drivers, moves passengers cleanly, and saves all cars',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository();
        addTearDown(() {
          groupRepo.dispose();
          tripRepo.dispose();
        });

        await tester.pumpWidget(
          await buildTodayTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            fuelService: _FakeFuelPriceService(),
          ),
        );
        await tester.pumpAndSettle();

        final splitBtn = find.byKey(const ValueKey('split_cars_button'));
        await tester.ensureVisible(splitBtn);
        await tester.tap(splitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Coche 1 · Por separado'), findsOneWidget);
        expect(find.byKey(const ValueKey('extra_car_card_2')), findsOneWidget);
        expect(find.text('Coche 2 · Por separado'), findsOneWidget);
        expect(find.text('Guardar (2 coches)'), findsOneWidget);

        // Move Leo into Coche 2 (Ana is Coche 2 driver by default).
        final car2Card = find.byKey(const ValueKey('extra_car_card_2'));
        final car2Chips = find.descendant(
          of: car2Card,
          matching: find.byType(MemberChipSelector),
        );
        final leoInCar2 = find.descendant(
          of: car2Chips,
          matching: find.text('Leo'),
        );
        await tester.ensureVisible(leoInCar2);
        await tester.tap(leoInCar2);
        await tester.pumpAndSettle();

        final saveBtn = find.text('Guardar (2 coches)');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        expect(tripRepo.createdSpecialTrips, hasLength(1));

        final car1 = tripRepo.upsertedStandardTrips.single;
        final car2 = tripRepo.createdSpecialTrips.single;

        expect(car1.notes, 'Por separado · Coche 1');
        expect(car1.driverMemberId, isNull); // Carlos (regular driver)
        expect(
          car1.participants.map((p) => p.memberId).toSet(),
          equals({driverId, hugoId}),
        );

        expect(car2.isSplitCar, isTrue);
        expect(car2.notes, 'Por separado · Coche 2');
        expect(car2.driverMemberId, anaId);
        expect(
          car2.participants.map((p) => p.memberId).toSet(),
          equals({anaId, leoId}),
        );
      },
    );
  });
}

class _InitialDateBootstrapper extends ConsumerStatefulWidget {
  const _InitialDateBootstrapper({
    required this.initialDate,
    required this.child,
  });

  final DateTime initialDate;
  final Widget child;

  @override
  ConsumerState<_InitialDateBootstrapper> createState() =>
      _InitialDateBootstrapperState();
}

class _InitialDateBootstrapperState
    extends ConsumerState<_InitialDateBootstrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(selectedTodayDateProvider.notifier).setDate(widget.initialDate);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
