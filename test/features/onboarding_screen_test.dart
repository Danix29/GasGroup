import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/app.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/core/utils/pin_hasher.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/settlement_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/features/onboarding/driver_pin_dialog.dart';
import 'package:gasgroup/features/onboarding/onboarding_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  final Map<String, GroupConfig> groups = {};
  final Map<String, List<Member>> membersByGroup = {};
  final Map<String, StreamController<GroupConfig?>> _groupControllers = {};
  final Map<String, StreamController<List<Member>>> _memberControllers = {};

  int createGroupCallCount = 0;
  int updateGroupConfigCallCount = 0;
  String? lastSearchedInviteCode;
  int _groupSeq = 0;
  int _memberSeq = 0;

  void seedGroup(GroupConfig group, List<Member> members) {
    groups[group.id] = group;
    membersByGroup[group.id] = List<Member>.from(members);
  }

  void dispose() {
    for (final c in _groupControllers.values) {
      c.close();
    }
    for (final c in _memberControllers.values) {
      c.close();
    }
  }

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
  }) async {
    createGroupCallCount++;
    _groupSeq++;
    final resolvedGroupId =
        (groupId != null && groupId.isNotEmpty) ? groupId : 'group-$_groupSeq';
    final group = GroupConfig(
      id: resolvedGroupId,
      inviteCode: 'GAS-90$_groupSeq',
      name: name,
      baseDistanceKm: baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelType: fuelType,
      driverPinHash: driverPinHash,
      consumptionProfile: consumptionProfile,
    );
    groups[resolvedGroupId] = group;

    final createdMembers = <Member>[
      Member(
        id: 'member-${++_memberSeq}',
        groupId: resolvedGroupId,
        name: driverName,
        role: MemberRole.driver,
        colorHex: driverColorHex,
        avatarIcon: driverAvatarIcon,
      ),
      for (final friend in initialFriends)
        Member(
          id: 'member-${++_memberSeq}',
          groupId: resolvedGroupId,
          name: friend.name,
          role: MemberRole.passenger,
          colorHex: friend.colorHex,
          avatarIcon: friend.avatarIcon,
        ),
    ];
    membersByGroup[resolvedGroupId] = createdMembers;
    _groupControllers[resolvedGroupId]?.add(group);
    _memberControllers[resolvedGroupId]
        ?.add(List<Member>.unmodifiable(createdMembers));
    return group;
  }

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async {
    lastSearchedInviteCode = inviteCode;
    final normalized = inviteCode.trim().toUpperCase();
    for (final group in groups.values) {
      if (group.inviteCode.toUpperCase() == normalized) {
        return group;
      }
    }
    return null;
  }

  @override
  Future<GroupConfig?> getGroupById(String groupId) async => groups[groupId];

  @override
  Stream<GroupConfig?> watchGroup(String groupId) {
    final controller = _groupControllers.putIfAbsent(
      groupId,
      () => StreamController<GroupConfig?>.broadcast(),
    );
    Future<void>.microtask(() {
      if (!controller.isClosed) {
        controller.add(groups[groupId]);
      }
    });
    return controller.stream;
  }

  @override
  Stream<List<Member>> watchMembers(String groupId) {
    final controller = _memberControllers.putIfAbsent(
      groupId,
      () => StreamController<List<Member>>.broadcast(),
    );
    Future<void>.microtask(() {
      if (!controller.isClosed) {
        controller.add(
          List<Member>.unmodifiable(membersByGroup[groupId] ?? const []),
        );
      }
    });
    return controller.stream;
  }

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {
    updateGroupConfigCallCount++;
    groups[config.id] = config;
    _groupControllers[config.id]?.add(config);
  }

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) async {
    final member = Member(
      id: 'member-${++_memberSeq}',
      groupId: groupId,
      name: name,
      role: MemberRole.passenger,
      colorHex: colorHex,
      avatarIcon: avatarIcon,
    );
    final list = membersByGroup.putIfAbsent(groupId, () => []);
    list.add(member);
    _memberControllers[groupId]?.add(List<Member>.unmodifiable(list));
    return member;
  }

  @override
  Future<void> updateMember(Member member) async {
    final list = membersByGroup[member.groupId];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == member.id);
    if (idx >= 0) {
      list[idx] = member;
      _memberControllers[member.groupId]?.add(List<Member>.unmodifiable(list));
    }
  }

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) async {}
}

