import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/currency_format.dart';
import '../../domain/models/consumption_profile.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';
import '../../domain/models/settlement_models.dart';
import '../../domain/models/trip_models.dart';
import '../repositories/group_repository.dart';
import '../repositories/settlement_repository.dart';
import '../repositories/trip_repository.dart';

String? _normalizeNullableId(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

DateTime _normalizeDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

bool _isSameCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatIsoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class _ClosedMonthRecord {
  const _ClosedMonthRecord({
    required this.groupId,
    required this.yearMonth,
    this.closedBy,
    required this.closedAt,
  });

  final String groupId;
  final String yearMonth;
  final String? closedBy;
  final DateTime closedAt;

  factory _ClosedMonthRecord.fromJson(Map<String, dynamic> json) {
    return _ClosedMonthRecord(
      groupId: json['group_id'] as String,
      yearMonth: json['year_month'] as String,
      closedBy: json['closed_by'] as String?,
      closedAt: json['closed_at'] != null
          ? DateTime.parse(json['closed_at'] as String).toUtc()
          : DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'group_id': groupId,
      'year_month': yearMonth,
      'closed_by': closedBy,
      'closed_at': closedAt.toUtc().toIso8601String(),
    };
  }
}

/// Device-local JSON persistence engine backed by [SharedPreferences] key
/// `'gasgroup.local_db.v1'`, exposing reactive broadcast-stream repositories for
/// groups, trips, settlements, closed months, activity logs, and fuel history.
class LocalGasGroupStore {
  LocalGasGroupStore(
    this._prefs, {
    Random? random,
    DateTime Function()? clock,
  })  : _random = random ?? Random.secure(),
        _clock = clock ?? DateTime.now {
    _hydrateFromPrefs();
  }

  /// [SharedPreferences] key holding the serialized local database JSON.
  static const String storageKey = 'gasgroup.local_db.v1';
  static const int _maxActivityLogs = 500;

  final SharedPreferences _prefs;
  final Random _random;
  final DateTime Function() _clock;
  final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  final List<GroupConfig> _groups = <GroupConfig>[];
  final List<Member> _members = <Member>[];
  final List<Trip> _trips = <Trip>[];
  final List<MonthlySettlement> _settlements = <MonthlySettlement>[];
  final List<_ClosedMonthRecord> _closedMonths = <_ClosedMonthRecord>[];
  final List<ActivityLogEntry> _activityLogs = <ActivityLogEntry>[];
  final List<FuelPriceSnapshot> _fuelHistory = <FuelPriceSnapshot>[];

  late final LocalGroupRepository groups = LocalGroupRepository(this);
  late final LocalTripRepository trips = LocalTripRepository(this);
  late final LocalSettlementRepository settlements =
      LocalSettlementRepository(this);

  DateTime _now() => _clock();

  void _hydrateFromPrefs() {
    final raw = _prefs.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      _decodeList(
        decoded['groups'],
        GroupConfig.fromJson,
        _groups,
      );
      _decodeList(
        decoded['members'],
        Member.fromJson,
        _members,
      );
      _decodeList(
        decoded['trips'],
        Trip.fromJson,
        _trips,
      );
      _decodeList(
        decoded['monthly_settlements'],
        MonthlySettlement.fromJson,
        _settlements,
      );
      _decodeList(
        decoded['closed_months'],
        _ClosedMonthRecord.fromJson,
        _closedMonths,
      );
      _decodeList(
        decoded['activity_logs'],
        ActivityLogEntry.fromJson,
        _activityLogs,
      );
      _decodeList(
        decoded['fuel_price_history'],
        FuelPriceSnapshot.fromJson,
        _fuelHistory,
      );
    } on Object {
      _groups.clear();
      _members.clear();
      _trips.clear();
      _settlements.clear();
      _closedMonths.clear();
      _activityLogs.clear();
      _fuelHistory.clear();
    }
  }

  static void _decodeList<T>(
    Object? rawList,
    T Function(Map<String, dynamic> json) parser,
    List<T> target,
  ) {
    if (rawList is! List) return;
    for (final item in rawList) {
      if (item is Map) {
        try {
          target.add(parser(Map<String, dynamic>.from(item)));
        } on Object {
          // Skip malformed entries gracefully instead of wiping valid records.
        }
      }
    }
  }

  String _serializeState() {
    return jsonEncode({
      'version': 1,
      'groups': _groups.map((g) => g.toJson()).toList(growable: false),
      'members': _members.map((m) => m.toJson()).toList(growable: false),
      'trips': _trips.map((t) => t.toJson()).toList(growable: false),
      'monthly_settlements':
          _settlements.map((s) => s.toJson()).toList(growable: false),
      'closed_months':
          _closedMonths.map((c) => c.toJson()).toList(growable: false),
      'activity_logs':
          _activityLogs.map((l) => l.toJson()).toList(growable: false),
      'fuel_price_history':
          _fuelHistory.map((f) => f.toJson()).toList(growable: false),
    });
  }

  Future<void> _persistAndNotify() async {
    await _prefs.setString(storageKey, _serializeState());
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  void _persistSyncOnly() {
    // SharedPreferences updates its in-memory cache synchronously inside setString
    // before returning the Future, so subsequent reads see the snapshot at once.
    unawaited(_prefs.setString(storageKey, _serializeState()));
  }

  Stream<T> _watchBroadcast<T>(T Function() readSnapshot) {
    late final StreamController<T> controller;
    StreamSubscription<void>? changeSub;

    controller = StreamController<T>.broadcast(
      onListen: () {
        changeSub = _changesController.stream.listen(
          (_) {
            if (!controller.isClosed) {
              controller.add(readSnapshot());
            }
          },
          onDone: () {
            if (!controller.isClosed) {
              unawaited(controller.close());
            }
          },
        );
        if (!controller.isClosed) {
          controller.add(readSnapshot());
        }
      },
      onCancel: () {
        changeSub?.cancel();
        changeSub = null;
      },
    );

    return controller.stream;
  }

  String _generateUuidV4() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  bool _isMonthClosed(String groupId, String yearMonth) {
    return _closedMonths.any(
      (c) => c.groupId == groupId && c.yearMonth == yearMonth,
    );
  }

  void _appendActivityLog(ActivityLogEntry entry) {
    _activityLogs.add(entry);
    if (_activityLogs.length > _maxActivityLogs) {
      _activityLogs.removeRange(0, _activityLogs.length - _maxActivityLogs);
    }
  }

  /// Upserts a daily [FuelPriceSnapshot] keyed by `(stationId, fuelType, recordedDate)`
  /// so local `FuelHistoryChart` renders station price trends without Supabase.
  void recordFuelSnapshot(FuelPriceSnapshot snapshot) {
    final trimmedStation = snapshot.stationId.trim();
    if (trimmedStation.isEmpty ||
        !snapshot.price.isFinite ||
        snapshot.price <= 0) {
      return;
    }

    final normalizedDate = _normalizeDate(snapshot.recordedDate);
    final normalized = FuelPriceSnapshot(
      stationId: trimmedStation,
      fuelType: snapshot.fuelType,
      price: snapshot.price,
      recordedDate: normalizedDate,
    );

    final idx = _fuelHistory.indexWhere(
      (item) =>
          item.stationId == trimmedStation &&
          item.fuelType == normalized.fuelType &&
          _isSameCalendarDay(item.recordedDate, normalizedDate),
    );

    if (idx >= 0) {
      _fuelHistory[idx] = normalized;
    } else {
      _fuelHistory.add(normalized);
      _fuelHistory.sort((a, b) => a.recordedDate.compareTo(b.recordedDate));
    }

    _persistSyncOnly();
  }

  /// Releases internal stream resources.
  Future<void> dispose() async {
    await _changesController.close();
  }
}

/// Device-local [GroupRepository] persisted via [LocalGasGroupStore].
class LocalGroupRepository implements GroupRepository {
  LocalGroupRepository(this._store);

  final LocalGasGroupStore _store;

  static const String _codeAlphabet = '0123456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  String _generateUniqueInviteCode() {
    final existingCodes =
        _store._groups.map((g) => g.inviteCode.toUpperCase()).toSet();
    for (var attempt = 0; attempt < 24; attempt++) {
      final buffer = StringBuffer('GAS-');
      for (var i = 0; i < 3; i++) {
        buffer.write(_codeAlphabet[_store._random.nextInt(_codeAlphabet.length)]);
      }
      final candidate = buffer.toString();
      if (!existingCodes.contains(candidate)) {
        return candidate;
      }
    }
    return 'GAS-${_store._generateUuidV4().substring(0, 3).toUpperCase()}';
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
    final normalizedGroupId =
        _normalizeNullableId(groupId) ?? _store._generateUuidV4();
    final normalizedPinHash = _normalizeNullableId(driverPinHash);

    final createdGroup = GroupConfig(
      id: normalizedGroupId,
      inviteCode: _generateUniqueInviteCode(),
      name: name.trim(),
      baseDistanceKm: baseDistanceKm,
      consumptionLPer100Km: consumptionLPer100Km,
      fuelType: fuelType,
      driverPinHash: normalizedPinHash,
      consumptionProfile: consumptionProfile,
    );

    final existingIdx =
        _store._groups.indexWhere((g) => g.id == normalizedGroupId);
    if (existingIdx >= 0) {
      _store._groups[existingIdx] = createdGroup;
    } else {
      _store._groups.add(createdGroup);
    }

    _store._members.removeWhere((m) => m.groupId == normalizedGroupId);
    _store._members.add(
      Member(
        id: _store._generateUuidV4(),
        groupId: normalizedGroupId,
        name: driverName.trim(),
        role: MemberRole.driver,
        colorHex: driverColorHex,
        avatarIcon: driverAvatarIcon,
        isActive: true,
      ),
    );
    for (final friend in initialFriends) {
      _store._members.add(
        Member(
          id: _store._generateUuidV4(),
          groupId: normalizedGroupId,
          name: friend.name.trim(),
          role: MemberRole.passenger,
          colorHex: friend.colorHex,
          avatarIcon: friend.avatarIcon,
          isActive: true,
        ),
      );
    }

    await _store._persistAndNotify();
    return createdGroup;
  }

  @override
  Future<GroupConfig?> findGroupByInviteCode(String inviteCode) async {
    final normalized = inviteCode.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    for (final group in _store._groups) {
      if (group.inviteCode.trim().toUpperCase() == normalized) {
        return group;
      }
    }
    return null;
  }

  @override
  Future<GroupConfig?> getGroupById(String groupId) async {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) return null;
    for (final group in _store._groups) {
      if (group.id == trimmed) return group;
    }
    return null;
  }

  @override
  Stream<GroupConfig?> watchGroup(String groupId) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => null);
    }
    return _store._watchBroadcast(() {
      for (final group in _store._groups) {
        if (group.id == trimmed) return group;
      }
      return null;
    });
  }

  @override
  Stream<List<Member>> watchMembers(String groupId) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <Member>[]);
    }
    return _store._watchBroadcast(
      () => List<Member>.unmodifiable(
        _store._members.where((m) => m.groupId == trimmed),
      ),
    );
  }

  @override
  Future<void> updateGroupConfig(GroupConfig config) async {
    final idx = _store._groups.indexWhere((g) => g.id == config.id);
    if (idx < 0) return;

    final existing = _store._groups[idx];
    _store._groups[idx] = config.copyWith(
      inviteCode: config.inviteCode.trim().isEmpty
          ? existing.inviteCode
          : config.inviteCode,
      name: config.name.trim(),
    );
    await _store._persistAndNotify();
  }

  @override
  Future<Member> addMember({
    required String groupId,
    required String name,
    required String colorHex,
    required String avatarIcon,
  }) async {
    final created = Member(
      id: _store._generateUuidV4(),
      groupId: groupId,
      name: name.trim(),
      role: MemberRole.passenger,
      colorHex: colorHex,
      avatarIcon: avatarIcon,
      isActive: true,
    );
    _store._members.add(created);
    await _store._persistAndNotify();
    return created;
  }

  @override
  Future<void> updateMember(Member member) async {
    final idx = _store._members.indexWhere((m) => m.id == member.id);
    if (idx < 0) return;

    _store._members[idx] = member.copyWith(
      name: member.name.trim(),
      archivedAt: member.archivedAt?.toUtc(),
    );
    await _store._persistAndNotify();
  }

  @override
  Future<void> setMemberArchived(
    String memberId, {
    required bool archived,
  }) async {
    final idx = _store._members.indexWhere((m) => m.id == memberId);
    if (idx < 0) return;

    _store._members[idx] = _store._members[idx].copyWith(
      isActive: !archived,
      archivedAt: archived ? _store._now().toUtc() : null,
    );
    await _store._persistAndNotify();
  }
}

