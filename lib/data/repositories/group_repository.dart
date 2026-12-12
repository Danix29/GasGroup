import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/consumption_profile.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';

/// Repository contract for managing carpool groups, invite codes, and members.
abstract class GroupRepository {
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
  });

  Future<GroupConfig?> findGroupByInviteCode(String inviteCode);

  Future<GroupConfig?> getGroupById(String groupId);

  Stream<GroupConfig?> watchGroup(String groupId);

  Stream<List<Member>> watchMembers(String groupId);

  Future<void> updateGroupConfig(GroupConfig config);

  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  });

  Future<void> updateMember(Member member);

  Future<void> setMemberArchived(String memberId, {required bool archived});
}

/// Supabase Postgres + Realtime implementation of [GroupRepository].
class SupabaseGroupRepository implements GroupRepository {
  SupabaseGroupRepository(this._client, {Random? random})
      : _random = random ?? Random.secure();

  final SupabaseClient _client;
  final Random _random;

  static const String _codeAlphabet = '0123456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  Future<void> _ensureSignedIn() async {
    if (_client.auth.currentSession != null &&
        _client.auth.currentUser != null) {
      return;
    }
    try {
      await _client.auth.signInAnonymously();
    } catch (_) {
      // Allow fallback to public anon RLS policies when Anonymous Sign-Ins are disabled.
    }
  }

  String _generateInviteCode() {
    final buffer = StringBuffer('GAS-');
    for (var i = 0; i < 3; i++) {
      buffer.write(_codeAlphabet[_random.nextInt(_codeAlphabet.length)]);
    }
    return buffer.toString();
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
    await _ensureSignedIn();

    final normalizedGroupId =
        (groupId != null && groupId.trim().isNotEmpty) ? groupId.trim() : null;
    final membersPayload = <Map<String, dynamic>>[
      {
        'name': driverName.trim(),
        'role': MemberRole.driver.dbValue,
        'color_hex': driverColorHex,
        'avatar_icon': driverAvatarIcon,
        'is_active': true,
      },
      for (final friend in initialFriends)
        {
          'name': friend.name.trim(),
          'role': MemberRole.passenger.dbValue,
          'color_hex': friend.colorHex,
          'avatar_icon': friend.avatarIcon,
          'is_active': true,
        },
    ];

    Map<String, dynamic>? groupRow;
    const maxAttempts = 5;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final inviteCode = _generateInviteCode();
      try {
        final response = await _client.rpc<dynamic>(
          'create_group_with_members',
          params: {
            'p_invite_code': inviteCode,
            'p_name': name.trim(),
            'p_base_distance_km': baseDistanceKm,
            'p_consumption_l_per_100km': consumptionLPer100Km,
            'p_fuel_type': fuelType.dbValue,
            'p_driver_pin_hash': driverPinHash,
            'p_members': membersPayload,
            'p_group_id': ?normalizedGroupId,
          },
        );
        groupRow = response is List
            ? Map<String, dynamic>.from(response.first as Map)
            : Map<String, dynamic>.from(response as Map);
        break;
      } on PostgrestException catch (error) {
        if (error.code == '23505' && attempt < maxAttempts - 1) {
          continue;
        }
        rethrow;
      }
    }

    final created = GroupConfig.fromJson(groupRow!);
    if (consumptionProfile != null) {
      final withProfile = created.copyWith(
        consumptionProfile: consumptionProfile,
      );
      await updateGroupConfig(withProfile);
      return withProfile;
    }
    return created;
  }

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async {
    final normalized = inviteCode.trim().toUpperCase();
    if (normalized.isEmpty) return null;

    await _ensureSignedIn();

    final response = await _client.rpc<dynamic>(
      'join_group_by_code',
      params: {'p_invite_code': normalized},
    );

    if (response is List) {
      if (response.isEmpty) return null;
      return GroupConfig.fromJson(
        Map<String, dynamic>.from(response.first as Map),
      );
    }
    if (response is Map) {
      return GroupConfig.fromJson(Map<String, dynamic>.from(response));
    }
    return null;
  }

  @override
  Future<GroupConfig?> getGroupById(String groupId) async {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) return null;

    try {
      final row = await _client
          .from('groups')
          .select()
          .eq('id', trimmed)
          .maybeSingle();
      if (row == null) return null;
      return GroupConfig.fromJson(row);
    } on PostgrestException catch (error) {
      if (error.code == '22P02') {
        return null;
      }
      rethrow;
    }
  }

  @override
  Stream<GroupConfig?> watchGroup(String groupId) {
    if (groupId.trim().isEmpty) {
      return Stream.value(null);
    }

    return _client
        .from('groups')
        .stream(primaryKey: const ['id'])
        .eq('id', groupId)
        .map((rows) {
          if (rows.isEmpty) return null;
          return GroupConfig.fromJson(rows.first);
        });
  }

  @override
  Stream<List<Member>> watchMembers(String groupId) {
    if (groupId.trim().isEmpty) {
      return Stream.value(const <Member>[]);
    }

    return _client
        .from('members')
        .stream(primaryKey: const ['id'])
        .eq('group_id', groupId)
        .order('created_at', ascending: true)
        .map(
          (rows) => rows.map(Member.fromJson).toList(growable: false),
        );
  }

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {
    await _client
        .from('groups')
        .update({
          'name': config.name.trim(),
          'base_distance_km': config.baseDistanceKm,
          'consumption_l_per_100km': config.consumptionLPer100Km,
          'fuel_type': config.fuelType.dbValue,
          'station_id': config.stationId,
          'station_name': config.stationName,
          'manual_price_override': config.manualPriceOverride,
          'driver_pin_hash': config.driverPinHash,
          'consumption_profile': config.consumptionProfile?.toJson(),
        })
        .eq('id', config.id);
  }

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) async {
    final row = await _client
        .from('members')
        .insert({
          'group_id': groupId,
          'name': name.trim(),
          'role': MemberRole.passenger.dbValue,
          'color_hex': colorHex,
          'avatar_icon': avatarIcon,
          'is_active': true,
        })
        .select()
        .single();

    return Member.fromJson(row);
  }

  @override
  Future<void> updateMember(Member member) async {
    await _client
        .from('members')
        .update({
          'name': member.name.trim(),
          'role': member.role.dbValue,
          'color_hex': member.colorHex,
          'avatar_icon': member.avatarIcon,
          'is_active': member.isActive,
          'archived_at': member.archivedAt?.toUtc().toIso8601String(),
        })
        .eq('id', member.id);
  }

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) async {
    await _client
        .from('members')
        .update({
          'is_active': !archived,
          'archived_at':
              archived ? DateTime.now().toUtc().toIso8601String() : null,
        })
        .eq('id', memberId);
  }
}
