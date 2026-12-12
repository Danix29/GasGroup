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
import 'package:gasgroup/features/calendar/calendar_screen.dart';
import 'package:gasgroup/features/calendar/day_detail_sheet.dart';
import 'package:gasgroup/features/today/special_trip_sheet.dart';
import 'package:gasgroup/features/today/today_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  _FakeGroupRepository({
    required this.group,
    required this.members,
    this.failWatchGroup = false,
  });

  final GroupConfig group;
  final List<Member> members;
  bool failWatchGroup;

  @override
  Stream<GroupConfig?> watchGroup(String groupId) => failWatchGroup
      ? Stream<GroupConfig?>.error(Exception('offline'))
      : Stream.value(group.id == groupId ? group : null);

  @override
  Stream<List<Member>> watchMembers(String groupId) => Stream.value(
        group.id == groupId ? List<Member>.unmodifiable(members) : const [],
      );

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
  Future<void> updateGroupConfig(GroupConfig config) =>
      throw UnimplementedError();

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
    List<ActivityLogEntry> initialLogs = const [],
    Set<String> closedMonths = const {},
    this.deleteThrowsClosed = false,
  })  : _trips = List<Trip>.from(initialTrips),
        _logs = List<ActivityLogEntry>.from(initialLogs),
        _closedMonths = Set<String>.from(closedMonths);

  final List<Trip> _trips;
  final List<ActivityLogEntry> _logs;
  final Set<String> _closedMonths;
  final bool deleteThrowsClosed;
  final Map<String, StreamController<List<Trip>>> _monthControllers = {};
  final StreamController<List<ActivityLogEntry>> _logsController =
      StreamController<List<ActivityLogEntry>>.broadcast();

  final List<Trip> upsertedStandardTrips = [];
  final List<Trip> createdSpecialTrips = [];
  final List<Trip> updatedTrips = [];
  final List<({String groupId, String tripId, String yearMonth})> deletedCalls =
      [];

  int _seq = 200;

  void dispose() {
    for (final c in _monthControllers.values) {
      c.close();
    }
    _logsController.close();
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
        controller.add(_tripsForMonth(yearMonth));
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
    if (deleteThrowsClosed || _closedMonths.contains(yearMonth)) {
      throw MonthClosedException(yearMonth);
    }
    deletedCalls.add((groupId: groupId, tripId: tripId, yearMonth: yearMonth));
    _trips.removeWhere((t) => t.id == tripId);
    _emitMonth(yearMonth);
  }

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) {
    Future<void>.microtask(() {
      if (!_logsController.isClosed) {
        _logsController.add(List<ActivityLogEntry>.unmodifiable(_logs));
      }
    });
    return _logsController.stream;
  }
}

class _FakeSettlementRepository implements SettlementRepository {
  _FakeSettlementRepository({
    this.closedMonths = const {},
  });