/// Device-local [TripRepository] enforcing single-standard-trip-per-day,
/// closed-month guards, and Spanish audit logs via [LocalGasGroupStore].
class LocalTripRepository implements TripRepository {
  LocalTripRepository(this._store);

  final LocalGasGroupStore _store;

  static int _compareTripsDescending(Trip a, Trip b) {
    final dateCmp = b.tripDate.compareTo(a.tripDate);
    if (dateCmp != 0) return dateCmp;
    final aUpdated = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bUpdated = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return bUpdated.compareTo(aUpdated);
  }

  String? _resolveMemberName(String? memberId) {
    final id = _normalizeNullableId(memberId);
    if (id == null) return null;
    for (final member in _store._members) {
      if (member.id == id) return member.name;
    }
    return null;
  }

  List<TripParticipant> _bindParticipants(
    String tripId,
    List<TripParticipant> participants,
  ) {
    return List<TripParticipant>.unmodifiable(
      participants.map(
        (p) => p.copyWith(
          id: p.id.isNotEmpty ? p.id : _store._generateUuidV4(),
          tripId: tripId,
        ),
      ),
    );
  }

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <Trip>[]);
    }
    return _store._watchBroadcast(() {
      final list = _store._trips
          .where((t) => t.groupId == trimmed && t.yearMonth == yearMonth)
          .toList()
        ..sort(_compareTripsDescending);
      return List<Trip>.unmodifiable(list);
    });
  }

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <Trip>[]);
    }
    return _store._watchBroadcast(() {
      final list = _store._trips.where((t) => t.groupId == trimmed).toList()
        ..sort(_compareTripsDescending);
      return List<Trip>.unmodifiable(list);
    });
  }

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    final normalizedDate = _normalizeDate(trip.tripDate);
    final yearMonth = formatYearMonthSafe(normalizedDate);
    if (_store._isMonthClosed(trip.groupId, yearMonth)) {
      throw MonthClosedException(yearMonth);
    }

    final normalizedActorId = _normalizeNullableId(actorMemberId);
    final nowUtc = _store._now().toUtc();

    final existingIdx = _store._trips.indexWhere(
      (t) =>
          t.groupId == trip.groupId &&
          !t.isSpecial &&
          _isSameCalendarDay(t.tripDate, normalizedDate),
    );

    final bool wasUpdate = existingIdx >= 0;
    final String tripId =
        wasUpdate ? _store._trips[existingIdx].id : _store._generateUuidV4();
    final String? createdBy = wasUpdate
        ? (_store._trips[existingIdx].createdBy ??
            _normalizeNullableId(trip.createdBy) ??
            normalizedActorId)
        : (_normalizeNullableId(trip.createdBy) ?? normalizedActorId);

    final normalizedDriverId = _normalizeNullableId(trip.driverMemberId);
    final boundParticipants = _bindParticipants(tripId, participants);
    final saved = trip.copyWith(
      id: tripId,
      tripDate: normalizedDate,
      isSpecial: false,
      driverMemberId: normalizedDriverId,
      createdBy: createdBy,
      updatedBy: normalizedActorId,
      updatedAt: nowUtc,
      participants: boundParticipants,
    );

    if (wasUpdate) {
      _store._trips[existingIdx] = saved;
    } else {
      _store._trips.add(saved);
    }

    _store._appendActivityLog(
      ActivityLogEntry(
        id: _store._generateUuidV4(),
        groupId: trip.groupId,
        tripId: tripId,
        actorMemberId: normalizedActorId,
        action: wasUpdate ? 'trip_updated' : 'trip_created',
        summary: SupabaseTripRepository.formatTripActivitySummary(
          actorName: actorName,
          verb: 'guardó viaje',
          trip: saved,
          participants: boundParticipants,
          driverName: _resolveMemberName(saved.driverMemberId),
        ),
        createdAt: nowUtc,
      ),
    );

    await _store._persistAndNotify();
    return saved;
  }

  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    final normalizedDate = _normalizeDate(trip.tripDate);
    final yearMonth = formatYearMonthSafe(normalizedDate);
    if (_store._isMonthClosed(trip.groupId, yearMonth)) {
      throw MonthClosedException(yearMonth);
    }

    final normalizedActorId = _normalizeNullableId(actorMemberId);
    final normalizedDriverId = _normalizeNullableId(trip.driverMemberId);
    final nowUtc = _store._now().toUtc();
    final tripId = _store._generateUuidV4();
    final boundParticipants = _bindParticipants(tripId, participants);

    final saved = trip.copyWith(
      id: tripId,
      tripDate: normalizedDate,
      isSpecial: true,
      driverMemberId: normalizedDriverId,
      createdBy: _normalizeNullableId(trip.createdBy) ?? normalizedActorId,
      updatedBy: normalizedActorId,
      updatedAt: nowUtc,
      participants: boundParticipants,
    );

    _store._trips.add(saved);
    _store._appendActivityLog(
      ActivityLogEntry(
        id: _store._generateUuidV4(),
        groupId: trip.groupId,
        tripId: tripId,
        actorMemberId: normalizedActorId,
        action: 'special_trip_created',
        summary: SupabaseTripRepository.formatTripActivitySummary(
          actorName: actorName,
          verb: 'añadió viaje especial',
          trip: saved,
          participants: boundParticipants,
          driverName: _resolveMemberName(saved.driverMemberId),
        ),
        createdAt: nowUtc,
      ),
    );

    await _store._persistAndNotify();
    return saved;
  }

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    if (trip.id.trim().isEmpty) {
      throw ArgumentError.value(
        trip.id,
        'trip.id',
        'Cannot update a trip without an id.',
      );
    }

    final normalizedDate = _normalizeDate(trip.tripDate);
    final targetYearMonth = formatYearMonthSafe(normalizedDate);
    if (_store._isMonthClosed(trip.groupId, targetYearMonth)) {
      throw MonthClosedException(targetYearMonth);
    }

    final idx = _store._trips.indexWhere(
      (t) => t.id == trip.id && t.groupId == trip.groupId,
    );
    if (idx < 0) {
      throw StateError('Trip not found in group ${trip.groupId}: ${trip.id}');
    }

    final existing = _store._trips[idx];
    if (_store._isMonthClosed(existing.groupId, existing.yearMonth)) {
      throw MonthClosedException(existing.yearMonth);
    }

    final normalizedActorId = _normalizeNullableId(actorMemberId);
    final normalizedDriverId = _normalizeNullableId(trip.driverMemberId);
    final nowUtc = _store._now().toUtc();
    final boundParticipants = _bindParticipants(existing.id, participants);

    final saved = trip.copyWith(
      id: existing.id,
      tripDate: normalizedDate,
      isSpecial: existing.isSpecial,
      driverMemberId: normalizedDriverId,
      createdBy: existing.createdBy ?? _normalizeNullableId(trip.createdBy),
      updatedBy: normalizedActorId,
      updatedAt: nowUtc,
      participants: boundParticipants,
    );

    _store._trips[idx] = saved;
    _store._appendActivityLog(
      ActivityLogEntry(
        id: _store._generateUuidV4(),
        groupId: trip.groupId,
        tripId: saved.id,
        actorMemberId: normalizedActorId,
        action: 'trip_updated',
        summary: SupabaseTripRepository.formatTripActivitySummary(
          actorName: actorName,
          verb: 'actualizó viaje',
          trip: saved,
          participants: boundParticipants,
          driverName: _resolveMemberName(saved.driverMemberId),
        ),
        createdAt: nowUtc,
      ),
    );

    await _store._persistAndNotify();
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
    if (_store._isMonthClosed(groupId, yearMonth)) {
      throw MonthClosedException(yearMonth);
    }

    final idx = _store._trips.indexWhere(
      (t) => t.id == tripId && t.groupId == groupId,
    );
    if (idx >= 0) {
      final existingYearMonth = _store._trips[idx].yearMonth;
      if (_store._isMonthClosed(groupId, existingYearMonth)) {
        throw MonthClosedException(existingYearMonth);
      }
      _store._trips.removeAt(idx);
    }

    final nowUtc = _store._now().toUtc();
    _store._appendActivityLog(
      ActivityLogEntry(
        id: _store._generateUuidV4(),
        groupId: groupId,
        tripId: null,
        actorMemberId: _normalizeNullableId(actorMemberId),
        action: 'trip_deleted',
        summary: SupabaseTripRepository.formatTripDeleteSummary(
          actorName: actorName,
          tripSummary: tripSummary,
        ),
        createdAt: nowUtc,
      ),
    );

    await _store._persistAndNotify();
  }

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <ActivityLogEntry>[]);
    }

    return _store._watchBroadcast(() {
      final matching = _store._activityLogs
          .where((e) => e.groupId == trimmed)
          .toList()
          .reversed
          .toList();
      matching.sort((a, b) {
        final aCreated = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bCreated = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bCreated.compareTo(aCreated);
      });
      final bounded = matching.length > limit
          ? matching.sublist(0, limit)
          : matching;
      return List<ActivityLogEntry>.unmodifiable(bounded);
    });
  }

  static String formatYearMonthSafe(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }
}

