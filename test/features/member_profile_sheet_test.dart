import 'dart:async';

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
import 'package:gasgroup/features/profile/member_profile_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGroupRepository implements GroupRepository {
  _FakeGroupRepository({
    required this.group,
    required List<Member> members,
  }) : members = List<Member>.from(members);

  final GroupConfig group;
  final List<Member> members;
  final List<Member> updatedMembers = [];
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
        _groupController.add(group.id == groupId ? group : null);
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
  Future<void> updateGroupConfig(GroupConfig config) async {}

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> updateMember(Member member) async {
    updatedMembers.add(member);
    final idx = members.indexWhere((m) => m.id == member.id);
    if (idx >= 0) {
      members[idx] = member;
      if (!_membersController.isClosed) {
        _membersController.add(List<Member>.unmodifiable(members));
      }
    }
  }

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) async {}
}

class _FakeTripRepository implements TripRepository {
  _FakeTripRepository(this._trips);

  final List<Trip> _trips;

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) =>
      Stream.value(
        _trips.where((t) => t.yearMonth == yearMonth).toList(growable: false),
      );

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) =>
      Stream.value(List<Trip>.unmodifiable(_trips));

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
  _FakeSettlementRepository([this._settlements = const []]);

  final List<MonthlySettlement> _settlements;

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) =>
      Stream.value(
        _settlements
            .where((s) => s.yearMonth == yearMonth)
            .toList(growable: false),
      );

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) =>
      Stream.value(const <String>{});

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

