import 'dart:convert';

import 'consumption_profile.dart';
import 'fuel_models.dart';

const Object _unset = Object();

/// Role of a carpool member persisted in `members.role`.
enum MemberRole {
  driver('driver', 'Conductor'),
  passenger('passenger', 'Pasajero');

  const MemberRole(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static MemberRole fromDbValue(String value) {
    for (final item in values) {
      if (item.dbValue == value) return item;
    }
    throw ArgumentError.value(value, 'value', 'Unknown MemberRole');
  }
}

/// Shared carpool group configuration persisted in `groups`.
class GroupConfig {
  const GroupConfig({
    required this.id,
    required this.inviteCode,
    required this.name,
    this.baseDistanceKm = 24.0,
    this.consumptionLPer100Km = 6.5,
    this.fuelType = FuelType.gasolina95,
    this.stationId,
    this.stationName,
    this.manualPriceOverride,
    this.driverPinHash,
    this.consumptionProfile,
  });

  final String id;
  final String inviteCode;
  final String name;
  final double baseDistanceKm;
  final double consumptionLPer100Km;
  final FuelType fuelType;
  final String? stationId;
  final String? stationName;
  final double? manualPriceOverride;
  final String? driverPinHash;
  final ConsumptionProfile? consumptionProfile;

  ConsumptionProfile get effectiveConsumptionProfile =>
      consumptionProfile ?? ConsumptionProfile.defaults;

  factory GroupConfig.fromJson(Map<String, dynamic> json) {
    return GroupConfig(
      id: json['id'] as String,
      inviteCode: json['invite_code'] as String,
      name: json['name'] as String,
      baseDistanceKm: json['base_distance_km'] != null
          ? _parseNum(json['base_distance_km'])
          : 24.0,
      consumptionLPer100Km: json['consumption_l_per_100km'] != null
          ? _parseNum(json['consumption_l_per_100km'])
          : 6.5,
      fuelType: json['fuel_type'] != null
          ? FuelType.fromDbValue(json['fuel_type'] as String)
          : FuelType.gasolina95,
      stationId: json['station_id'] as String?,
      stationName: json['station_name'] as String?,
      manualPriceOverride: json['manual_price_override'] != null
          ? _parseNum(json['manual_price_override'])
          : null,
      driverPinHash: json['driver_pin_hash'] as String?,
      consumptionProfile: _parseConsumptionProfile(json['consumption_profile']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'invite_code': inviteCode,
      'name': name,
      'base_distance_km': baseDistanceKm,
      'consumption_l_per_100km': consumptionLPer100Km,
      'fuel_type': fuelType.dbValue,
      'station_id': stationId,
      'station_name': stationName,
      'manual_price_override': manualPriceOverride,
      'driver_pin_hash': driverPinHash,
      'consumption_profile': consumptionProfile?.toJson(),
    };
  }

  GroupConfig copyWith({
    String? id,
    String? inviteCode,
    String? name,
    double? baseDistanceKm,
    double? consumptionLPer100Km,
    FuelType? fuelType,
    Object? stationId = _unset,
    Object? stationName = _unset,
    Object? manualPriceOverride = _unset,
    Object? driverPinHash = _unset,
    Object? consumptionProfile = _unset,
  }) {
    return GroupConfig(
      id: id ?? this.id,
      inviteCode: inviteCode ?? this.inviteCode,
      name: name ?? this.name,
      baseDistanceKm: baseDistanceKm ?? this.baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km ?? this.consumptionLPer100Km,
      fuelType: fuelType ?? this.fuelType,
      stationId:
          identical(stationId, _unset) ? this.stationId : stationId as String?,
      stationName: identical(stationName, _unset)
          ? this.stationName
          : stationName as String?,
      manualPriceOverride: identical(manualPriceOverride, _unset)
          ? this.manualPriceOverride
          : (manualPriceOverride as num?)?.toDouble(),
      driverPinHash: identical(driverPinHash, _unset)
          ? this.driverPinHash
          : driverPinHash as String?,
      consumptionProfile: identical(consumptionProfile, _unset)
          ? this.consumptionProfile
          : consumptionProfile as ConsumptionProfile?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is GroupConfig &&
            other.id == id &&
            other.inviteCode == inviteCode &&
            other.name == name &&
            other.baseDistanceKm == baseDistanceKm &&
            other.consumptionLPer100Km == consumptionLPer100Km &&
            other.fuelType == fuelType &&
            other.stationId == stationId &&
            other.stationName == stationName &&
            other.manualPriceOverride == manualPriceOverride &&
            other.driverPinHash == driverPinHash &&
            other.consumptionProfile == consumptionProfile;
  }

  @override
  int get hashCode => Object.hash(
        id,
        inviteCode,
        name,
        baseDistanceKm,
        consumptionLPer100Km,
        fuelType,
        stationId,
        stationName,
        manualPriceOverride,
        driverPinHash,
        consumptionProfile,
      );

  @override
  String toString() =>
      'GroupConfig(id: $id, inviteCode: $inviteCode, name: $name)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }

  static ConsumptionProfile? _parseConsumptionProfile(Object? raw) {
    if (raw == null) return null;
    if (raw is Map) {
      return ConsumptionProfile.fromJson(Map<String, dynamic>.from(raw));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return ConsumptionProfile.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } on Object {
        return null;
      }
    }
    return null;
  }
}

/// Group participant persisted in `members` (supports soft-archiving).
class Member {
  const Member({
    required this.id,
    required this.groupId,
    required this.name,
    required this.role,
    required this.colorHex,
    required this.avatarIcon,
    this.isActive = true,
    this.archivedAt,
  });

  final String id;
  final String groupId;
  final String name;
  final MemberRole role;
  final String colorHex;
  final String avatarIcon;
  final bool isActive;
  final DateTime? archivedAt;

  bool get isDriver => role == MemberRole.driver;

  factory Member.fromJson(Map<String, dynamic> json) {
    return Member(
      id: json['id'] as String,
      groupId: json['group_id'] as String,
      name: json['name'] as String,
      role: MemberRole.fromDbValue(json['role'] as String),
      colorHex: json['color_hex'] as String,
      avatarIcon: json['avatar_icon'] as String,
      isActive: json['is_active'] as bool? ?? true,
      archivedAt: json['archived_at'] != null
          ? DateTime.parse(json['archived_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'group_id': groupId,
      'name': name,
      'role': role.dbValue,
      'color_hex': colorHex,
      'avatar_icon': avatarIcon,
      'is_active': isActive,
      'archived_at': archivedAt?.toUtc().toIso8601String(),
    };
  }

  Member copyWith({
    String? id,
    String? groupId,
    String? name,
    MemberRole? role,
    String? colorHex,
    String? avatarIcon,
    bool? isActive,
    Object? archivedAt = _unset,
  }) {
    return Member(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      name: name ?? this.name,
      role: role ?? this.role,
      colorHex: colorHex ?? this.colorHex,
      avatarIcon: avatarIcon ?? this.avatarIcon,
      isActive: isActive ?? this.isActive,
      archivedAt: identical(archivedAt, _unset)
          ? this.archivedAt
          : archivedAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Member &&
            other.id == id &&
            other.groupId == groupId &&
            other.name == name &&
            other.role == role &&
            other.colorHex == colorHex &&
            other.avatarIcon == avatarIcon &&
            other.isActive == isActive &&
            other.archivedAt == archivedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        groupId,
        name,
        role,
        colorHex,
        avatarIcon,
        isActive,
        archivedAt,
      );

  @override
  String toString() =>
      'Member(id: $id, name: $name, role: ${role.dbValue}, isActive: $isActive)';
}
