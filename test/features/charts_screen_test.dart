import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/core/utils/pin_hasher.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/domain/services/monthly_balance_calculator.dart';
import 'package:gasgroup/domain/services/whatsapp_summary_formatter.dart';
import 'package:gasgroup/features/charts/attendance_chart.dart';
import 'package:gasgroup/features/charts/charts_screen.dart';
import 'package:gasgroup/features/charts/fuel_history_chart.dart';
import 'package:gasgroup/features/charts/member_spend_chart.dart';
import 'package:gasgroup/features/charts/monthly_trend_chart.dart';
import 'package:gasgroup/features/charts/settlement_panel.dart';
import 'package:gasgroup/features/today/monthly_glance_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  _FakeGroupRepository({
    required this.group,
    required this.members,
  });

  final GroupConfig group;
  final List<Member> members;
  bool failWatchGroup = false;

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
    this.failWatchAllTrips = false,
    this.failWatchMonthTrips = false,
  }) : _trips = List<Trip>.from(initialTrips);

  final List<Trip> _trips;
  bool failWatchAllTrips;
  bool failWatchMonthTrips;

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) =>
      failWatchMonthTrips
          ? Stream<List<Trip>>.error(Exception('month trips error'))
          : Stream.value(
              _trips
                  .where((t) => t.groupId == groupId && t.yearMonth == yearMonth)
                  .toList(growable: false),
            );

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) => failWatchAllTrips
      ? Stream<List<Trip>>.error(Exception('all trips error'))
      : Stream.value(
          _trips
              .where((t) => t.groupId == groupId)
              .toList(growable: false),
        );

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) =>
      Stream.value(const <ActivityLogEntry>[]);

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteTrip({
    required String groupId,
    required String tripId,
    required String yearMonth,
    required String actorMemberId,
    required String actorName,
    required String tripSummary,
  }) =>
      throw UnimplementedError();
}

class _FakeSettlementRepository implements SettlementRepository {
  _FakeSettlementRepository({
    List<MonthlySettlement> initialSettlements = const [],
    Set<String> initialClosedMonths = const {},
    List<FuelPriceSnapshot> fuelHistory = const [],
    this.filterByLimitDays = false,
  })  : _settlements = List<MonthlySettlement>.from(initialSettlements),
        _closedMonths = Set<String>.from(initialClosedMonths),
        _fuelHistory = List<FuelPriceSnapshot>.from(fuelHistory);

  final List<MonthlySettlement> _settlements;
  final Set<String> _closedMonths;
  final List<FuelPriceSnapshot> _fuelHistory;
  final bool filterByLimitDays;

  final List<({String stationId, FuelType fuelType, int limitDays})>
      fetchFuelHistoryCalls = [];

  final Map<String, StreamController<List<MonthlySettlement>>>
      _settlementControllers = {};
  final StreamController<Set<String>> _closedController =
      StreamController<Set<String>>.broadcast();

  final List<
      ({
        String groupId,
        String yearMonth,
        String memberId,
        bool isPaid,
        double paidAmount,
      })> setMemberPaidCalls = [];

  final List<
      ({
        String groupId,
        String yearMonth,
        bool closed,
        String driverId,
      })> setMonthClosedCalls = [];

  void dispose() {
    for (final c in _settlementControllers.values) {
      c.close();
    }
    _closedController.close();
  }

  List<MonthlySettlement> _settlementsFor(String groupId, String yearMonth) {
    return _settlements
        .where((s) => s.groupId == groupId && s.yearMonth == yearMonth)
        .toList(growable: false);
  }

