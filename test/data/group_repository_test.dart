import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/data/repositories/group_repository.dart';
import 'package:gasgroup/domain/models/consumption_profile.dart';
import 'package:gasgroup/domain/models/fuel_models.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakePostgrestTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  _FakePostgrestTransformBuilder(this._resultFactory);

  final Future<T> Function() _resultFactory;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return _resultFactory().then(onValue, onError: onError);
  }

  @override
  Future<T> catchError(
    Function onError, {
    bool Function(Object error)? test,
  }) {
    return _resultFactory().catchError(onError, test: test);
  }

  @override
  Future<T> whenComplete(FutureOr<void> Function() action) {
    return _resultFactory().whenComplete(action);
  }

  @override
  Stream<T> asStream() => _resultFactory().asStream();

  @override
  Future<T> timeout(Duration timeLimit, {FutureOr<T> Function()? onTimeout}) {
    return _resultFactory().timeout(timeLimit, onTimeout: onTimeout);
  }
}

class _FakePostgrestFilterBuilder<T> extends _FakePostgrestTransformBuilder<T>
    implements PostgrestFilterBuilder<T> {
  _FakePostgrestFilterBuilder(super._resultFactory);
}

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  bool signedIn = false;

  @override
  Session? get currentSession => null;

  @override
  User? get currentUser => null;

  @override
  Future<AuthResponse> signInAnonymously({
    Map<String, dynamic>? data,
    String? captchaToken,
  }) async {
    signedIn = true;
    return AuthResponse();
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  _FakeSupabaseClient({
    required this.authClient,
    required this.onRpc,
    this.onUpdateGroup,
    this.onSelectGroup,
  });

  final _FakeGoTrueClient authClient;
  final Future<dynamic> Function(String fn, Map<String, dynamic>? params) onRpc;
  final Future<void> Function(
    String groupId,
    Map<dynamic, dynamic> values,
  )? onUpdateGroup;
  final Future<Map<String, dynamic>?> Function(String groupId)? onSelectGroup;

  @override
  GoTrueClient get auth => authClient;

  @override
  SupabaseQueryBuilder from(String table) {
    return _FakeSupabaseQueryBuilder(
      table: table,
      onUpdateGroup: onUpdateGroup,
      onSelectGroup: onSelectGroup,
    );
  }

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    return _FakePostgrestFilterBuilder<T>(
      () async => (await onRpc(fn, params)) as T,
    );
  }
}

class _FakeSupabaseQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeSupabaseQueryBuilder({
    required this.table,
    required this.onUpdateGroup,
    required this.onSelectGroup,
  });

  final String table;
  final Future<void> Function(
    String groupId,
    Map<dynamic, dynamic> values,
  )? onUpdateGroup;
  final Future<Map<String, dynamic>?> Function(String groupId)? onSelectGroup;

  @override
  PostgrestFilterBuilder<dynamic> update(Map<dynamic, dynamic> values) {
    return _FakeGroupsFilterBuilder(
      onEq: (column, value) async {
        if (table == 'groups' && column == 'id' && onUpdateGroup != null) {
          await onUpdateGroup!(value as String, values);
        }
        return null;
      },
    );
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    return _FakeGroupsSelectFilterBuilder(
      onSelectById: (groupId) async {
        if (table == 'groups' && onSelectGroup != null) {
          return await onSelectGroup!(groupId);
        }
        return null;
      },
    );
  }
}

class _FakeGroupsFilterBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  _FakeGroupsFilterBuilder({required this.onEq});

  final Future<dynamic> Function(String column, Object value) onEq;

  @override
  PostgrestFilterBuilder<dynamic> eq(String column, Object value) {
    return _FakePostgrestFilterBuilder<dynamic>(() => onEq(column, value));
  }
}

class _FakeGroupsSelectFilterBuilder extends Fake
    implements PostgrestFilterBuilder<List<Map<String, dynamic>>> {
  _FakeGroupsSelectFilterBuilder({
    required this.onSelectById,
    this.eqId,
  });

  final Future<Map<String, dynamic>?> Function(String groupId) onSelectById;
  final String? eqId;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> eq(
    String column,
    Object value,
  ) {
    return _FakeGroupsSelectFilterBuilder(
      onSelectById: onSelectById,
      eqId: column == 'id' ? value as String : eqId,
    );
  }

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() {
    return _FakePostgrestTransformBuilder<Map<String, dynamic>?>(
      () => onSelectById(eqId ?? ''),
    );
  }
}

