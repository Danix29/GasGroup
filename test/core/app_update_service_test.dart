import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/app/providers.dart';
import 'package:gasgroup/core/services/app_update_service.dart';
import 'package:gasgroup/core/theme/local_prefs_store.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/data/services/fuel_price_service.dart';
import 'package:gasgroup/features/settings/settings_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubGroupRepo implements GroupRepository {
  final group = const GroupConfig(id: 'g1', inviteCode: 'GAS-1', name: 'Test');
  final members = const [
    Member(
      id: 'm1',
      groupId: 'g1',
      name: 'Dani',
      role: MemberRole.driver,
      colorHex: '#2563EB',
      avatarIcon: 'directions_car',
    ),
  ];

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) =>
      throw UnimplementedError();

  @override
  Future<GroupConfig> createGroup({
    String? groupId,
    required String name,
    required double baseDistanceKm,
    required double consumptionLPer100Km,
    required FuelType fuelType,
    required String driverName,
    required String driverColorHex,
    required String driverAvatarIcon,
    required List<({String avatarIcon, String colorHex, String name})>
        initialFriends,
    String? driverPinHash,
    ConsumptionProfile? consumptionProfile,
  }) =>
      throw UnimplementedError();

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async => group;

  @override
  Future<GroupConfig?> getGroupById(String groupId) async => group;

  @override
  Future<void> setMemberArchived(String memberId, {required bool archived}) async {}

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {}

  @override
  Future<void> updateMember(Member member) async {}

  @override
  Stream<GroupConfig?> watchGroup(String groupId) => Stream.value(group);

  @override
  Stream<List<Member>> watchMembers(String groupId) => Stream.value(members);
}

class _StubTripRepo implements TripRepository {
  @override
  Future<Trip> createSpecialTrip({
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
  }) async {}

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) =>
      throw UnimplementedError();

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(String groupId, {int limit = 50}) =>
      Stream.value(const []);

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) => Stream.value(const []);

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) =>
      Stream.value(const []);
}

class _StubFuelService implements FuelPriceService {
  @override
  Future<FuelFetchResult> fetchMadridStations({
    required FuelType fuelType,
    List<String> municipalities = const ['TORREJÓN DE ARDOZ', 'ALCALÁ DE HENARES'],
    String? selectedStationId,
  }) async {
    return FuelFetchResult(
      stations: const [],
      municipalityAverages: const {'TORREJÓN DE ARDOZ': 1.40},
      isFromCache: false,
      fetchedAt: DateTime.now(),
    );
  }
}

void main() {
  group('AppUpdateService', () {
    test('isRemoteNewer compares semantic version and build_number', () {
      expect(
        AppUpdateService.isRemoteNewer(
          currentVersion: '1.2.0',
          currentBuild: '2',
          remoteVersion: '1.2.1',
          remoteBuild: '2',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isRemoteNewer(
          currentVersion: '1.2.0',
          currentBuild: '2',
          remoteVersion: '1.2.0',
          remoteBuild: '3',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isRemoteNewer(
          currentVersion: '1.2.0',
          currentBuild: '2',
          remoteVersion: '1.2.0',
          remoteBuild: '2',
        ),
        isFalse,
      );
      expect(
        AppUpdateService.isRemoteNewer(
          currentVersion: '1.3.0',
          currentBuild: '1',
          remoteVersion: '1.2.9',
          remoteBuild: '99',
        ),
        isFalse,
      );
    });

    test('checkForUpdate detects updateAvailable and upToDate from version.json', () async {
      final clientUpdate = MockClient((req) async {
        expect(req.url.queryParameters.containsKey('t'), isTrue);
        return http.Response(
          '{"app_name":"gasgroup","version":"1.2.1","build_number":"3"}',
          200,
        );
      });
      var reloaded = false;
      final service = AppUpdateService(
        httpClient: clientUpdate,
        versionEndpoint: 'https://gasgroup-app.pages.dev/version.json',
        reloadCallback: () async {
          reloaded = true;
          return true;
        },
      );

      final result = await service.checkForUpdate(
        currentVersion: '1.2.0',
        currentBuild: '2',
      );
      expect(result.status, AppUpdateStatus.updateAvailable);
      expect(result.remoteDisplayLabel, 'v1.2.1 (Build 3)');

      expect(await service.applyUpdate(), isTrue);
      expect(reloaded, isTrue);
    });
  });

  group('SettingsScreen version & manual update check', () {
    testWidgets('shows current version at bottom and checks updates on button tap',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'gasgroup.active_group_id': 'g1',
        'gasgroup.active_member_id': 'm1',
      });
      final prefs = await SharedPreferences.getInstance();
      final store = LocalPrefsStore(prefs);

      var reloadCalls = 0;
      final mockClient = MockClient((_) async {
        return http.Response(
          '{"app_name":"gasgroup","version":"1.3.0","build_number":"5"}',
          200,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localPrefsStoreProvider.overrideWithValue(store),
            groupRepositoryProvider.overrideWithValue(_StubGroupRepo()),
            tripRepositoryProvider.overrideWithValue(_StubTripRepo()),
            fuelPriceServiceProvider.overrideWithValue(_StubFuelService()),
            appUpdateServiceProvider.overrideWithValue(
              AppUpdateService(
                httpClient: mockClient,
                versionEndpoint: 'https://gasgroup-app.pages.dev/version.json',
                reloadCallback: () async {
                  reloadCalls++;
                  return true;
                },
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThemeEngine.buildTheme(
              colorTheme: AppColorTheme.minimal,
              displayMode: AppDisplayMode.light,
              platformBrightness: Brightness.light,
            ),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('app_version_section')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('app_version_badge')), findsOneWidget);
      expect(find.text(kFormattedAppVersion), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('check_updates_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Nueva versión disponible: v1.3.0 (Build 5)'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('apply_update_button')));
      await tester.pump();
      expect(reloadCalls, 1);
    });
  });
}