class _FakeTripRepository implements TripRepository {
  @override
  Future<void> deleteTrip({
    required String groupId,
    required String tripId,
    required String yearMonth,
    required String actorMemberId,
    required String actorName,
    required String tripSummary,
  }) async {}

  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async =>
      trip;

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async =>
      trip;

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async =>
      trip;

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) =>
      Stream.value(const <ActivityLogEntry>[]);

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) =>
      Stream.value(const <Trip>[]);

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) =>
      Stream.value(const <Trip>[]);
}

class _FakeSettlementRepository implements SettlementRepository {
  @override
  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  }) async {}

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
  Stream<Set<String>> watchClosedMonths(String groupId) =>
      Stream.value(const <String>{});

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) =>
      Stream.value(const <MonthlySettlement>[]);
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
          price: 1.489,
          schedule: '24H',
        ),
      ],
      municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.489},
      isFromCache: false,
      fetchedAt: DateTime.utc(2026, 12, 11, 10, 0),
    );
  }
}

void main() {
  Future<LocalPrefsStore> createPrefsStore([
    Map<String, Object> initialValues = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(initialValues);
    final prefs = await SharedPreferences.getInstance();
    return LocalPrefsStore(prefs);
  }

  Widget buildTestApp({
    required LocalPrefsStore store,
    required _FakeGroupRepository groupRepo,
  }) {
    return ProviderScope(
      overrides: [
        localPrefsStoreProvider.overrideWithValue(store),
        groupRepositoryProvider.overrideWithValue(groupRepo),
        tripRepositoryProvider.overrideWithValue(_FakeTripRepository()),
        settlementRepositoryProvider
            .overrideWithValue(_FakeSettlementRepository()),
        fuelPriceServiceProvider.overrideWithValue(_FakeFuelPriceService()),
      ],
      child: const GasGroupApp(),
    );
  }

  group('OnboardingScreen & App Shell', () {
    testWidgets(
      'renders both "Crear grupo" and "Unirse con código" options on launch',
      (tester) async {
        final store = await createPrefsStore();
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.text('Crear grupo'), findsOneWidget);
        expect(find.text('Unirse con código'), findsOneWidget);
      },
    );

    testWidgets(
      'creating a group defaults to 4 member fields, 24.0 km, 6.5 L/100km, saves session + optional PIN, and enters 4-tab shell',
      (tester) async {
        final store = await createPrefsStore();
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Crear grupo'));
        await tester.pumpAndSettle();

        // Default values & 4 member fields (1 driver + 3 friends).
        expect(find.widgetWithText(TextFormField, 'GasGroup UAH'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, '24.0'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, '6.5'), findsOneWidget);
        expect(find.text('Gasolina 95 E5'), findsOneWidget);

        expect(find.widgetWithText(TextFormField, 'Tu nombre (Conductor)'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Amigo 1'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Amigo 2'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Amigo 3'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tu nombre (Conductor)'),
          'Carlos',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Amigo 1'),
          'Ana',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Amigo 2'),
          'Hugo',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Amigo 3'),
          'Leo',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'PIN de conductor (opcional, 4 dígitos)'),
          '1234',
        );

        final submitFinder = find.text('Crear grupo y continuar');
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();

        expect(groupRepo.createGroupCallCount, 1);
        expect(groupRepo.updateGroupConfigCallCount, 0);
        final createdGroup = groupRepo.groups.values.single;
        expect(createdGroup.name, 'GasGroup UAH');
        expect(createdGroup.baseDistanceKm, 24.0);
        expect(createdGroup.consumptionLPer100Km, 6.5);
        expect(createdGroup.fuelType, FuelType.gasolina95);
        expect(createdGroup.driverPinHash, isNotNull);
        expect(
          PinHasher.verifyPin('1234', createdGroup.id, createdGroup.driverPinHash!),
          isTrue,
        );

        final createdMembers = groupRepo.membersByGroup[createdGroup.id]!;
        expect(createdMembers.map((m) => m.name).toList(), [
          'Carlos',
          'Ana',
          'Hugo',
          'Leo',
        ]);
        expect(createdMembers.first.isDriver, isTrue);

        // Generated invite code dialog with copy button appears.
        expect(find.text(createdGroup.inviteCode), findsOneWidget);
        expect(find.text('Copiar código'), findsOneWidget);

        await tester.tap(find.text('Entrar al grupo'));
        await tester.pumpAndSettle();

        // Session saved and navigated into 4-tab shell.
        expect(store.activeGroupId, createdGroup.id);
        expect(store.activeMemberId, createdMembers.first.id);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('Hoy'), findsWidgets);
        expect(find.text('Calendario'), findsOneWidget);
        expect(find.text('Gráficas'), findsOneWidget);
        expect(find.text('Ajustes'), findsOneWidget);
      },
    );

    testWidgets(
      'supports adding and removing initial friend rows during group creation',
      (tester) async {
        final store = await createPrefsStore();
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Crear grupo'));
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, 'Amigo 3'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Amigo 4'), findsNothing);

        final addFriendBtn = find.text('Añadir amigo');
        await tester.ensureVisible(addFriendBtn);
        await tester.tap(addFriendBtn);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, 'Amigo 4'), findsOneWidget);

        await tester.tap(find.byTooltip('Eliminar amigo').last);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, 'Amigo 4'), findsNothing);
      },
    );

    testWidgets(
      'joining with code GAS-429 filters out archived members, saves selected member, and navigates to shell',
      (tester) async {
        final store = await createPrefsStore({
          'gasgroup.start_tab': StartTabPreference.calendar.key,
        });
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        const existingGroup = GroupConfig(
          id: 'group-429',
          inviteCode: 'GAS-429',
          name: 'Grupo UAH Mañana',
        );
        groupRepo.seedGroup(existingGroup, [
          const Member(
            id: 'm-driver',
            groupId: 'group-429',
            name: 'Carlos',
            role: MemberRole.driver,
            colorHex: '#2563EB',
            avatarIcon: 'directions_car',
            isActive: true,
          ),
          const Member(
            id: 'm-ana',
            groupId: 'group-429',
            name: 'Ana',
            role: MemberRole.passenger,
            colorHex: '#10B981',
            avatarIcon: 'face',
            isActive: true,
          ),
          Member(
            id: 'm-archived',
            groupId: 'group-429',
            name: 'Marta Archivada',
            role: MemberRole.passenger,
            colorHex: '#F59E0B',
            avatarIcon: 'person',
            isActive: false,
            archivedAt: DateTime.utc(2026, 11, 1),
          ),
        ]);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Unirse con código'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Código de invitación'),
          'gas-429',
        );
        await tester.pump();
        final codeField = tester.widget<TextFormField>(
          find.widgetWithText(TextFormField, 'Código de invitación'),
        );
        expect(codeField.controller?.text, 'GAS-429');

        await tester.tap(find.text('Buscar grupo'));
        await tester.pumpAndSettle();

        expect(groupRepo.lastSearchedInviteCode, 'GAS-429');
        expect(find.text('Carlos'), findsOneWidget);
        expect(find.text('Ana'), findsOneWidget);
        expect(find.text('Marta Archivada'), findsNothing);

        final anaCard = find.text('Ana');
        await tester.ensureVisible(anaCard);
        await tester.tap(anaCard);
        await tester.pumpAndSettle();

        final joinButton = find.text('Unirse al grupo');
        await tester.ensureVisible(joinButton);
        await tester.tap(joinButton);
        await tester.pumpAndSettle();

        expect(store.activeGroupId, 'group-429');
        expect(store.activeMemberId, 'm-ana');
        expect(find.byType(NavigationBar), findsOneWidget);

        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, 1); // StartTabPreference.calendar
      },
    );

    testWidgets(
      'stale session with non-existent groupId clears session and redirects cleanly to OnboardingScreen',
      (tester) async {
        final store = await createPrefsStore({
          'gasgroup.active_group_id': 'deleted-group-id',
          'gasgroup.active_member_id': 'deleted-member-id',
        });
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
      },
    );

    testWidgets(
      'stale session with missing memberId in an existing group clears session and redirects cleanly to OnboardingScreen',
      (tester) async {
        final store = await createPrefsStore({
          'gasgroup.active_group_id': 'group-1',
          'gasgroup.active_member_id': 'missing-member-id',
        });
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        groupRepo.seedGroup(
          const GroupConfig(
            id: 'group-1',
            inviteCode: 'GAS-111',
            name: 'GasGroup UAH',
          ),
          const [
            Member(
              id: 'm-driver',
              groupId: 'group-1',
              name: 'Carlos',
              role: MemberRole.driver,
              colorHex: '#2563EB',
              avatarIcon: 'directions_car',
            ),
          ],
        );

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(store.activeGroupId, isNull);
        expect(store.activeMemberId, isNull);
      },
    );

    testWidgets(
      'opens visual icon and color picker for driver and friend rows and saves selected appearance',
      (tester) async {
        final store = await createPrefsStore();
        final groupRepo = _FakeGroupRepository();
        addTearDown(groupRepo.dispose);

        await tester.pumpWidget(buildTestApp(store: store, groupRepo: groupRepo));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Crear grupo'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Elegir icono y color'), findsNWidgets(4));

        // Pick icon & color for driver.
        final driverBadge =
            find.byKey(const ValueKey('driver_appearance_button'));
        await tester.ensureVisible(driverBadge);
        await tester.tap(driverBadge);
        await tester.pumpAndSettle();
        expect(find.text('Icono y color del conductor'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('appearance_color_#F97316')));
        await tester.pumpAndSettle();
        final rocketTile = find.byKey(
          const ValueKey('appearance_icon_rocket_launch'),
        );
        await tester.ensureVisible(rocketTile);
        await tester.tap(rocketTile);
        await tester.pumpAndSettle();
        final applyBtn1 = find.byKey(const ValueKey('appearance_picker_apply'));
        await tester.ensureVisible(applyBtn1);
        await tester.tap(applyBtn1);
        await tester.pumpAndSettle();

        // Pick icon & color for Amigo 1.
        final friendBadge = find.byKey(
          const ValueKey('friend_appearance_button_0'),
        );
        await tester.ensureVisible(friendBadge);
        await tester.tap(friendBadge);
        await tester.pumpAndSettle();
        expect(find.text('Icono y color de Amigo 1'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('appearance_color_#6366F1')));
        await tester.pumpAndSettle();
        final petsTile = find.byKey(const ValueKey('appearance_icon_pets'));
        await tester.ensureVisible(petsTile);
        await tester.tap(petsTile);
        await tester.pumpAndSettle();
        final applyBtn2 = find.byKey(const ValueKey('appearance_picker_apply'));
        await tester.ensureVisible(applyBtn2);
        await tester.tap(applyBtn2);
        await tester.pumpAndSettle();

        final driverField =
            find.widgetWithText(TextFormField, 'Tu nombre (Conductor)');
        await tester.ensureVisible(driverField);
        await tester.pumpAndSettle();
        await tester.enterText(driverField, 'Carlos');
        await tester.pumpAndSettle();
        final friendField = find.widgetWithText(TextFormField, 'Amigo 1');
        await tester.ensureVisible(friendField);
        await tester.pumpAndSettle();
        await tester.enterText(friendField, 'Ana');
        await tester.pumpAndSettle();

        final submitBtn =
            find.widgetWithText(FilledButton, 'Crear grupo y continuar');
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        final createdGroup = groupRepo.groups.values.single;
        final createdMembers = groupRepo.membersByGroup[createdGroup.id]!;
        expect(createdMembers[0].colorHex, '#F97316');
        expect(createdMembers[0].avatarIcon, 'rocket_launch');
        expect(createdMembers[1].colorHex, '#6366F1');
        expect(createdMembers[1].avatarIcon, 'pets');
      },
    );
  });

  group('showDriverPinDialog', () {
    testWidgets('returns true immediately when pinHash is null or empty', (
      tester,
    ) async {
      bool? nullResult;
      bool? emptyResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      nullResult = await showDriverPinDialog(
                        context,
                        groupId: 'group-1',
                        pinHash: null,
                      );
                    },
                    child: const Text('Null PIN'),
                  ),
                  TextButton(
                    onPressed: () async {
                      emptyResult = await showDriverPinDialog(
                        context,
                        groupId: 'group-1',
                        pinHash: '',
                      );
                    },
                    child: const Text('Empty PIN'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Null PIN'));
      await tester.pumpAndSettle();
      expect(nullResult, isTrue);
      expect(find.byType(AlertDialog), findsNothing);

      await tester.tap(find.text('Empty PIN'));
      await tester.pumpAndSettle();
      expect(emptyResult, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets(
      'rejects wrong PIN with Spanish error and returns true on valid 4-digit PIN',
      (tester) async {
        const groupId = 'group-pin';
        final pinHash = PinHasher.hashPin('4829', groupId);
        bool? result;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showDriverPinDialog(
                      context,
                      groupId: groupId,
                      pinHash: pinHash,
                    );
                  },
                  child: const Text('Open PIN'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open PIN'));
        await tester.pumpAndSettle();

        expect(find.text('PIN de conductor'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '0000');
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(result, isNull);
        expect(find.text('PIN incorrecto'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '4829');
        await tester.tap(find.text('Desbloquear'));
        await tester.pumpAndSettle();

        expect(result, isTrue);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets('returns false when user cancels PIN dialog', (tester) async {
      const groupId = 'group-pin';
      final pinHash = PinHasher.hashPin('4829', groupId);
      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDriverPinDialog(
                    context,
                    groupId: groupId,
                    pinHash: pinHash,
                  );
                },
                child: const Text('Open PIN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open PIN'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });
  });
}