/// Device-local [SettlementRepository] persisted via [LocalGasGroupStore].
class LocalSettlementRepository implements SettlementRepository {
  LocalSettlementRepository(this._store);

  final LocalGasGroupStore _store;

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <MonthlySettlement>[]);
    }

    return _store._watchBroadcast(
      () => List<MonthlySettlement>.unmodifiable(
        _store._settlements.where(
          (s) => s.groupId == trimmed && s.yearMonth == yearMonth,
        ),
      ),
    );
  }

  @override
  Future<void> setMemberPaid({
    required String groupId,
    required String yearMonth,
    required String memberId,
    required bool isPaid,
    required double paidAmount,
  }) async {
    final idx = _store._settlements.indexWhere(
      (s) =>
          s.groupId == groupId &&
          s.yearMonth == yearMonth &&
          s.memberId == memberId,
    );

    final nextRecord = MonthlySettlement(
      id: idx >= 0
          ? _store._settlements[idx].id
          : _store._generateUuidV4(),
      groupId: groupId,
      yearMonth: yearMonth,
      memberId: memberId,
      isPaid: isPaid,
      paidAmount: isPaid ? CurrencyFormat.round2(paidAmount) : 0.0,
      paidAt: isPaid ? _store._now().toUtc() : null,
    );

    if (idx >= 0) {
      _store._settlements[idx] = nextRecord;
    } else {
      _store._settlements.add(nextRecord);
    }

    await _store._persistAndNotify();
  }

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) {
    final trimmed = groupId.trim();
    if (trimmed.isEmpty) {
      return _store._watchBroadcast(() => const <String>{});
    }

    return _store._watchBroadcast(
      () => Set<String>.unmodifiable(
        _store._closedMonths
            .where((c) => c.groupId == trimmed)
            .map((c) => c.yearMonth),
      ),
    );
  }

  @override
  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  }) async {
    if (closed) {
      final idx = _store._closedMonths.indexWhere(
        (c) => c.groupId == groupId && c.yearMonth == yearMonth,
      );
      final record = _ClosedMonthRecord(
        groupId: groupId,
        yearMonth: yearMonth,
        closedBy: _normalizeNullableId(driverId),
        closedAt: _store._now().toUtc(),
      );
      if (idx >= 0) {
        _store._closedMonths[idx] = record;
      } else {
        _store._closedMonths.add(record);
      }
    } else {
      _store._closedMonths.removeWhere(
        (c) => c.groupId == groupId && c.yearMonth == yearMonth,
      );
    }

    await _store._persistAndNotify();
  }

  @override
  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  }) async {
    final trimmedStation = stationId.trim();
    if (trimmedStation.isEmpty) {
      return const <FuelPriceSnapshot>[];
    }

    final cutoff = _store._now().toUtc().subtract(Duration(days: limitDays));
    final cutoffIso = _formatIsoDate(cutoff);

    final filtered = _store._fuelHistory
        .where(
          (s) =>
              s.stationId == trimmedStation &&
              s.fuelType == fuelType &&
              _formatIsoDate(s.recordedDate).compareTo(cutoffIso) >= 0,
        )
        .toList()
      ..sort((a, b) => a.recordedDate.compareTo(b.recordedDate));

    return List<FuelPriceSnapshot>.unmodifiable(filtered);
  }
}