  void _emitSettlements(String groupId, String yearMonth) {
    final controller = _settlementControllers[yearMonth];
    if (controller != null && !controller.isClosed) {
      controller.add(_settlementsFor(groupId, yearMonth));
    }
  }

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) {
    final controller = _settlementControllers.putIfAbsent(
      yearMonth,
      () => StreamController<List<MonthlySettlement>>.broadcast(),
    );
    Future<void>.microtask(() {
      if (!controller.isClosed) {
        controller.add(_settlementsFor(groupId, yearMonth));
      }
    });
    return controller.stream;
  }

  @override
  Future<void> setMemberPaid({
    required String groupId,
    required String yearMonth,
    required String memberId,
    required bool isPaid,
    required double paidAmount,
  }) async {
    setMemberPaidCalls.add((
      groupId: groupId,
      yearMonth: yearMonth,
      memberId: memberId,
      isPaid: isPaid,
      paidAmount: paidAmount,
    ));

    final idx = _settlements.indexWhere(
      (s) =>
          s.groupId == groupId &&
          s.yearMonth == yearMonth &&
          s.memberId == memberId,
    );
    final updated = MonthlySettlement(
      id: idx >= 0 ? _settlements[idx].id : 'settle-$memberId',
      groupId: groupId,
      yearMonth: yearMonth,
      memberId: memberId,
      isPaid: isPaid,
      paidAmount: isPaid ? paidAmount : 0.0,
      paidAt: isPaid ? DateTime.utc(2026, 12, 11, 16, 0) : null,
    );
    if (idx >= 0) {
      _settlements[idx] = updated;
    } else {
      _settlements.add(updated);
    }
    _emitSettlements(groupId, yearMonth);
  }

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) {
    Future<void>.microtask(() {
      if (!_closedController.isClosed) {
        _closedController.add(Set<String>.unmodifiable(_closedMonths));
      }
    });
    return _closedController.stream;
  }

  @override
  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  }) async {
    setMonthClosedCalls.add((
      groupId: groupId,
      yearMonth: yearMonth,
      closed: closed,
      driverId: driverId,
    ));
    if (closed) {
      _closedMonths.add(yearMonth);
    } else {
      _closedMonths.remove(yearMonth);
    }
    if (!_closedController.isClosed) {
      _closedController.add(Set<String>.unmodifiable(_closedMonths));
    }
  }

  @override
  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  }) async {
    fetchFuelHistoryCalls.add((
      stationId: stationId,
      fuelType: fuelType,
      limitDays: limitDays,
    ));
    final nowUtc = DateTime.now().toUtc();
    final cutoff = nowUtc.subtract(Duration(days: limitDays));
    final cutoffDay = DateTime.utc(cutoff.year, cutoff.month, cutoff.day);

    return _fuelHistory.where((s) {
      if (s.stationId != stationId || s.fuelType != fuelType) return false;
      if (!filterByLimitDays) return true;
      final recordedDay = DateTime.utc(
        s.recordedDate.year,
        s.recordedDate.month,
        s.recordedDate.day,
      );
      return !recordedDay.isBefore(cutoffDay);
    }).toList(growable: false);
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
  const luisId = 'm-luis';
  const archivedId = 'm-marta';

  const baseGroup = GroupConfig(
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
      id: luisId,
      groupId: groupId,
      name: 'Luis',
      role: MemberRole.passenger,
      colorHex: '#F59E0B',
      avatarIcon: 'school',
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
      archivedAt: DateTime.utc(2026, 11, 20),
    ),
  ];

  // December trips:
  // - Dec 03: Carlos + Ana + Luis -> total 9.00 (3.00 each)
  // - Dec 10: Carlos + Ana        -> total 21.20 (10.60 each)
  // Totals in Dec:
  //   Carlos: spend = 13.60, savings = (9.00 - 3.00) + (21.20 - 10.60) = 6.00 + 10.60 = 16.60
  //   Ana:    spend = 13.60, savings = 16.60
  //   Luis:   spend = 3.00,  savings = 6.00
  final decTrip1 = Trip(
    id: 'trip-dec-1',
    groupId: groupId,
    tripDate: DateTime(2026, 12, 3),
    mode: TripMode.roundTrip,
    distanceKm: 24.0,
    fuelPricePerL: 1.450,
    fuelSourceLabel: 'Plenoil Torrejón',
    totalCost: 9.00,
    participants: const [
      TripParticipant(
        id: 'tp-1',
        tripId: 'trip-dec-1',
        memberId: driverId,
        leg: TripLeg.both,
        shareAmount: 3.00,
      ),
      TripParticipant(
        id: 'tp-2',
        tripId: 'trip-dec-1',
        memberId: anaId,
        leg: TripLeg.both,
        shareAmount: 3.00,
      ),
      TripParticipant(
        id: 'tp-3',
        tripId: 'trip-dec-1',
        memberId: luisId,
        leg: TripLeg.both,
        shareAmount: 3.00,
      ),
    ],
  );

  final decTrip2 = Trip(
    id: 'trip-dec-2',
    groupId: groupId,
    tripDate: DateTime(2026, 12, 10),
    mode: TripMode.roundTrip,
    distanceKm: 24.0,
    fuelPricePerL: 1.500,
    fuelSourceLabel: 'Plenoil Torrejón',
    totalCost: 21.20,
    participants: const [
      TripParticipant(
        id: 'tp-4',
        tripId: 'trip-dec-2',
        memberId: driverId,
        leg: TripLeg.both,
        shareAmount: 10.60,
      ),
      TripParticipant(
        id: 'tp-5',
        tripId: 'trip-dec-2',
        memberId: anaId,
        leg: TripLeg.both,
        shareAmount: 10.60,
      ),
    ],
  );

  // September trip (allTime only, outside lastThreeMonths for 2026-12):
  // Carlos + Marta Archivada -> total 10.00 (5.00 each)
  final sepTrip = Trip(
    id: 'trip-sep-1',
    groupId: groupId,
    tripDate: DateTime(2026, 9, 15),
    mode: TripMode.roundTrip,
    distanceKm: 24.0,
    fuelPricePerL: 1.380,
    fuelSourceLabel: 'Plenoil Torrejón',
    totalCost: 10.00,
    participants: const [
      TripParticipant(
        id: 'tp-6',
        tripId: 'trip-sep-1',
        memberId: driverId,
        leg: TripLeg.both,
        shareAmount: 5.00,
      ),
      TripParticipant(
        id: 'tp-7',
        tripId: 'trip-sep-1',
        memberId: archivedId,
        leg: TripLeg.both,
        shareAmount: 5.00,
      ),
    ],
  );

  final sampleFuelHistory = <FuelPriceSnapshot>[
    FuelPriceSnapshot(
      stationId: '1001',
      fuelType: FuelType.gasolina95,
      price: 1.399,
      recordedDate: DateTime(2026, 9, 15),
    ),
    FuelPriceSnapshot(
      stationId: '1001',
      fuelType: FuelType.gasolina95,
      price: 1.460,
      recordedDate: DateTime(2026, 12, 2),
    ),
    FuelPriceSnapshot(
      stationId: '1001',
      fuelType: FuelType.gasolina95,
      price: 1.520,
      recordedDate: DateTime(2026, 12, 10),
    ),
  ];

  Future<Widget> buildChartsTestApp({
    required GroupConfig group,
    required List<Member> members,
    required _FakeTripRepository tripRepo,
    required _FakeSettlementRepository settlementRepo,
    String activeMemberId = driverId,
    ActiveViewRole? roleOverride,
    String initialYearMonth = '2026-12',
    AppDisplayMode displayMode = AppDisplayMode.light,
    Future<void> Function(String text)? onShareText,
  }) async {
    SharedPreferences.setMockInitialValues({
      'gasgroup.active_group_id': group.id,
      'gasgroup.active_member_id': activeMemberId,
      if (roleOverride != null)
        'gasgroup.active_view_role_override': roleOverride.key,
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

    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        localPrefsStoreProvider.overrideWithValue(store),
        groupRepositoryProvider.overrideWithValue(
          _FakeGroupRepository(group: group, members: members),
        ),
        tripRepositoryProvider.overrideWithValue(tripRepo),
        settlementRepositoryProvider.overrideWithValue(settlementRepo),
        selectedYearMonthProvider
            .overrideWith(() => _FixedYearMonthNotifier(initialYearMonth)),
        if (onShareText != null)
          shareTextProvider.overrideWithValue(onShareText),
      ],
      child: MaterialApp(
        theme: theme,
        home: const ChartsScreen(),
      ),
    );
  }

  group('ChartsScreen & SettlementPanel', () {
    testWidgets(
      'renders all 4 chart cards, displays driver and friend "Ahorro por compartir", and updates when switching ChartPeriod',
      (tester) async {
        final tripRepo = _FakeTripRepository(
          initialTrips: [sepTrip, decTrip1, decTrip2],
        );
        final settlementRepo = _FakeSettlementRepository(
          fuelHistory: sampleFuelHistory,
        );
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Gráficas y Balance'), findsOneWidget);
        expect(find.text('Diciembre 2026'), findsOneWidget);

        // All 4 chart widgets and titles are present.
        expect(find.byType(FuelHistoryChart), findsOneWidget);
        expect(find.byType(MemberSpendChart), findsOneWidget);
        expect(find.byType(AttendanceChart), findsOneWidget);
        expect(find.byType(MonthlyTrendChart), findsOneWidget);
        expect(find.byType(SettlementPanel), findsOneWidget);

        expect(find.text('Evolución de la gasolina'), findsOneWidget);
        expect(find.text('Gasto y ahorro'), findsOneWidget);
        expect(find.text('Asistencia'), findsOneWidget);
        expect(find.text('Evolución mensual'), findsOneWidget);

        // "Ahorro por compartir" shows savings for both driver (Carlos) and friends (Ana, Luis).
        expect(find.text('Ahorro por compartir'), findsOneWidget);
        expect(find.text('16,60 €'), findsWidgets); // Carlos & Ana savings
        expect(find.text('6,00 €'), findsOneWidget); // Luis savings

        // In Mes actual (December), fuel min is 1,460 €/L and archived Marta is not in Dec trips.
        expect(find.textContaining('1,460 €/L'), findsOneWidget);
        expect(find.textContaining('1,520 €/L'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AttendanceChart),
            matching: find.textContaining('Marta Archivada'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(MonthlyTrendChart),
            matching: find.text('1 mes'),
          ),
          findsOneWidget,
        );

        // Switch ChartPeriod from "Mes actual" -> "Todo el curso".
        await tester.tap(find.text('Todo el curso'));
        await tester.pumpAndSettle();

        // Fuel chart updates min to September's 1,399 €/L.
        expect(find.textContaining('1,399 €/L'), findsOneWidget);

        // Driver savings increases from 16,60 € to 21,60 € (+5,00 € from Sep trip).
        expect(find.text('21,60 €'), findsOneWidget);

        // Archived member Marta Archivada is preserved in AttendanceChart for allTime.
        expect(
          find.descendant(
            of: find.byType(AttendanceChart),
            matching: find.textContaining('Marta Archivada'),
          ),
          findsOneWidget,
        );

        // MonthlyTrendChart updates from 1 mes -> 2 meses (Sep & Dic).
        expect(
          find.descendant(
            of: find.byType(MonthlyTrendChart),
            matching: find.text('2 meses'),
          ),
          findsOneWidget,
        );

        // Month stepper changes selectedYearMonthProvider.
        await tester.tap(find.byTooltip('Mes anterior'));
        await tester.pumpAndSettle();
        expect(find.text('Noviembre 2026'), findsOneWidget);
      },
    );

    testWidgets(
      'displays "Pagado 12,40 € · Ajuste pendiente: +1,20 €" when a paid member has a +1.20 delta and reconfirms payment',
      (tester) async {
        final tripRepo = _FakeTripRepository(
          initialTrips: [decTrip1, decTrip2],
        );
        final settlementRepo = _FakeSettlementRepository(
          initialSettlements: [
            MonthlySettlement(
              id: 'settle-ana',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: anaId,
              isPaid: true,
              paidAmount: 12.40,
              paidAt: DateTime.utc(2026, 12, 9),
            ),
          ],
        );
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
          ),
        );
        await tester.pumpAndSettle();

        // Ana owes 13.60, paid 12.40 -> delta +1.20.
        expect(
          find.text('Pagado 12,40 € · Ajuste pendiente: +1,20 €'),
          findsOneWidget,
        );
        // Luis is unpaid -> Pendiente.
        expect(find.text('Pendiente'), findsOneWidget);
        expect(find.text('Reconfirmar pago'), findsOneWidget);

        await tester.ensureVisible(find.text('Reconfirmar pago'));
        await tester.tap(find.text('Reconfirmar pago'));
        await tester.pumpAndSettle();

        expect(settlementRepo.setMemberPaidCalls, hasLength(1));
        final call = settlementRepo.setMemberPaidCalls.single;
        expect(call.memberId, anaId);
        expect(call.isPaid, isTrue);
        expect(call.paidAmount, 13.60);

        expect(
          find.text('Pagado 12,40 € · Ajuste pendiente: +1,20 €'),
          findsNothing,
        );
        expect(find.text('Pagado'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping "Compartir resumen WhatsApp" generates exact summary, copies to clipboard, and invokes share callback',
      (tester) async {
        final tripRepo = _FakeTripRepository(
          initialTrips: [decTrip1, decTrip2],
        );
        final settlementRepo = _FakeSettlementRepository(
          initialSettlements: [
            MonthlySettlement(
              id: 'settle-ana',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: anaId,
              isPaid: true,
              paidAmount: 12.40,
            ),
          ],
        );
        addTearDown(settlementRepo.dispose);

        String? sharedText;
        String? clipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            clipboardText = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            onShareText: (text) async {
              sharedText = text;
            },
          ),
        );
        await tester.pumpAndSettle();

        final expectedReport = MonthlyBalanceCalculator.compute(
          yearMonth: '2026-12',
          allMembers: sampleMembers,
          monthTrips: [decTrip1, decTrip2],
          settlements: [
            const MonthlySettlement(
              id: 'settle-ana',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: anaId,
              isPaid: true,
              paidAmount: 12.40,
            ),
          ],
          driverId: driverId,
        );
        final expectedSummary = WhatsappSummaryFormatter.format(
          groupName: baseGroup.name,
          report: expectedReport,
        );

        final shareBtn = find.text('Compartir resumen WhatsApp');
        await tester.ensureVisible(shareBtn);
        await tester.tap(shareBtn);
        await tester.pumpAndSettle();

        expect(sharedText, expectedSummary);
        expect(clipboardText, expectedSummary);
        expect(
          find.textContaining('Resumen'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'in driver role with PIN, toggling Pagado and Cerrar mes respects PIN dialog and invokes SettlementRepository; in passenger role controls are absent',
      (tester) async {
        final protectedGroup = baseGroup.copyWith(
          driverPinHash: PinHasher.hashPin('1234', groupId),
        );
        final tripRepo = _FakeTripRepository(
          initialTrips: [decTrip1, decTrip2],
        );
        final settlementRepo = _FakeSettlementRepository();
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: protectedGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            activeMemberId: driverId,
            roleOverride: ActiveViewRole.driver,
          ),
        );
        await tester.pumpAndSettle();

        // 1) Toggle Ana's Pagado switch, then cancel PIN -> no mutation.
        final anaSwitch = find.byKey(const ValueKey('settlement_paid_switch_$anaId'));
        expect(anaSwitch, findsOneWidget);
        await tester.ensureVisible(anaSwitch);
        await tester.tap(anaSwitch);
        await tester.pumpAndSettle();

        expect(find.text('PIN de conductor'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(settlementRepo.setMemberPaidCalls, isEmpty);

        // 2) Toggle Ana's Pagado switch and unlock with 1234 -> calls setMemberPaid.
        await tester.tap(anaSwitch);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '1234');
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(settlementRepo.setMemberPaidCalls, hasLength(1));
        expect(settlementRepo.setMemberPaidCalls.single.memberId, anaId);
        expect(settlementRepo.setMemberPaidCalls.single.isPaid, isTrue);
        expect(settlementRepo.setMemberPaidCalls.single.paidAmount, 13.60);
        expect(find.text('Pagado'), findsOneWidget);

        // 3) Tap Cerrar mes and unlock with 1234 -> calls setMonthClosed(true).
        final closeBtn = find.text('Cerrar mes');
        await tester.ensureVisible(closeBtn);
        await tester.tap(closeBtn);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '1234');
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(settlementRepo.setMonthClosedCalls, hasLength(1));
        expect(settlementRepo.setMonthClosedCalls.single.closed, isTrue);
        expect(settlementRepo.setMonthClosedCalls.single.driverId, driverId);
        expect(find.text('Reabrir mes'), findsOneWidget);

        // 4) Switch to ActiveViewRole.passenger -> driver mutation controls absent.
        await tester.pumpWidget(
          await buildChartsTestApp(
            group: protectedGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            activeMemberId: anaId,
            roleOverride: ActiveViewRole.passenger,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Switch), findsNothing);
        expect(find.text('Cerrar mes'), findsNothing);
        expect(find.text('Reabrir mes'), findsNothing);
        expect(find.text('Reconfirmar pago'), findsNothing);
        expect(find.text('Compartir resumen WhatsApp'), findsOneWidget);
      },
    );

    testWidgets(
      'renders crisp Spanish empty states across all 4 charts when there is no data',
      (tester) async {
        final tripRepo = _FakeTripRepository();
        final settlementRepo = _FakeSettlementRepository();
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            displayMode: AppDisplayMode.amoled,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Evolución de la gasolina'), findsOneWidget);
        expect(find.text('Sin historial de precios'), findsOneWidget);
        expect(find.text('Sin gastos registrados en este periodo'), findsOneWidget);
        expect(
          find.text('Sin asistencias registradas en este periodo'),
          findsOneWidget,
        );
        expect(find.text('Sin viajes para comparar meses'), findsOneWidget);
      },
    );

    testWidgets(
      'falls back to trip fuel prices when station snapshots are empty, supports 3 meses period, unmarks paid/reopens month, and fits 360px AMOLED viewport',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final octTrip = Trip(
          id: 'trip-oct-1',
          groupId: groupId,
          tripDate: DateTime(2026, 10, 14),
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.420,
          fuelSourceLabel: 'Manual',
          totalCost: 6.00,
          participants: const [
            TripParticipant(
              id: 'tp-oct-1',
              tripId: 'trip-oct-1',
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
            TripParticipant(
              id: 'tp-oct-2',
              tripId: 'trip-oct-1',
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
          ],
        );

        final tripRepo = _FakeTripRepository(
          initialTrips: [sepTrip, octTrip, decTrip1, decTrip2],
        );
        final settlementRepo = _FakeSettlementRepository(
          initialClosedMonths: const {'2026-12'},
          initialSettlements: [
            MonthlySettlement(
              id: 'settle-ana',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: anaId,
              isPaid: true,
              paidAmount: 13.60,
            ),
          ],
          // Empty station snapshots -> must fall back to trip fuelPricePerL.
          fuelHistory: const [],
        );
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            displayMode: AppDisplayMode.amoled,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Precios de viajes registrados'), findsOneWidget);
        expect(find.textContaining('1,450 €/L'), findsOneWidget);
        expect(find.textContaining('1,500 €/L'), findsOneWidget);

        // Switch to "3 meses" (Oct-Dec 2026): includes Oct (1.420), excludes Sep (1.380).
        await tester.tap(find.text('3 meses'));
        await tester.pumpAndSettle();

        expect(find.textContaining('1,420 €/L'), findsOneWidget);
        expect(find.textContaining('1,380 €/L'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(MonthlyTrendChart),
            matching: find.text('2 meses'),
          ),
          findsOneWidget,
        );

        // Toggle Ana from Pagado -> Pendiente (isPaid: false, paidAmount: 0.0).
        final anaSwitch =
            find.byKey(const ValueKey('settlement_paid_switch_$anaId'));
        await tester.ensureVisible(anaSwitch);
        await tester.tap(anaSwitch);
        await tester.pumpAndSettle();

        expect(settlementRepo.setMemberPaidCalls, hasLength(1));
        expect(settlementRepo.setMemberPaidCalls.single.isPaid, isFalse);
        expect(settlementRepo.setMemberPaidCalls.single.paidAmount, 0.0);

        // Reopen closed month.
        final reopenBtn = find.text('Reabrir mes');
        await tester.ensureVisible(reopenBtn);
        await tester.tap(reopenBtn);
        await tester.pumpAndSettle();

        expect(settlementRepo.setMonthClosedCalls, hasLength(1));
        expect(settlementRepo.setMonthClosedCalls.single.closed, isFalse);
        expect(find.text('Cerrar mes'), findsOneWidget);
      },
    );

    testWidgets(
      '3 meses fuel history lookback reaches start of 3-month window for past months and Todo el curso covers earliest trip',
      (tester) async {
        final today = normalizeCalendarDate(DateTime.now());
        final targetMonthDate = DateTime(today.year, today.month - 2, 1);
        final targetYearMonth = formatYearMonth(targetMonthDate);
        final windowStart =
            DateTime(targetMonthDate.year, targetMonthDate.month - 2, 1);
        final ancientDate = DateTime(today.year - 1, today.month - 2, 5);

        final utcToday = DateTime.utc(today.year, today.month, today.day);
        final utcWindowStart = DateTime.utc(
          windowStart.year,
          windowStart.month,
          windowStart.day,
        );
        final utcAncientDate = DateTime.utc(
          ancientDate.year,
          ancientDate.month,
          ancientDate.day,
        );
        final expectedThreeMonthMinDays =
            utcToday.difference(utcWindowStart).inDays + 2;
        final expectedAllTimeMinDays =
            utcToday.difference(utcAncientDate).inDays + 2;

        final targetMonthTrip = Trip(
          id: 'trip-target-month',
          groupId: groupId,
          tripDate: DateTime(targetMonthDate.year, targetMonthDate.month, 10),
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.410,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 6.00,
          participants: const [
            TripParticipant(
              id: 'tp-tm-1',
              tripId: 'trip-target-month',
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
            TripParticipant(
              id: 'tp-tm-2',
              tripId: 'trip-target-month',
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
          ],
        );

        final ancientTrip = Trip(
          id: 'trip-ancient',
          groupId: groupId,
          tripDate: ancientDate,
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.299,
          fuelSourceLabel: 'Plenoil Torrejón',
          totalCost: 6.00,
          participants: const [
            TripParticipant(
              id: 'tp-anc-1',
              tripId: 'trip-ancient',
              memberId: driverId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
            TripParticipant(
              id: 'tp-anc-2',
              tripId: 'trip-ancient',
              memberId: anaId,
              leg: TripLeg.both,
              shareAmount: 3.00,
            ),
          ],
        );

        final settlementRepo = _FakeSettlementRepository(
          filterByLimitDays: true,
          fuelHistory: [
            FuelPriceSnapshot(
              stationId: '1001',
              fuelType: FuelType.gasolina95,
              price: 1.299,
              recordedDate: ancientDate,
            ),
            FuelPriceSnapshot(
              stationId: '1001',
              fuelType: FuelType.gasolina95,
              price: 1.345,
              recordedDate: windowStart,
            ),
            FuelPriceSnapshot(
              stationId: '1001',
              fuelType: FuelType.gasolina95,
              price: 1.410,
              recordedDate: DateTime(
                targetMonthDate.year,
                targetMonthDate.month,
                15,
              ),
            ),
          ],
        );
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: _FakeTripRepository(
              initialTrips: [ancientTrip, targetMonthTrip],
            ),
            settlementRepo: settlementRepo,
            initialYearMonth: targetYearMonth,
          ),
        );
        await tester.pumpAndSettle();

        // Switch to "3 meses" while viewing a past month (e.g. 2026-10).
        await tester.tap(find.text('3 meses'));
        await tester.pumpAndSettle();

        expect(settlementRepo.fetchFuelHistoryCalls, isNotEmpty);
        final threeMonthCall = settlementRepo.fetchFuelHistoryCalls.last;
        expect(threeMonthCall.limitDays, greaterThan(90));
        expect(
          threeMonthCall.limitDays,
          greaterThanOrEqualTo(expectedThreeMonthMinDays),
        );
        // Snapshot at the start of the 3-month window (e.g. 2026-08-01) is included.
        expect(find.textContaining('1,345 €/L'), findsOneWidget);

        // Switch to "Todo el curso" and verify lookback reaches >365-day earliest trip.
        await tester.tap(find.text('Todo el curso'));
        await tester.pumpAndSettle();

        final allTimeCall = settlementRepo.fetchFuelHistoryCalls.last;
        expect(
          allTimeCall.limitDays,
          greaterThanOrEqualTo(expectedAllTimeMinDays),
        );
        expect(allTimeCall.limitDays, greaterThan(365));
        expect(find.textContaining('1,299 €/L'), findsOneWidget);
      },
    );

    testWidgets(
      'AttendanceChart keeps touched donut section radius inside its SizedBox bounds',
      (tester) async {
        final theme = ThemeEngine.buildTheme(
          colorTheme: AppColorTheme.minimal,
          displayMode: AppDisplayMode.light,
          platformBrightness: Brightness.light,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: AttendanceChart(
                  allMembers: sampleMembers,
                  periodTrips: [decTrip1, decTrip2],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final pieFinder = find.byType(PieChart);
        expect(pieFinder, findsOneWidget);

        final sizedBoxFinder = find.ancestor(
          of: pieFinder,
          matching: find.byType(SizedBox),
        );
        final donutBox = tester.widget<SizedBox>(sizedBoxFinder.first);
        final boxWidth = donutBox.width!;
        final boxHeight = donutBox.height!;
        expect(boxWidth, greaterThanOrEqualTo(160));
        expect(boxHeight, boxWidth);

        final initialPie = tester.widget<PieChart>(pieFinder);
        final initialMaxOuter = initialPie.data.centerSpaceRadius +
            initialPie.data.sections
                .map((s) => s.radius)
                .reduce((a, b) => a > b ? a : b);
        expect(initialMaxOuter, lessThan(boxWidth / 2));

        // Press down on the donut ring so PieTouchData activates _touchedIndex.
        final center = tester.getCenter(pieFinder);
        final ringRadius = initialPie.data.centerSpaceRadius +
            (initialPie.data.sections.first.radius / 2);
        final gesture = await tester.startGesture(
          center + Offset(ringRadius, 0),
        );
        await tester.pump();

        final touchedPie = tester.widget<PieChart>(pieFinder);
        final radii = touchedPie.data.sections.map((s) => s.radius).toList();
        final maxTouchedRadius = radii.reduce((a, b) => a > b ? a : b);
        final minUntouchedRadius = radii.reduce((a, b) => a < b ? a : b);
        expect(maxTouchedRadius, greaterThan(minUntouchedRadius));

        final touchedMaxOuter =
            touchedPie.data.centerSpaceRadius + maxTouchedRadius;
        expect(touchedMaxOuter, lessThanOrEqualTo(boxWidth / 2 - 4));
        expect(touchedMaxOuter, lessThanOrEqualTo(boxHeight / 2 - 4));

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'MonthlyTrendChart renders 12-month dataset on 360x780 viewport without overflow or x-axis label collisions',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Span 12 months across two calendar years (Feb 2026 .. Jan 2027)
        // to stress the longest multi-year labels ("Feb 26" .. "Ene 27").
        final twelveMonthTrips = <Trip>[
          for (var i = 0; i < 12; i++)
            Trip(
              id: 'trip-12m-$i',
              groupId: groupId,
              tripDate: DateTime(2026, 2 + i, 12),
              mode: TripMode.roundTrip,
              distanceKm: 24.0,
              fuelPricePerL: 1.45,
              fuelSourceLabel: 'Plenoil Torrejón',
              totalCost: 8.0 + i,
              participants: [
                TripParticipant(
                  id: 'tp-12m-$i-1',
                  tripId: 'trip-12m-$i',
                  memberId: driverId,
                  leg: TripLeg.both,
                  shareAmount: (8.0 + i) / 2,
                ),
                TripParticipant(
                  id: 'tp-12m-$i-2',
                  tripId: 'trip-12m-$i',
                  memberId: anaId,
                  leg: TripLeg.both,
                  shareAmount: (8.0 + i) / 2,
                ),
              ],
            ),
        ];

        final settlementRepo = _FakeSettlementRepository();
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: _FakeTripRepository(initialTrips: twelveMonthTrips),
            settlementRepo: settlementRepo,
            initialYearMonth: '2027-01',
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Todo el curso'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        final trendFinder = find.byType(MonthlyTrendChart);
        expect(
          find.descendant(of: trendFinder, matching: find.text('12 meses')),
          findsOneWidget,
        );

        final barChartFinder = find.descendant(
          of: trendFinder,
          matching: find.byType(BarChart),
        );
        final barChart = tester.widget<BarChart>(barChartFinder);
        expect(barChart.data.barGroups, hasLength(12));
        for (final group in barChart.data.barGroups) {
          expect(group.barsSpace, 2.0);
          for (final rod in group.barRods) {
            expect(rod.width, 6.0);
          }
        }

        // First & last x-axis labels are visible; intermediate labels are skipped.
        expect(
          find.descendant(of: barChartFinder, matching: find.text('Feb 26')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: barChartFinder, matching: find.text('Ene 27')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: barChartFinder, matching: find.text('Mar 26')),
          findsNothing,
        );

        // All rendered SideTitleWidgets in MonthlyTrendChart use fitInside and
        // bottom-axis labels neither collide horizontally nor clip outside chart bounds.
        final bottomAxisLabels = <Rect>[];
        final chartBox = tester.getRect(barChartFinder);
        for (final element
            in find.descendant(of: barChartFinder, matching: find.byType(SideTitleWidget)).evaluate()) {
          final sideTitle = element.widget as SideTitleWidget;
          if (sideTitle.meta.axisSide == AxisSide.bottom) {
            expect(sideTitle.fitInside.enabled, isTrue);
            final textFinder = find.descendant(
              of: find.byWidget(sideTitle),
              matching: find.byType(Text),
            );
            if (textFinder.evaluate().isNotEmpty) {
              bottomAxisLabels.add(tester.getRect(textFinder.first));
            }
          }
        }

        expect(bottomAxisLabels.length, inInclusiveRange(3, 5));
        bottomAxisLabels.sort((a, b) => a.left.compareTo(b.left));
        for (var i = 0; i < bottomAxisLabels.length; i++) {
          final rect = bottomAxisLabels[i];
          expect(rect.left, greaterThanOrEqualTo(chartBox.left));
          expect(rect.right, lessThanOrEqualTo(chartBox.right));
          if (i > 0) {
            expect(
              bottomAxisLabels[i - 1].right,
              lessThan(rect.left),
            );
          }
        }
      },
    );

    testWidgets(
      'shows Spanish error banner with Reintentar when trip streams fail and GroupLoadErrorCard when currentGroupProvider fails',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: baseGroup,
          members: sampleMembers,
        );
        final tripRepo = _FakeTripRepository(
          initialTrips: [decTrip1, decTrip2],
          failWatchAllTrips: true,
          failWatchMonthTrips: true,
        );
        final settlementRepo = _FakeSettlementRepository(
          fuelHistory: sampleFuelHistory,
        );
        addTearDown(settlementRepo.dispose);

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
              settlementRepositoryProvider.overrideWithValue(settlementRepo),
              selectedYearMonthProvider
                  .overrideWith(() => _FixedYearMonthNotifier('2026-12')),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const ChartsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudieron cargar los viajes para las gráficas.'),
          findsOneWidget,
        );
        expect(find.text('Reintentar'), findsOneWidget);
        expect(find.text('Sin gastos registrados en este periodo'), findsNothing);
        expect(
          find.text('Sin asistencias registradas en este periodo'),
          findsNothing,
        );
        expect(find.text('Sin viajes para comparar meses'), findsNothing);

        // Retry after streams recover.
        tripRepo.failWatchAllTrips = false;
        tripRepo.failWatchMonthTrips = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.byType(MemberSpendChart), findsOneWidget);
        expect(find.byType(AttendanceChart), findsOneWidget);
        expect(find.byType(MonthlyTrendChart), findsOneWidget);

        // Now fail currentGroupProvider on startup -> shows Reintentar + Volver al inicio.
        final offlineGroupRepo = _FakeGroupRepository(
          group: baseGroup,
          members: sampleMembers,
        )..failWatchGroup = true;

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(offlineGroupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider.overrideWithValue(settlementRepo),
              selectedYearMonthProvider
                  .overrideWith(() => _FixedYearMonthNotifier('2026-12')),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const ChartsScreen(),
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

        expect(find.text('Gráficas y Balance'), findsOneWidget);
        expect(find.text('GasGroup UAH'), findsOneWidget);

        // Fail on a fresh startup and tap Volver al inicio -> clears session.
        final logoutGroupRepo = _FakeGroupRepository(
          group: baseGroup,
          members: sampleMembers,
        )..failWatchGroup = true;

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(logoutGroupRepo),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider.overrideWithValue(settlementRepo),
              selectedYearMonthProvider
                  .overrideWith(() => _FixedYearMonthNotifier('2026-12')),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const ChartsScreen(),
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
      'charts exclude isNoTrip entries from trip counts and averages',
      (tester) async {
        final noTrip = Trip(
          id: 'trip-no-riders',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 15),
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 0.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil',
          totalCost: 0.0,
          notes: 'Sin viaje',
          participants: const [],
        );

        final tripRepo = _FakeTripRepository(
          initialTrips: [decTrip1, noTrip],
        );
        final settlementRepo = _FakeSettlementRepository();
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(AttendanceChart),
            matching: find.text('1 viaje'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SettlementPanel renders negative balance without Switch, Entre amigos card, and MonthlyGlanceCard avoids negative euros',
      (tester) async {
        // Dec 01: Carlos drives Luis -> Luis owes Carlos 2.00
        // Dec 02: Ana drives Carlos + Luis -> Carlos owes Ana 2.50, Luis owes Ana 2.50
        final crossTrip1 = Trip(
          id: 'cross-1',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 1),
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil',
          totalCost: 4.00,
          participants: const [
            TripParticipant(memberId: driverId, leg: TripLeg.both, shareAmount: 2.00),
            TripParticipant(memberId: luisId, leg: TripLeg.both, shareAmount: 2.00),
          ],
        );
        final crossTrip2 = Trip(
          id: 'cross-2',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 2),
          mode: TripMode.roundTrip,
          distanceKm: 24.0,
          fuelPricePerL: 1.500,
          fuelSourceLabel: 'Plenoil',
          totalCost: 7.50,
          driverMemberId: anaId,
          participants: const [
            TripParticipant(memberId: driverId, leg: TripLeg.both, shareAmount: 2.50),
            TripParticipant(memberId: anaId, leg: TripLeg.both, shareAmount: 2.50),
            TripParticipant(memberId: luisId, leg: TripLeg.both, shareAmount: 2.50),
          ],
        );

        final tripRepo = _FakeTripRepository(
          initialTrips: [crossTrip1, crossTrip2],
        );
        final settlementRepo = _FakeSettlementRepository();
        addTearDown(settlementRepo.dispose);

        await tester.pumpWidget(
          await buildChartsTestApp(
            group: baseGroup,
            members: sampleMembers,
            tripRepo: tripRepo,
            settlementRepo: settlementRepo,
            activeMemberId: driverId,
            roleOverride: ActiveViewRole.driver,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Carlos debe 2,50 €'), findsOneWidget);
        expect(find.text('A favor de Ana'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settlement_paid_switch_$anaId')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('settlement_paid_switch_$luisId')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settlement_other_debts_card')),
          findsOneWidget,
        );
        expect(find.text('Entre amigos'), findsOneWidget);
        expect(find.text('Luis → Ana'), findsOneWidget);
        expect(find.text('-2,50 €'), findsNothing);

        // Verify MonthlyGlanceCard for both driver and Ana avoids printing "-2,50 €".
        SharedPreferences.setMockInitialValues({
          'gasgroup.active_group_id': groupId,
          'gasgroup.active_member_id': anaId,
        });
        final prefs = await SharedPreferences.getInstance();
        final store = LocalPrefsStore(prefs);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(
                _FakeGroupRepository(group: baseGroup, members: sampleMembers),
              ),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider.overrideWithValue(settlementRepo),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const Scaffold(
                body: MonthlyGlanceCard(yearMonth: '2026-12'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Carlos te debe 2,50 €'), findsOneWidget);
        expect(find.text('A tu favor'), findsOneWidget);
        expect(find.text('-2,50 €'), findsNothing);

        // Driver view of MonthlyGlanceCard
        await store.setActiveMemberId(driverId);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              localPrefsStoreProvider.overrideWithValue(store),
              groupRepositoryProvider.overrideWithValue(
                _FakeGroupRepository(group: baseGroup, members: sampleMembers),
              ),
              tripRepositoryProvider.overrideWithValue(tripRepo),
              settlementRepositoryProvider.overrideWithValue(settlementRepo),
            ],
            child: MaterialApp(
              theme: ThemeEngine.buildTheme(
                colorTheme: AppColorTheme.minimal,
                displayMode: AppDisplayMode.light,
                platformBrightness: Brightness.light,
              ),
              home: const Scaffold(
                body: MonthlyGlanceCard(yearMonth: '2026-12'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Debes a amigos: 2,50 €'), findsOneWidget);
        expect(find.text('Debes a Ana: '), findsOneWidget);
        expect(find.text('-2,50 €'), findsNothing);
      },
    );
  });
}