void main() {
  group('SupabaseGroupRepository', () {
    test(
      'createGroup calls atomic create_group_with_members RPC with p_group_id and retries on 23505 invite collision',
      () async {
        final auth = _FakeGoTrueClient();
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        var attempt = 0;

        final client = _FakeSupabaseClient(
          authClient: auth,
          onRpc: (fn, params) async {
            calls.add((fn: fn, params: params));
            attempt++;
            if (attempt == 1) {
              throw const PostgrestException(
                message: 'duplicate key value violates unique constraint',
                code: '23505',
              );
            }
            return {
              'id': params!['p_group_id'] ?? 'generated-group-id',
              'invite_code': params['p_invite_code'],
              'name': params['p_name'],
              'base_distance_km': params['p_base_distance_km'],
              'consumption_l_per_100km': params['p_consumption_l_per_100km'],
              'fuel_type': params['p_fuel_type'],
              'driver_pin_hash': params['p_driver_pin_hash'],
            };
          },
        );

        final repo = SupabaseGroupRepository(client, random: Random(42));
        final group = await repo.createGroup(
          groupId: '11111111-1111-4111-8111-111111111111',
          name: '  GasGroup UAH  ',
          baseDistanceKm: 24.5,
          consumptionLPer100Km: 6.55,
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
          driverPinHash: 'salted-pin-hash',
        );

        expect(auth.signedIn, isTrue);
        expect(calls, hasLength(2));
        expect(calls.first.fn, 'create_group_with_members');
        expect(calls.last.fn, 'create_group_with_members');

        final params = calls.last.params!;
        expect(params['p_group_id'], '11111111-1111-4111-8111-111111111111');
        expect(params['p_name'], 'GasGroup UAH');
        expect(params['p_base_distance_km'], 24.5);
        expect(params['p_consumption_l_per_100km'], 6.55);
        expect(params['p_fuel_type'], 'gasoleoA');
        expect(params['p_driver_pin_hash'], 'salted-pin-hash');
        expect(params['p_members'], [
          {
            'name': 'Carlos',
            'role': 'driver',
            'color_hex': '#2563EB',
            'avatar_icon': 'directions_car',
            'is_active': true,
          },
          {
            'name': 'Ana',
            'role': 'passenger',
            'color_hex': '#10B981',
            'avatar_icon': 'face',
            'is_active': true,
          },
        ]);

        expect(group.id, '11111111-1111-4111-8111-111111111111');
        expect(group.driverPinHash, 'salted-pin-hash');
        expect(group.fuelType, FuelType.gasoleoA);
      },
    );

    test(
      'createGroup and findGroupByInviteCode succeed cleanly when signInAnonymously throws (Anonymous Sign-Ins disabled)',
      () async {
        final auth = _FailingAnonGoTrueClient();
        final client = _FakeSupabaseClient(
          authClient: auth,
          onRpc: (fn, params) async {
            if (fn == 'create_group_with_members') {
              return {
                'id': 'group-no-anon',
                'invite_code': params!['p_invite_code'],
                'name': params['p_name'],
                'base_distance_km': params['p_base_distance_km'],
                'consumption_l_per_100km': params['p_consumption_l_per_100km'],
                'fuel_type': params['p_fuel_type'],
              };
            }
            return {
              'id': 'group-no-anon',
              'invite_code': 'GAS-XYZ',
              'name': 'GasGroup UAH',
              'base_distance_km': 24.0,
              'consumption_l_per_100km': 6.5,
              'fuel_type': 'gasolina95',
            };
          },
        );

        final repo = SupabaseGroupRepository(client, random: Random(7));
        final created = await repo.createGroup(
          name: 'GasGroup UAH',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [],
        );
        expect(auth.attemptedAnonSignIn, isTrue);
        expect(created.id, 'group-no-anon');

        final found = await repo.findGroupByInviteCode('gas-xyz');
        expect(found?.inviteCode, 'GAS-XYZ');
      },
    );

    test(
      'updateGroupConfig, getGroupById, and createGroup read/write consumption_profile JSONB',
      () async {
        final auth = _FakeGoTrueClient();
        final storedGroups = <String, Map<String, dynamic>>{};

        final client = _FakeSupabaseClient(
          authClient: auth,
          onRpc: (fn, params) async {
            if (fn == 'create_group_with_members') {
              final row = <String, dynamic>{
                'id': params!['p_group_id'] ?? 'group-prof-1',
                'invite_code': params['p_invite_code'],
                'name': params['p_name'],
                'base_distance_km': params['p_base_distance_km'],
                'consumption_l_per_100km': params['p_consumption_l_per_100km'],
                'fuel_type': params['p_fuel_type'],
                'consumption_profile': null,
              };
              storedGroups[row['id'] as String] = row;
              return row;
            }
            return null;
          },
          onUpdateGroup: (groupId, values) async {
            final row = storedGroups[groupId] ?? {'id': groupId};
            row.addAll(values.cast<String, dynamic>());
            storedGroups[groupId] = row;
          },
          onSelectGroup: (groupId) async => storedGroups[groupId],
        );

        final repo = SupabaseGroupRepository(client, random: Random(9));
        final customProfile = ConsumptionProfile.defaults.copyWith(
          airConditioningEnabled: false,
          trafficMinutesPerLeg: 9.5,
          scaleWithRiders: true,
        );

        final created = await repo.createGroup(
          groupId: 'group-prof-1',
          name: 'GasGroup UAH',
          baseDistanceKm: 24.0,
          consumptionLPer100Km: 6.5,
          fuelType: FuelType.gasolina95,
          driverName: 'Carlos',
          driverColorHex: '#2563EB',
          driverAvatarIcon: 'directions_car',
          initialFriends: const [],
          consumptionProfile: customProfile,
        );

        expect(created.consumptionProfile, equals(customProfile));
        expect(
          storedGroups['group-prof-1']?['consumption_profile'],
          equals(customProfile.toJson()),
        );

        final fetched = await repo.getGroupById('group-prof-1');
        expect(fetched?.consumptionProfile, equals(customProfile));

        final updatedConfig = GroupConfig(
          id: 'group-prof-1',
          inviteCode: created.inviteCode,
          name: 'GasGroup UAH',
          consumptionProfile: customProfile.copyWith(headlightsEnabled: false),
        );
        await repo.updateGroupConfig(updatedConfig);

        final refetched = await repo.getGroupById('group-prof-1');
        expect(refetched?.consumptionProfile?.headlightsEnabled, isFalse);
        expect(refetched?.consumptionProfile?.trafficMinutesPerLeg, equals(9.5));
      },
    );
  });
}

class _FailingAnonGoTrueClient extends _FakeGoTrueClient {
  bool attemptedAnonSignIn = false;

  @override
  Future<AuthResponse> signInAnonymously({
    Map<String, dynamic>? data,
    String? captchaToken,
  }) async {
    attemptedAnonSignIn = true;
    throw const AuthApiException('Anonymous sign-ins are disabled');
  }
}
