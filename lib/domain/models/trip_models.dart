const Object _unset = Object();

String? _normalizeOptionalId(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Returns the effective driver member ID for [trip], falling back to
/// [regularDriverId] when `trip.driverMemberId` is null or blank.
String effectiveDriverId(Trip trip, String regularDriverId) {
  return _normalizeOptionalId(trip.driverMemberId) ?? regularDriverId;
}

/// Trip route/distance mode persisted in `trips.mode`.
enum TripMode {
  roundTrip('round_trip', 'Ida y vuelta'),
  outbound('outbound', 'Solo ida'),
  returnOnly('return', 'Solo vuelta'),
  custom('custom', 'Personalizado');

  const TripMode(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static TripMode fromDbValue(String value) {
    for (final item in values) {
      if (item.dbValue == value) return item;
    }
    throw ArgumentError.value(value, 'value', 'Unknown TripMode');
  }
}

/// Leg attendance persisted in `trip_participants.leg`.
enum TripLeg {
  both('both', 'Ida y vuelta'),
  outbound('outbound', 'Solo ida'),
  returnOnly('return', 'Solo vuelta');

  const TripLeg(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static TripLeg fromDbValue(String value) {
    for (final item in values) {
      if (item.dbValue == value) return item;
    }
    throw ArgumentError.value(value, 'value', 'Unknown TripLeg');
  }
}

/// Per-member share row persisted in `trip_participants`.
class TripParticipant {
  const TripParticipant({
    this.id = '',
    this.tripId = '',
    required this.memberId,
    required this.leg,
    required this.shareAmount,
  });

  final String id;
  final String tripId;
  final String memberId;
  final TripLeg leg;
  final double shareAmount;

  factory TripParticipant.fromJson(Map<String, dynamic> json) {
    return TripParticipant(
      id: json['id'] as String? ?? '',
      tripId: json['trip_id'] as String? ?? '',
      memberId: json['member_id'] as String,
      leg: TripLeg.fromDbValue(json['leg'] as String),
      shareAmount: _parseNum(json['share_amount']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      if (tripId.isNotEmpty) 'trip_id': tripId,
      'member_id': memberId,
      'leg': leg.dbValue,
      'share_amount': shareAmount,
    };
  }

  /// Minimal JSON shape accepted by `upsert_standard_trip` RPC `p_participants`.
  Map<String, dynamic> toRpcJson() {
    return {
      'member_id': memberId,
      'leg': leg.dbValue,
      'share_amount': shareAmount,
    };
  }

  TripParticipant copyWith({
    String? id,
    String? tripId,
    String? memberId,
    TripLeg? leg,
    double? shareAmount,
  }) {
    return TripParticipant(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      memberId: memberId ?? this.memberId,
      leg: leg ?? this.leg,
      shareAmount: shareAmount ?? this.shareAmount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TripParticipant &&
            other.id == id &&
            other.tripId == tripId &&
            other.memberId == memberId &&
            other.leg == leg &&
            other.shareAmount == shareAmount;
  }

  @override
  int get hashCode => Object.hash(id, tripId, memberId, leg, shareAmount);

  @override
  String toString() =>
      'TripParticipant(memberId: $memberId, leg: ${leg.dbValue}, shareAmount: $shareAmount)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }
}

/// Logged carpool trip persisted in `trips` with frozen fuel snapshot.
class Trip {
  const Trip({
    this.id = '',
    required this.groupId,
    required this.tripDate,
    this.isSpecial = false,
    required this.mode,
    required this.distanceKm,
    required this.fuelPricePerL,
    required this.fuelSourceLabel,
    required this.totalCost,
    this.driverMemberId,
    this.notes,
    this.createdBy,
    this.updatedBy,
    this.updatedAt,
    this.participants = const [],
  });

  final String id;
  final String groupId;
  final DateTime tripDate;
  final bool isSpecial;
  final TripMode mode;
  final double distanceKm;
  final double fuelPricePerL;
  final String fuelSourceLabel;
  final double totalCost;
  final String? driverMemberId;
  final String? notes;
  final String? createdBy;
  final String? updatedBy;
  final DateTime? updatedAt;
  final List<TripParticipant> participants;

  /// Canonical `YYYY-MM` key derived from [tripDate].
  String get yearMonth {
    final y = tripDate.year.toString().padLeft(4, '0');
    final m = tripDate.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static const String splitCarNotesPrefix = 'Por separado · Coche ';

  /// Whether this entry explicitly marks a day where nobody rode (`0,00 €`).
  bool get isNoTrip => !isSpecial && participants.isEmpty && totalCost == 0;

  /// Whether this entry is an additional car logged via "Vamos por separado".
  bool get isSplitCar =>
      isSpecial && notes != null && notes!.startsWith(splitCarNotesPrefix);

  factory Trip.fromJson(Map<String, dynamic> json) {
    final rawDate = DateTime.parse(json['trip_date'] as String);
    final rawParticipants =
        (json['trip_participants'] ?? json['participants']) as List<dynamic>?;

    return Trip(
      id: json['id'] as String? ?? '',
      groupId: json['group_id'] as String,
      tripDate: DateTime(rawDate.year, rawDate.month, rawDate.day),
      isSpecial: json['is_special'] as bool? ?? false,
      mode: TripMode.fromDbValue(json['mode'] as String),
      distanceKm: _parseNum(json['distance_km']),
      fuelPricePerL: _parseNum(json['fuel_price_per_l']),
      fuelSourceLabel: json['fuel_source_label'] as String,
      totalCost: _parseNum(json['total_cost']),
      driverMemberId:
          _normalizeOptionalId(json['driver_member_id'] as String?),
      notes: json['notes'] as String?,
      createdBy: json['created_by'] as String?,
      updatedBy: json['updated_by'] as String?,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      participants: rawParticipants == null
          ? const []
          : rawParticipants
              .map(
                (item) =>
                    TripParticipant.fromJson(item as Map<String, dynamic>),
              )
              .toList(growable: false),
    );
  }

  /// Full JSON serialization including nested `trip_participants`.
  Map<String, dynamic> toJson() {
    return {
      ...toDbJson(),
      'trip_participants': participants.map((p) => p.toJson()).toList(),
    };
  }

  /// Flat `trips` table payload (without nested `trip_participants`).
  Map<String, dynamic> toDbJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      'group_id': groupId,
      'trip_date': _formatIsoDate(tripDate),
      'is_special': isSpecial,
      'mode': mode.dbValue,
      'distance_km': distanceKm,
      'fuel_price_per_l': fuelPricePerL,
      'fuel_source_label': fuelSourceLabel,
      'total_cost': totalCost,
      'driver_member_id': _normalizeOptionalId(driverMemberId),
      'notes': notes,
      'created_by': createdBy,
      'updated_by': updatedBy,
      if (updatedAt != null) 'updated_at': updatedAt!.toUtc().toIso8601String(),
    };
  }

  Trip copyWith({
    String? id,
    String? groupId,
    DateTime? tripDate,
    bool? isSpecial,
    TripMode? mode,
    double? distanceKm,
    double? fuelPricePerL,
    String? fuelSourceLabel,
    double? totalCost,
    Object? driverMemberId = _unset,
    Object? notes = _unset,
    Object? createdBy = _unset,
    Object? updatedBy = _unset,
    Object? updatedAt = _unset,
    List<TripParticipant>? participants,
  }) {
    return Trip(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      tripDate: tripDate ?? this.tripDate,
      isSpecial: isSpecial ?? this.isSpecial,
      mode: mode ?? this.mode,
      distanceKm: distanceKm ?? this.distanceKm,
      fuelPricePerL: fuelPricePerL ?? this.fuelPricePerL,
      fuelSourceLabel: fuelSourceLabel ?? this.fuelSourceLabel,
      totalCost: totalCost ?? this.totalCost,
      driverMemberId: identical(driverMemberId, _unset)
          ? this.driverMemberId
          : _normalizeOptionalId(driverMemberId as String?),
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      createdBy:
          identical(createdBy, _unset) ? this.createdBy : createdBy as String?,
      updatedBy:
          identical(updatedBy, _unset) ? this.updatedBy : updatedBy as String?,
      updatedAt: identical(updatedAt, _unset)
          ? this.updatedAt
          : updatedAt as DateTime?,
      participants: participants ?? this.participants,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Trip &&
            other.id == id &&
            other.groupId == groupId &&
            other.tripDate == tripDate &&
            other.isSpecial == isSpecial &&
            other.mode == mode &&
            other.distanceKm == distanceKm &&
            other.fuelPricePerL == fuelPricePerL &&
            other.fuelSourceLabel == fuelSourceLabel &&
            other.totalCost == totalCost &&
            other.driverMemberId == driverMemberId &&
            other.notes == notes &&
            other.createdBy == createdBy &&
            other.updatedBy == updatedBy &&
            other.updatedAt == updatedAt &&
            _listEquals(other.participants, participants);
  }

  @override
  int get hashCode => Object.hash(
        id,
        groupId,
        tripDate,
        isSpecial,
        mode,
        distanceKm,
        fuelPricePerL,
        fuelSourceLabel,
        totalCost,
        driverMemberId,
        notes,
        createdBy,
        updatedBy,
        updatedAt,
        Object.hashAll(participants),
      );

  @override
  String toString() =>
      'Trip(id: $id, tripDate: ${_formatIsoDate(tripDate)}, mode: ${mode.dbValue}, totalCost: $totalCost)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