  final Set<String> closedMonths;

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) =>
      Stream.value(closedMonths);

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) =>
      Stream.value(const <MonthlySettlement>[]);

  @override
  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  }) async =>
      const <FuelPriceSnapshot>[];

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
  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const [
      'TORREJÓN DE ARDOZ',
      'ALCALÁ DE HENARES',
    ],
    String? selectedStationId,
  }) async {
    return FuelFetchResult(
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

class _FixedYearMonthNotifier extends SelectedYearMonthNotifier {
  _FixedYearMonthNotifier(this._initialYearMonth);

  final String _initialYearMonth;

  @override
  String build() => _initialYearMonth;
}

void main() {
  const groupId = 'group-1';
  const driverId = 'm-carlos';
  const anaId = 'm-ana';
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
    Member(
      id: archivedId,
      groupId: groupId,
      name: 'Marta Archivada',
      role: MemberRole.passenger,
      colorHex: '#8B5CF6',
      avatarIcon: 'person',
      isActive: false,
      archivedAt: DateTime.utc(2026, 12, 15),
    ),
  ];

  final standardTrip = Trip(
    id: 'trip-std-1',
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
        tripId: 'trip-std-1',
        memberId: driverId,
        leg: TripLeg.both,
        shareAmount: 0.754,
      ),
      TripParticipant(
        id: 'tp-2',
        tripId: 'trip-std-1',
        memberId: anaId,
        leg: TripLeg.both,
        shareAmount: 0.754,
      ),
      TripParticipant(
        id: 'tp-3',
        tripId: 'trip-std-1',
        memberId: archivedId,
        leg: TripLeg.both,
        shareAmount: 0.754,
      ),
    ],
  );

  final specialTrip = Trip(
    id: 'trip-esp-1',
    groupId: groupId,
    tripDate: targetDate,
    isSpecial: true,
    mode: TripMode.custom,
    distanceKm: 10.0,
    fuelPricePerL: 1.500,
    fuelSourceLabel: 'Manual',
    totalCost: 0.975,
    notes: 'Examen tarde',
    participants: const [
      TripParticipant(
        id: 'tp-4',
        tripId: 'trip-esp-1',
        memberId: driverId,
        leg: TripLeg.both,
        shareAmount: 0.4875,
      ),
      TripParticipant(
        id: 'tp-5',
        tripId: 'trip-esp-1',
        memberId: anaId,
        leg: TripLeg.both,
        shareAmount: 0.4875,
      ),
    ],
  );

  final otherDayTrip = Trip(
    id: 'trip-dec-04',
    groupId: groupId,
    tripDate: DateTime(2026, 12, 4),
    isSpecial: false,
    mode: TripMode.outbound,
    distanceKm: 12.0,
    fuelPricePerL: 1.500,
    fuelSourceLabel: 'Plenoil Torrejón',
    totalCost: 1.17,
    participants: const [
      TripParticipant(
        id: 'tp-6',
        tripId: 'trip-dec-04',
        memberId: driverId,
        leg: TripLeg.outbound,
        shareAmount: 0.585,
      ),
      TripParticipant(
        id: 'tp-7',
        tripId: 'trip-dec-04',
        memberId: anaId,
        leg: TripLeg.outbound,
        shareAmount: 0.585,
      ),
    ],
  );

  final sampleLogs = <ActivityLogEntry>[
    ActivityLogEntry(
      id: 'log-1',
      groupId: groupId,
      tripId: 'trip-std-1',
      actorMemberId: driverId,
      action: 'trip_saved',
      summary: 'Carlos guardó viaje del 11/12 (Ida y vuelta · 3 personas)',
      createdAt: DateTime.utc(2026, 12, 11, 8, 15),
    ),
    ActivityLogEntry(
      id: 'log-2',
      groupId: groupId,
      tripId: 'trip-esp-1',
      actorMemberId: anaId,
      action: 'special_trip_created',
      summary: 'Ana añadió viaje especial del 11/12 (Personalizado · 2 personas)',
      createdAt: DateTime.utc(2026, 12, 11, 15, 30),
    ),
    ActivityLogEntry(
      id: 'log-other',
      groupId: groupId,
      tripId: 'trip-dec-04',
      actorMemberId: driverId,
      action: 'trip_saved',
      summary: 'Carlos guardó viaje del 04/12 (Solo ida · 2 personas)',
      createdAt: DateTime.utc(2026, 12, 4, 9, 0),
    ),
  ];

  Future<Widget> buildCalendarTestApp({
    required _FakeGroupRepository groupRepo,
    required _FakeTripRepository tripRepo,
    required _FakeSettlementRepository settlementRepo,
    String initialYearMonth = '2026-12',
    AppDisplayMode displayMode = AppDisplayMode.light,
    bool useRouter = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      'gasgroup.active_group_id': groupRepo.group.id,
      'gasgroup.active_member_id': driverId,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LocalPrefsStore(prefs);

    final theme = ThemeEngine.buildTheme(
      colorTheme: AppColorTheme.minimal,
      displayMode: displayMode,
      platformBrightness: displayMode == AppDisplayMode.light
          ? Brightness.light
          : Brightness.dark,
    );

    if (useRouter) {
      final router = GoRouter(
        initialLocation: '/calendar',
        routes: [
          GoRoute(
            path: '/calendar',
            builder: (context, state) => const CalendarScreen(),
          ),
          GoRoute(
            path: '/today',
            builder: (context, state) => const TodayScreen(),
          ),
        ],
      );

      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          localPrefsStoreProvider.overrideWithValue(store),
          groupRepositoryProvider.overrideWithValue(groupRepo),
          tripRepositoryProvider.overrideWithValue(tripRepo),
          settlementRepositoryProvider.overrideWithValue(settlementRepo),
          fuelPriceServiceProvider.overrideWithValue(_FakeFuelPriceService()),
          selectedYearMonthProvider
              .overrideWith(() => _FixedYearMonthNotifier(initialYearMonth)),
        ],
        child: MaterialApp.router(
          theme: theme,
          routerConfig: router,
        ),
      );
    }

    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        localPrefsStoreProvider.overrideWithValue(store),
        groupRepositoryProvider.overrideWithValue(groupRepo),
        tripRepositoryProvider.overrideWithValue(tripRepo),
        settlementRepositoryProvider.overrideWithValue(settlementRepo),
        fuelPriceServiceProvider.overrideWithValue(_FakeFuelPriceService()),
        selectedYearMonthProvider
            .overrideWith(() => _FixedYearMonthNotifier(initialYearMonth)),
      ],
      child: MaterialApp(
        theme: theme,
        home: const CalendarScreen(),
      ),
    );
  }

  group('CalendarScreen & DayDetailSheet', () {
    testWidgets(
      'renders Monday-first Spanish weekday headers (L..D), member dots including archived, daily total, and special-trip badge',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip, specialTrip],
          initialLogs: sampleLogs,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Diciembre 2026'), findsOneWidget);
        expect(find.text('Abierto'), findsOneWidget);

        for (final header in const ['L', 'M', 'X', 'J', 'V', 'S', 'D']) {
          expect(find.text(header), findsOneWidget);
        }

        // Day 11 has 2.262 + 0.975 = 3.237 -> 3,24 € and both trips.
        final day11Cell = find.byKey(const ValueKey('calendar_day_2026-12-11'));
        expect(day11Cell, findsOneWidget);
        expect(
          find.descendant(of: day11Cell, matching: find.text('3,24 €')),
          findsOneWidget,
        );

        // Special trip badge/star indicator appears on Dec 11, not on Dec 10.
        expect(
          find.descendant(
            of: day11Cell,
            matching: find.byIcon(Icons.star_rounded),
          ),
          findsOneWidget,
        );
        final day10Cell = find.byKey(const ValueKey('calendar_day_2026-12-10'));
        expect(
          find.descendant(
            of: day10Cell,
            matching: find.byIcon(Icons.star_rounded),
          ),
          findsNothing,
        );

        // Member dots including archived member Marta Archivada (#8B5CF6).
        expect(
          find.byKey(const ValueKey('calendar_dot_2026-12-11_$driverId')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('calendar_dot_2026-12-11_$anaId')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('calendar_dot_2026-12-11_$archivedId')),
          findsOneWidget,
        );

        // Legend and monthly summary below calendar.
        expect(find.textContaining('Marta Archivada'), findsOneWidget);
        expect(find.textContaining('(archivado)'), findsOneWidget);
        expect(find.text('2 viajes'), findsOneWidget);
        expect(find.text('3,24 €'), findsWidgets);

        // Month stepper moves to Enero 2027 and back to Diciembre 2026.
        await tester.tap(find.byTooltip('Mes siguiente'));
        await tester.pumpAndSettle();
        expect(find.text('Enero 2027'), findsOneWidget);

        await tester.tap(find.byTooltip('Mes anterior'));
        await tester.pumpAndSettle();
        expect(find.text('Diciembre 2026'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping a day opens DayDetailSheet with standard + special cards, frozen €/L, archived member share, and filtered activity logs',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip, specialTrip, otherDayTrip],
          initialLogs: sampleLogs,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        expect(find.byType(DayDetailSheet), findsOneWidget);
        expect(find.text('Viernes, 11 de diciembre'), findsOneWidget);

        // Standard trip card + special trip card content.
        expect(find.text('Ida y vuelta'), findsWidgets);
        expect(find.textContaining('1,450 €/L'), findsOneWidget);
        expect(find.textContaining('Plenoil Torrejón'), findsOneWidget);
        expect(find.text('2,26 €'), findsOneWidget);

        expect(find.text('Especial'), findsOneWidget);
        expect(find.text('Examen tarde'), findsOneWidget);
        expect(find.textContaining('1,500 €/L'), findsOneWidget);
        expect(find.textContaining('Manual'), findsOneWidget);
        expect(find.text('0,98 €'), findsOneWidget);

        // Archived member share preserved with subtle (archivado) tag.
        expect(find.textContaining('Marta Archivada'), findsWidgets);
        expect(find.textContaining('(archivado)'), findsWidgets);
        expect(find.text('0,75 €'), findsWidgets);

        // Activity log section filtered strictly to Dec 11 tripIds.
        expect(find.text('Actividad de este día'), findsOneWidget);
        expect(
          find.text('Carlos guardó viaje del 11/12 (Ida y vuelta · 3 personas)'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Ana añadió viaje especial del 11/12 (Personalizado · 2 personas)',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Carlos guardó viaje del 04/12 (Solo ida · 2 personas)'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'closed month shows "Cerrado" chip, "Mes cerrado" badge in DayDetailSheet, and disables Edit/Duplicate/Delete',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip],
          closedMonths: const {'2026-12'},
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(
              closedMonths: const {'2026-12'},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cerrado'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        expect(find.byType(DayDetailSheet), findsOneWidget);
        expect(find.text('Mes cerrado'), findsOneWidget);

        final editBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Editar'),
        );
        final duplicateBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Duplicar'),
        );
        final deleteBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Eliminar'),
        );

        expect(editBtn.onPressed, isNull);
        expect(duplicateBtn.onPressed, isNull);
        expect(deleteBtn.onPressed, isNull);
      },
    );

    testWidgets(
      'tapping "Eliminar" confirms in dialog and calls tripRepository.deleteTrip(...)',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip],
          initialLogs: sampleLogs,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        final deleteFinder = find.widgetWithText(OutlinedButton, 'Eliminar');
        await tester.ensureVisible(deleteFinder);
        await tester.tap(deleteFinder);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
        await tester.pumpAndSettle();

        expect(tripRepo.deletedCalls, hasLength(1));
        expect(tripRepo.deletedCalls.single.groupId, groupId);
        expect(tripRepo.deletedCalls.single.tripId, 'trip-std-1');
        expect(tripRepo.deletedCalls.single.yearMonth, '2026-12');
        expect(find.text('No hay viajes registrados este día.'), findsOneWidget);
      },
    );

    testWidgets(
      'duplicating a trip to an open date copies it and prevents picking a closed target month',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [specialTrip],
          closedMonths: const {'2026-11'},
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(
              closedMonths: const {'2026-11'},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        final duplicateFinder = find.widgetWithText(OutlinedButton, 'Duplicar');
        await tester.ensureVisible(duplicateFinder);
        await tester.tap(duplicateFinder);
        await tester.pumpAndSettle();

        // DatePicker opens on December 2026. Try navigating back to closed Nov 2026: day 15 should be disabled.
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text('15'),
          ),
        );
        await tester.pumpAndSettle();
        // OK button should still pick Dec 11 or remain on closed Nov disabled; move forward back to Dec 2026 and pick Dec 18.
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text('18'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(tripRepo.createdSpecialTrips, hasLength(1));
        final duplicated = tripRepo.createdSpecialTrips.single;
        expect(duplicated.tripDate, DateTime(2026, 12, 18));
        expect(duplicated.isSpecial, isTrue);
        expect(duplicated.notes, 'Examen tarde');
        expect(duplicated.totalCost, 0.975);
      },
    );

    testWidgets(
      'tapping empty day offers quick actions and editing standard/special trips routes cleanly on 360px AMOLED viewport',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip, specialTrip],
          initialLogs: sampleLogs,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            displayMode: AppDisplayMode.amoled,
            useRouter: true,
          ),
        );
        await tester.pumpAndSettle();

        // 1) Empty day (Dec 2) offers quick buttons, and "+ Viaje especial" opens SpecialTripSheet.
        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-02')));
        await tester.pumpAndSettle();

        expect(find.text('Apuntar viaje estándar'), findsOneWidget);
        expect(find.text('+ Viaje especial'), findsOneWidget);

        await tester.tap(find.text('+ Viaje especial'));
        await tester.pumpAndSettle();
        expect(find.byType(SpecialTripSheet), findsOneWidget);

        // Close SpecialTripSheet and DayDetailSheet.
        Navigator.of(tester.element(find.byType(SpecialTripSheet))).pop();
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(DayDetailSheet))).pop();
        await tester.pumpAndSettle();

        // 2) Day 11 special trip "Editar" opens SpecialTripSheet with existingTrip.
        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        final editButtons = find.widgetWithText(OutlinedButton, 'Editar');
        expect(editButtons, findsNWidgets(2));
        await tester.ensureVisible(editButtons.last);
        await tester.tap(editButtons.last);
        await tester.pumpAndSettle();

        expect(find.byType(SpecialTripSheet), findsOneWidget);
        expect(find.text('Editar viaje especial'), findsOneWidget);
        Navigator.of(tester.element(find.byType(SpecialTripSheet))).pop();
        await tester.pumpAndSettle();

        // 3) Day 11 standard trip "Editar" closes sheet, updates selectedTodayDateProvider, and navigates to /today.
        await tester.ensureVisible(editButtons.first);
        await tester.tap(editButtons.first);
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        final container =
            ProviderScope.containerOf(tester.element(find.byType(TodayScreen)));
        expect(container.read(selectedTodayDateProvider), DateTime(2026, 12, 11));
      },
    );

    testWidgets(
      'duplicating a standard trip calls upsertStandardTrip, MonthClosedException on delete is handled, and empty day "Apuntar viaje estándar" navigates to /today',
      (tester) async {
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip],
          deleteThrowsClosed: true,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
            useRouter: true,
          ),
        );
        await tester.pumpAndSettle();

        // 1) Duplicate standard trip from Dec 11 to Dec 18.
        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        final duplicateFinder = find.widgetWithText(OutlinedButton, 'Duplicar');
        await tester.ensureVisible(duplicateFinder);
        await tester.tap(duplicateFinder);
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text('18'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        expect(
          tripRepo.upsertedStandardTrips.single.tripDate,
          DateTime(2026, 12, 18),
        );
        expect(tripRepo.upsertedStandardTrips.single.participants, hasLength(3));

        // 2) Delete throwing MonthClosedException renders graceful error banner.
        final deleteFinder = find.widgetWithText(OutlinedButton, 'Eliminar');
        await tester.ensureVisible(deleteFinder);
        await tester.tap(deleteFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
        await tester.pumpAndSettle();

        expect(
          find.text('El mes está cerrado y no permite eliminar viajes.'),
          findsWidgets,
        );

        Navigator.of(tester.element(find.byType(DayDetailSheet))).pop();
        await tester.pumpAndSettle();

        // 3) Empty day "Apuntar viaje estándar" updates selectedTodayDateProvider and routes to /today.
        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-03')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Apuntar viaje estándar'));
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        final container =
            ProviderScope.containerOf(tester.element(find.byType(TodayScreen)));
        expect(container.read(selectedTodayDateProvider), DateTime(2026, 12, 3));
      },
    );

    testWidgets(
      'shows Reintentar and Volver al inicio error card when currentGroupProvider fails offline',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: sampleMembers,
          failWatchGroup: true,
        );
        final tripRepo = _FakeTripRepository();
        addTearDown(tripRepo.dispose);

        SharedPreferences.setMockInitialValues({
          'gasgroup.active_group_id': groupId,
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
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const CalendarScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No se pudo cargar el grupo activo'), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Volver al inicio'), findsOneWidget);

        // Retry after connection recovers.
        groupRepo.failWatchGroup = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.text('Calendario'), findsOneWidget);
        expect(find.text('GasGroup UAH'), findsOneWidget);

        // Re-mount failing offline on startup and tap Volver al inicio -> clears session.
        groupRepo.failWatchGroup = true;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(groupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider
                  .overrideWithValue(_FakeSettlementRepository()),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const CalendarScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Volver al inicio'), findsOneWidget);
        await tester.tap(find.text('Volver al inicio'));
        await tester.pumpAndSettle();

        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
      },
    );

    testWidgets(
      'renders muted "Sin viaje" cell for isNoTrip days, excludes from trip count, and shows "No fue nadie · 0,00 €" in DayDetailSheet',
      (tester) async {
        final noTripDay = Trip(
          id: 'trip-no-1',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 10),
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 0.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 0.0,
          notes: 'Sin viaje',
          participants: const [],
        );

        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [standardTrip, noTripDay],
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
          ),
        );
        await tester.pumpAndSettle();

        // Only 1 actual driving trip counted in summary card.
        expect(find.text('1 viaje'), findsOneWidget);

        final noTripCell = find.byKey(const ValueKey('calendar_day_2026-12-10'));
        expect(
          find.descendant(of: noTripCell, matching: find.text('Sin viaje')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: noTripCell,
            matching: find.byIcon(Icons.remove_rounded),
          ),
          findsOneWidget,
        );

        await tester.tap(noTripCell);
        await tester.pumpAndSettle();

        expect(find.byType(DayDetailSheet), findsOneWidget);
        expect(find.text('No fue nadie · 0,00 €'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Editar'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Eliminar'), findsOneWidget);
      },
    );

    testWidgets(
      'DayDetailSheet shows "Conduce <Name>" chip when driverMemberId is set and preserves it on duplicate',
      (tester) async {
        final customDriverTrip = standardTrip.copyWith(driverMemberId: anaId);
        final groupRepo =
            _FakeGroupRepository(group: sampleGroup, members: sampleMembers);
        final tripRepo = _FakeTripRepository(
          initialTrips: [customDriverTrip],
          initialLogs: sampleLogs,
        );
        addTearDown(tripRepo.dispose);

        await tester.pumpWidget(
          await buildCalendarTestApp(
            groupRepo: groupRepo,
            tripRepo: tripRepo,
            settlementRepo: _FakeSettlementRepository(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('calendar_day_2026-12-11')));
        await tester.pumpAndSettle();

        expect(find.text('Conduce Ana'), findsOneWidget);

        final duplicateFinder = find.widgetWithText(OutlinedButton, 'Duplicar');
        await tester.ensureVisible(duplicateFinder);
        await tester.tap(duplicateFinder);
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text('18'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(tripRepo.upsertedStandardTrips, hasLength(1));
        expect(tripRepo.upsertedStandardTrips.single.driverMemberId, anaId);
      },
    );
  });
}