void main() {
  const groupId = 'group-profile';
  const driverId = 'm-carlos';
  const anaId = 'm-ana';
  const hugoId = 'm-hugo';
  const leoId = 'm-leo';

  final sampleGroup = GroupConfig(
    id: groupId,
    inviteCode: 'GAS-429',
    name: 'GasGroup UAH',
    driverPinHash: PinHasher.hashPin('4829', groupId),
  );

  List<Member> buildMembers() => const [
        Member(
          id: driverId,
          groupId: groupId,
          name: 'Carlos',
          role: MemberRole.driver,
          colorHex: '#2563EB',
          avatarIcon: 'directions_car',
          isActive: true,
        ),
        Member(
          id: anaId,
          groupId: groupId,
          name: 'Ana',
          role: MemberRole.passenger,
          colorHex: '#10B981',
          avatarIcon: 'face',
          isActive: true,
        ),
        Member(
          id: hugoId,
          groupId: groupId,
          name: 'Hugo',
          role: MemberRole.passenger,
          colorHex: '#F59E0B',
          avatarIcon: 'school',
          isActive: true,
        ),
        Member(
          id: leoId,
          groupId: groupId,
          name: 'Leo',
          role: MemberRole.passenger,
          colorHex: '#EC4899',
          avatarIcon: 'bolt',
          isActive: true,
        ),
      ];

  final sampleTrips = [
    Trip(
      id: 't1',
      groupId: groupId,
      tripDate: DateTime(2026, 12, 11),
      mode: TripMode.roundTrip,
      distanceKm: 24.0,
      fuelPricePerL: 1.500,
      fuelSourceLabel: 'Plenoil',
      totalCost: 8.00,
      participants: const [
        TripParticipant(memberId: driverId, leg: TripLeg.both, shareAmount: 3.40),
        TripParticipant(memberId: anaId, leg: TripLeg.both, shareAmount: 3.40),
        TripParticipant(memberId: hugoId, leg: TripLeg.both, shareAmount: 1.20),
      ],
    ),
  ];

  Future<LocalPrefsStore> pumpProfileHarness(
    WidgetTester tester, {
    required _FakeGroupRepository groupRepo,
    required List<Trip> trips,
    required List<MonthlySettlement> settlements,
    required String activeMemberId,
    ActiveViewRole? roleOverride,
  }) async {
    SharedPreferences.setMockInitialValues({
      'gasgroup.active_group_id': groupId,
      'gasgroup.active_member_id': activeMemberId,
      if (roleOverride != null)
        'gasgroup.active_view_role_override': roleOverride.key,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LocalPrefsStore(prefs);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          localPrefsStoreProvider.overrideWithValue(store),
          groupRepositoryProvider.overrideWithValue(groupRepo),
          tripRepositoryProvider.overrideWithValue(_FakeTripRepository(trips)),
          settlementRepositoryProvider
              .overrideWithValue(_FakeSettlementRepository(settlements)),
        ],
        child: MaterialApp(
          theme: ThemeEngine.buildTheme(
            colorTheme: AppColorTheme.minimal,
            displayMode: AppDisplayMode.light,
            platformBrightness: Brightness.light,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const MemberProfileCard(yearMonth: '2026-12'),
                  FilledButton(
                    onPressed: () => showMemberProfileSheet(
                      context,
                      yearMonth: '2026-12',
                    ),
                    child: const Text('Abrir perfil'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  group('MemberProfileCard & showMemberProfileSheet', () {
    testWidgets(
      'displays passenger owed amount, paid status, adjustment delta, zero debt, and copies summary',
      (tester) async {
        String? clipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map<dynamic, dynamic>)['text']
                as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: buildMembers(),
        );
        addTearDown(groupRepo.dispose);

        // 1) Ana unpaid: Debes 3,40 € a Carlos
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: sampleTrips,
          settlements: const [],
          activeMemberId: anaId,
        );
        expect(find.text('Debes 3,40 € a Carlos'), findsOneWidget);

        await tester.tap(find.text('Abrir perfil'));
        await tester.pumpAndSettle();

        expect(find.text('Mi Perfil'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(MemberProfileSheet),
            matching: find.text('Pasajero'),
          ),
          findsOneWidget,
        );
        expect(find.text('Debes 3,40 € a Carlos'), findsWidgets);
        expect(find.text('4,60 €'), findsOneWidget); // savings = 8.00 - 3.40

        final copyBtn =
            find.byKey(const ValueKey('profile_copy_summary_button'));
        await tester.ensureVisible(copyBtn);
        await tester.pumpAndSettle();
        await tester.tap(copyBtn);
        await tester.pumpAndSettle();
        expect(clipboardText, contains('Debes 3,40 € a Carlos'));
        expect(clipboardText, contains('Ahorro por compartir: 4,60 €'));

        // 2) Hugo paid exact 1,20 € -> ¡Al día con Carlos! (1,20 € pagados)
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: sampleTrips,
          settlements: const [
            MonthlySettlement(
              id: 's-hugo',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: hugoId,
              isPaid: true,
              paidAmount: 1.20,
            ),
          ],
          activeMemberId: hugoId,
        );
        expect(
          find.text('¡Al día con Carlos! (1,20 € pagados)'),
          findsOneWidget,
        );

        // 3) Ana paid 2,00 € with pending delta +1,40 €
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: sampleTrips,
          settlements: const [
            MonthlySettlement(
              id: 's-ana',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: anaId,
              isPaid: true,
              paidAmount: 2.00,
            ),
          ],
          activeMemberId: anaId,
        );
        expect(
          find.text('Pagado 2,00 € a Carlos · Ajuste pendiente: +1,40 €'),
          findsOneWidget,
        );

        // 4) Leo has 0 trips -> Sin deuda este mes con Carlos (0,00 €)
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: sampleTrips,
          settlements: const [],
          activeMemberId: leoId,
        );
        expect(
          find.text('Sin deuda este mes con Carlos (0,00 €)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'displays driver collectible breakdown, allows passenger self-edit without PIN, and switches active person',
      (tester) async {
        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: buildMembers(),
        );
        addTearDown(groupRepo.dispose);

        final store = await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: sampleTrips,
          settlements: const [
            MonthlySettlement(
              id: 's-hugo',
              groupId: groupId,
              yearMonth: '2026-12',
              memberId: hugoId,
              isPaid: true,
              paidAmount: 1.20,
            ),
          ],
          activeMemberId: driverId,
          roleOverride: ActiveViewRole.passenger,
        );

        expect(
          find.text('Eres el conductor · Te deben 3,40 € en total'),
          findsOneWidget,
        );

        // Tap MemberProfileCard directly to open sheet.
        await tester.tap(find.byKey(const ValueKey('member_profile_card')));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(MemberProfileSheet),
            matching: find.text('Conductor'),
          ),
          findsOneWidget,
        );
        expect(find.text('Ana te debe 3,40 € · Pendiente'), findsOneWidget);
        expect(find.text('Hugo · Pagado'), findsOneWidget);

        // Switch active person to Ana -> closes neither group nor sheet, updates balance and clears role override.
        final switchBtn = find.byKey(const ValueKey('switch_member_button'));
        await tester.ensureVisible(switchBtn);
        await tester.tap(switchBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('switch_member_option_$anaId')));
        await tester.pumpAndSettle();

        expect(store.activeGroupId, groupId);
        expect(store.activeMemberId, anaId);
        expect(store.activeViewRoleOverride, isNull);
        expect(find.text('Debes 3,40 € a Carlos'), findsWidgets);

        // Edit own profile as passenger WITHOUT Driver PIN dialog!
        final editOwnBtn =
            find.byKey(const ValueKey('edit_own_profile_button'));
        await tester.ensureVisible(editOwnBtn);
        await tester.tap(editOwnBtn);
        await tester.pumpAndSettle();

        expect(find.text('PIN de conductor'), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('own_profile_name_field')),
          'Anita',
        );
        await tester.tap(find.byKey(const ValueKey('appearance_color_#F97316')));
        await tester.pumpAndSettle();

        final petsIcon = find.byKey(const ValueKey('appearance_icon_pets'));
        await tester.ensureVisible(petsIcon);
        await tester.tap(petsIcon);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('own_profile_save_button')));
        await tester.pumpAndSettle();

        expect(groupRepo.updatedMembers, hasLength(1));
        expect(groupRepo.updatedMembers.single.id, anaId);
        expect(groupRepo.updatedMembers.single.name, 'Anita');
        expect(groupRepo.updatedMembers.single.colorHex, '#F97316');
        expect(groupRepo.updatedMembers.single.avatarIcon, 'pets');
        expect(find.text('Anita'), findsWidgets);
      },
    );

    testWidgets(
      'displays cross-driver negative balance wording, "Con otros amigos" section for passengers, and driver owed summary',
      (tester) async {
        // 1) Carlos drives Ana once: Ana owes Carlos 0.50
        // 2) Ana drives Carlos + Hugo: Carlos owes Ana 3.00, Hugo owes Ana 3.00 -> Ana net vs Carlos = -2.50
        // 3) Leo drives Ana once: Ana owes Leo 1.50
        final crossTrips = [
          Trip(
            id: 'ct-1',
            groupId: groupId,
            tripDate: DateTime(2026, 12, 1),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.500,
            fuelSourceLabel: 'Plenoil',
            totalCost: 1.00,
            participants: const [
              TripParticipant(memberId: driverId, leg: TripLeg.both, shareAmount: 0.50),
              TripParticipant(memberId: anaId, leg: TripLeg.both, shareAmount: 0.50),
            ],
          ),
          Trip(
            id: 'ct-2',
            groupId: groupId,
            tripDate: DateTime(2026, 12, 2),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.500,
            fuelSourceLabel: 'Plenoil',
            totalCost: 9.00,
            driverMemberId: anaId,
            participants: const [
              TripParticipant(memberId: driverId, leg: TripLeg.both, shareAmount: 3.00),
              TripParticipant(memberId: anaId, leg: TripLeg.both, shareAmount: 3.00),
              TripParticipant(memberId: hugoId, leg: TripLeg.both, shareAmount: 3.00),
            ],
          ),
          Trip(
            id: 'ct-3',
            groupId: groupId,
            tripDate: DateTime(2026, 12, 3),
            mode: TripMode.roundTrip,
            distanceKm: 24.0,
            fuelPricePerL: 1.500,
            fuelSourceLabel: 'Plenoil',
            totalCost: 3.00,
            driverMemberId: leoId,
            participants: const [
              TripParticipant(memberId: leoId, leg: TripLeg.both, shareAmount: 1.50),
              TripParticipant(memberId: anaId, leg: TripLeg.both, shareAmount: 1.50),
            ],
          ),
        ];

        final groupRepo = _FakeGroupRepository(
          group: sampleGroup,
          members: buildMembers(),
        );
        addTearDown(groupRepo.dispose);

        // Passenger view for Ana: Carlos owes Ana 2,50 €, plus Con otros amigos (Hugo te debe 3,00 € & Debes 1,50 € a Leo)
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: crossTrips,
          settlements: const [],
          activeMemberId: anaId,
        );

        expect(
          find.text(
            'Carlos te debe 2,50 € (compensado con tus viajes como conductor)',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Abrir perfil'));
        await tester.pumpAndSettle();

        expect(find.text('Con otros amigos'), findsOneWidget);
        expect(find.text('Hugo te debe 3,00 €'), findsOneWidget);
        expect(find.text('Debes 1,50 € a Leo'), findsOneWidget);

        Navigator.of(tester.element(find.byType(MemberProfileSheet))).pop();
        await tester.pumpAndSettle();

        // Regular driver view for Carlos: Debes 2,50 € a Ana, totalOwedByRegularDriver 2,50 €, Entre amigos
        await pumpProfileHarness(
          tester,
          groupRepo: groupRepo,
          trips: crossTrips,
          settlements: const [],
          activeMemberId: driverId,
        );

        await tester.tap(find.byKey(const ValueKey('member_profile_card')));
        await tester.pumpAndSettle();

        expect(
          find.text('Debes 2,50 € en total por sus viajes'),
          findsOneWidget,
        );
        expect(find.text('Debes 2,50 € a Ana'), findsOneWidget);
        expect(find.text('Entre amigos'), findsOneWidget);
        expect(find.text('Hugo → Ana'), findsOneWidget);
        expect(find.text('Ana → Leo'), findsOneWidget);
      },
    );
  });
}
