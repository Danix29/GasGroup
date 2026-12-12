import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/settlement_models.dart';
import '../../domain/models/trip_models.dart';

String? _normalizeUuid(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Thrown when a trip mutation targets a month locked in `closed_months`.
class MonthClosedException implements Exception {
  const MonthClosedException([
    this.yearMonth = '',
    this.message = 'El mes está cerrado y no permite modificar viajes.',
  ]);

  final String yearMonth;
  final String message;

  @override
  String toString() => yearMonth.isEmpty
      ? 'MonthClosedException: $message'
      : 'MonthClosedException($yearMonth): $message';
}

/// Low-level persistence & realtime transport consumed by [SupabaseTripRepository].
abstract class TripDataSource {
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth);

  Stream<List<Trip>> watchAllTrips(String groupId);

  Future<bool> isMonthClosed(String groupId, String yearMonth);

  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String activitySummary,
  });

  Future<Trip> insertSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
  });

  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
  });

  Future<void> deleteTrip(String tripId);

  Future<void> insertActivityLog(ActivityLogEntry entry);

  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  });
}

/// Supabase implementation of [TripDataSource] using PostgREST, RPCs, and
/// Postgres Changes Realtime subscriptions across `trips` & `trip_participants`.
class SupabaseTripDataSource implements TripDataSource {
  SupabaseTripDataSource(this._client);

  final SupabaseClient _client;
  static int _channelSequence = 0;

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) {
    return _watchTrips(groupId, yearMonth: yearMonth);
  }

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) {
    return _watchTrips(groupId);
  }

  Stream<List<Trip>> _watchTrips(String groupId, {String? yearMonth}) {
    if (groupId.trim().isEmpty) {
      return Stream.value(const <Trip>[]);
    }

    late final StreamController<List<Trip>> controller;
    RealtimeChannel? channel;
    Timer? debounceTimer;
    Timer? retryTimer;
    var isClosed = false;
    var isFetching = false;
    var refetchPending = false;
    var hasSubscribedOnce = false;
    var hasEmittedData = false;
    var lastLoadFailed = false;
    var retryAttempts = 0;
    var knownTripIds = <String>{};

    Future<List<Trip>> fetchTrips() async {
      PostgrestFilterBuilder<PostgrestList> query = _client
          .from('trips')
          .select('*, trip_participants(*)')
          .eq('group_id', groupId);

      if (yearMonth != null) {
        final (startIso, endIso) = _monthDateBounds(yearMonth);
        query = query.gte('trip_date', startIso).lte('trip_date', endIso);
      }

      final rows = await query
          .order('trip_date', ascending: false)
          .order('updated_at', ascending: false);

      return rows
          .map((row) => Trip.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false);
    }

    Future<void> load() async {
      if (isClosed) return;
      isFetching = true;
      try {
        final trips = await fetchTrips();
        if (isClosed) return;
        lastLoadFailed = false;
        hasEmittedData = true;
        retryAttempts = 0;
        retryTimer?.cancel();
        retryTimer = null;
        knownTripIds = trips.map((t) => t.id).toSet();
        controller.add(trips);
      } catch (error, stackTrace) {
        lastLoadFailed = true;
        if (!isClosed) {
          controller.addError(error, stackTrace);
        }
      } finally {
        isFetching = false;
        if (refetchPending && !isClosed) {
          refetchPending = false;
          unawaited(load());
        }
      }
    }

    void scheduleReload() {
      if (isClosed) return;
      debounceTimer?.cancel();
      debounceTimer = Timer(const Duration(milliseconds: 50), () {
        if (isClosed) return;
        if (isFetching) {
          refetchPending = true;
        } else {
          unawaited(load());
        }
      });
    }

    void scheduleRecoveryReload() {
      if (isClosed) return;
      if (retryTimer?.isActive ?? false) return;
      final delay = retryAttempts == 0
          ? const Duration(milliseconds: 250)
          : Duration(seconds: 1 << (retryAttempts - 1).clamp(0, 4));
      retryAttempts++;
      retryTimer = Timer(delay, () {
        retryTimer = null;
        if (isClosed) return;
        if (isFetching) {
          refetchPending = true;
        } else {
          unawaited(load());
        }
      });
    }

    controller = StreamController<List<Trip>>(
      onListen: () {
        unawaited(load());
        final topic =
            'gasgroup:trips:$groupId:${yearMonth ?? 'all'}:${_channelSequence++}';
        channel = _client.channel(topic)
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'trips',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'group_id',
              value: groupId,
            ),
            callback: (_) => scheduleReload(),
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'trip_participants',
            callback: (payload) {
              final tripId = (payload.newRecord['trip_id'] ??
                  payload.oldRecord['trip_id']) as String?;
              if (tripId == null ||
                  knownTripIds.contains(tripId) ||
                  isFetching) {
                scheduleReload();
              }
            },
          )
          ..subscribe((status, [error]) {
            if (isClosed) return;
            switch (status) {
              case RealtimeSubscribeStatus.subscribed:
                retryTimer?.cancel();
                retryTimer = null;
                retryAttempts = 0;
                if (hasSubscribedOnce || lastLoadFailed || !hasEmittedData) {
                  scheduleReload();
                }
                hasSubscribedOnce = true;
              case RealtimeSubscribeStatus.channelError:
              case RealtimeSubscribeStatus.timedOut:
                if (!hasEmittedData &&
                    !lastLoadFailed &&
                    !isFetching &&
                    error != null) {
                  controller.addError(error);
                }
                scheduleRecoveryReload();
              case RealtimeSubscribeStatus.closed:
                if (lastLoadFailed || !hasEmittedData) {
                  scheduleRecoveryReload();
                }
            }
          });
      },
      onCancel: () {
        isClosed = true;
        debounceTimer?.cancel();
        retryTimer?.cancel();
        if (channel != null) {
          unawaited(_client.removeChannel(channel!));
        }
        unawaited(controller.close());
      },
    );

    return controller.stream;
  }

  @override
  Future<bool> isMonthClosed(String groupId, String yearMonth) async {
    final row = await _client
        .from('closed_months')
        .select('year_month')
        .eq('group_id', groupId)
        .eq('year_month', yearMonth)
        .maybeSingle();
    return row != null;
  }

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String activitySummary,
  }) async {
    final response = await _client.rpc<dynamic>(
      'upsert_standard_trip',
      params: {
        'p_group_id': trip.groupId,
        'p_trip_date': _formatIsoDate(trip.tripDate),
        'p_mode': trip.mode.dbValue,
        'p_distance_km': trip.distanceKm,
        'p_fuel_price_per_l': trip.fuelPricePerL,
        'p_fuel_source_label': trip.fuelSourceLabel,
        'p_total_cost': trip.totalCost,
        'p_notes': trip.notes,
        'p_actor_member_id': _normalizeUuid(actorMemberId),
        'p_participants':
            participants.map((p) => p.toRpcJson()).toList(growable: false),
        'p_activity_summary': activitySummary,
        'p_driver_member_id': _normalizeUuid(trip.driverMemberId),
      },
    );

    final rowMap = response is List
        ? Map<String, dynamic>.from(response.first as Map)
        : Map<String, dynamic>.from(response as Map);
    final saved = Trip.fromJson(rowMap);
    return saved.copyWith(
      participants: participants
          .map((p) => p.copyWith(tripId: saved.id))
          .toList(growable: false),
    );
  }

  @override
  Future<Trip> insertSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
  }) async {
    final actor = _normalizeUuid(actorMemberId);
    final createdBy = _normalizeUuid(trip.createdBy) ?? actor;
    final row = await _client
        .from('trips')
        .insert({
          'group_id': trip.groupId,
          'trip_date': _formatIsoDate(trip.tripDate),
          'is_special': true,
          'mode': trip.mode.dbValue,
          'distance_km': trip.distanceKm,
          'fuel_price_per_l': trip.fuelPricePerL,
          'fuel_source_label': trip.fuelSourceLabel,
          'total_cost': trip.totalCost,
          'driver_member_id': _normalizeUuid(trip.driverMemberId),
          'notes': trip.notes,
          'created_by': createdBy,
          'updated_by': actor,
        })
        .select()
        .single();

    final saved = Trip.fromJson(row);
    var savedParticipants = participants
        .map((p) => p.copyWith(tripId: saved.id))
        .toList(growable: false);
    if (participants.isNotEmpty) {
      final insertedRows = await _client
          .from('trip_participants')
          .insert(
            participants
                .map((p) => p.copyWith(id: '', tripId: saved.id).toJson())
                .toList(growable: false),
          )
          .select();
      savedParticipants = insertedRows
          .map(
            (r) => TripParticipant.fromJson(Map<String, dynamic>.from(r)),
          )
          .toList(growable: false);
    }

    return saved.copyWith(participants: savedParticipants);
  }

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    String? activitySummary,
  }) async {
    if (trip.id.trim().isEmpty) {
      throw ArgumentError.value(
        trip.id,
        'trip.id',
        'Cannot update a trip without an id.',
      );
    }

    final actor = _normalizeUuid(actorMemberId);
    final response = await _client.rpc<dynamic>(
      'update_trip_with_participants',
      params: {
        'p_trip_id': trip.id,
        'p_group_id': trip.groupId,
        'p_trip_date': _formatIsoDate(trip.tripDate),
        'p_mode': trip.mode.dbValue,
        'p_distance_km': trip.distanceKm,
        'p_fuel_price_per_l': trip.fuelPricePerL,
        'p_fuel_source_label': trip.fuelSourceLabel,
        'p_total_cost': trip.totalCost,
        'p_notes': trip.notes,
        'p_actor_member_id': actor,
        'p_participants':
            participants.map((p) => p.toRpcJson()).toList(growable: false),
        'p_activity_summary': activitySummary,
        'p_driver_member_id': _normalizeUuid(trip.driverMemberId),
      },
    );

    final rowMap = response is List
        ? Map<String, dynamic>.from(response.first as Map)
        : Map<String, dynamic>.from(response as Map);
    final saved = Trip.fromJson(rowMap);
    return saved.copyWith(
      participants: participants
          .map((p) => p.copyWith(tripId: saved.id))
          .toList(growable: false),
    );
  }

  @override
  Future<void> deleteTrip(String tripId) async {
    await _client.from('trips').delete().eq('id', tripId);
  }

  @override
  Future<void> insertActivityLog(ActivityLogEntry entry) async {
    await _client.from('activity_logs').insert(entry.toJson());
  }

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) {
    if (groupId.trim().isEmpty) {
      return Stream.value(const <ActivityLogEntry>[]);
    }

    return _client
        .from('activity_logs')
        .stream(primaryKey: const ['id'])
        .eq('group_id', groupId)
        .order('created_at', ascending: false)
        .limit(limit)
        .map(
          (rows) =>
              rows.map(ActivityLogEntry.fromJson).toList(growable: false),
        );
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static (String startIso, String endIso) _monthDateBounds(String yearMonth) {
    final parts = yearMonth.split('-');
    if (parts.length != 2) {
      throw FormatException('Invalid yearMonth format: $yearMonth');
    }
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    if (month < 1 || month > 12) {
      throw FormatException('Invalid month in yearMonth: $yearMonth');
    }
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 0);
    return (_formatIsoDate(start), _formatIsoDate(end));
  }
}

/// Repository contract for reading, mutating, and auditing group trips.
abstract class TripRepository {
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth);

  Stream<List<Trip>> watchAllTrips(String groupId);

  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  });

  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  });

  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  });

  Future<void> deleteTrip({
    required String groupId,
    required String tripId,
    required String yearMonth,
    required String actorMemberId,
    required String actorName,
    required String tripSummary,
  });

  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  });
}

/// Coordinates closed-month checks, atomic trip mutations, and Spanish audit logs.
class SupabaseTripRepository implements TripRepository {
  SupabaseTripRepository(this._dataSource);

  factory SupabaseTripRepository.fromClient(SupabaseClient client) {
    return SupabaseTripRepository(SupabaseTripDataSource(client));
  }

  final TripDataSource _dataSource;

  @override
  Stream<List<Trip>> watchMonthTrips(String groupId, String yearMonth) {
    return _dataSource.watchMonthTrips(groupId, yearMonth);
  }

  @override
  Stream<List<Trip>> watchAllTrips(String groupId) {
    return _dataSource.watchAllTrips(groupId);
  }

  @override
  Future<Trip> upsertStandardTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    final yearMonth = trip.yearMonth;
    await _ensureMonthOpen(trip.groupId, yearMonth);

    final normalizedActorId = _normalizeUuid(actorMemberId);
    final normalizedDriverId = _normalizeUuid(trip.driverMemberId);
    final standardTrip = trip.copyWith(
      isSpecial: false,
      driverMemberId: normalizedDriverId,
      createdBy: _normalizeUuid(trip.createdBy) ?? normalizedActorId,
      updatedBy: normalizedActorId,
      participants: participants,
    );

    final summary = formatTripActivitySummary(
      actorName: actorName,
      verb: 'guardó viaje',
      trip: standardTrip,
      participants: participants,
      driverName: (normalizedDriverId != null &&
              normalizedDriverId == normalizedActorId)
          ? actorName
          : null,
    );

    try {
      return await _dataSource.upsertStandardTrip(
        trip: standardTrip,
        participants: participants,
        actorMemberId: normalizedActorId ?? '',
        activitySummary: summary,
      );
    } catch (error) {
      if (_isMonthClosedError(error)) {
        throw MonthClosedException(yearMonth);
      }
      rethrow;
    }
  }

  @override
  Future<Trip> createSpecialTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    final yearMonth = trip.yearMonth;
    await _ensureMonthOpen(trip.groupId, yearMonth);

    final normalizedActorId = _normalizeUuid(actorMemberId);
    final normalizedDriverId = _normalizeUuid(trip.driverMemberId);
    final specialTrip = trip.copyWith(
      isSpecial: true,
      driverMemberId: normalizedDriverId,
      createdBy: _normalizeUuid(trip.createdBy) ?? normalizedActorId,
      updatedBy: normalizedActorId,
      participants: participants,
    );

    final Trip saved;
    try {
      saved = await _dataSource.insertSpecialTrip(
        trip: specialTrip,
        participants: participants,
        actorMemberId: normalizedActorId ?? '',
      );
    } catch (error) {
      if (_isMonthClosedError(error)) {
        throw MonthClosedException(yearMonth);
      }
      rethrow;
    }

    final savedDriverId = _normalizeUuid(saved.driverMemberId);
    await _recordActivityLogBestEffort(
      ActivityLogEntry(
        groupId: trip.groupId,
        tripId: saved.id.isEmpty ? null : saved.id,
        actorMemberId: normalizedActorId,
        action: 'special_trip_created',
        summary: formatTripActivitySummary(
          actorName: actorName,
          verb: 'añadió viaje especial',
          trip: saved,
          participants: participants,
          driverName:
              (savedDriverId != null && savedDriverId == normalizedActorId)
                  ? actorName
                  : null,
        ),
      ),
    );

    return saved;
  }

  @override
  Future<Trip> updateTrip({
    required Trip trip,
    required List<TripParticipant> participants,
    required String actorMemberId,
    required String actorName,
  }) async {
    final yearMonth = trip.yearMonth;
    await _ensureMonthOpen(trip.groupId, yearMonth);

    final normalizedActorId = _normalizeUuid(actorMemberId);
    final normalizedDriverId = _normalizeUuid(trip.driverMemberId);
    final updatedTrip = trip.copyWith(
      driverMemberId: normalizedDriverId,
      createdBy: _normalizeUuid(trip.createdBy),
      updatedBy: normalizedActorId,
      participants: participants,
    );

    final Trip saved;
    try {
      saved = await _dataSource.updateTrip(
        trip: updatedTrip,
        participants: participants,
        actorMemberId: normalizedActorId ?? '',
      );
    } catch (error) {
      if (_isMonthClosedError(error)) {
        throw MonthClosedException(yearMonth);
      }
      rethrow;
    }

    final savedDriverId = _normalizeUuid(saved.driverMemberId);
    await _recordActivityLogBestEffort(
      ActivityLogEntry(
        groupId: trip.groupId,
        tripId: saved.id.isEmpty ? null : saved.id,
        actorMemberId: normalizedActorId,
        action: 'trip_updated',
        summary: formatTripActivitySummary(
          actorName: actorName,
          verb: 'actualizó viaje',
          trip: saved,
          participants: participants,
          driverName:
              (savedDriverId != null && savedDriverId == normalizedActorId)
                  ? actorName
                  : null,
        ),
      ),
    );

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
    await _ensureMonthOpen(groupId, yearMonth);

    try {
      await _dataSource.deleteTrip(tripId);
    } catch (error) {
      if (_isMonthClosedError(error)) {
        throw MonthClosedException(yearMonth);
      }
      rethrow;
    }

    await _recordActivityLogBestEffort(
      ActivityLogEntry(
        groupId: groupId,
        tripId: null,
        actorMemberId: _normalizeUuid(actorMemberId),
        action: 'trip_deleted',
        summary: formatTripDeleteSummary(
          actorName: actorName,
          tripSummary: tripSummary,
        ),
      ),
    );
  }

  Future<void> _recordActivityLogBestEffort(ActivityLogEntry entry) async {
    try {
      await _dataSource.insertActivityLog(entry);
    } catch (_) {
      // Activity logging is best-effort once the primary trip mutation commits;
      // never surface a log error as a failed save or trigger duplicate retries.
    }
  }

  @override
  Stream<List<ActivityLogEntry>> watchActivityLogs(
    String groupId, {
    int limit = 50,
  }) {
    return _dataSource.watchActivityLogs(groupId, limit: limit);
  }

  Future<void> _ensureMonthOpen(String groupId, String yearMonth) async {
    final closed = await _dataSource.isMonthClosed(groupId, yearMonth);
    if (closed) {
      throw MonthClosedException(yearMonth);
    }
  }

  static bool _isMonthClosedError(Object error) {
    if (error is MonthClosedException) return true;
    if (error is PostgrestException) {
      return error.message.contains('MONTH_CLOSED') ||
          (error.details?.toString().contains('MONTH_CLOSED') ?? false);
    }
    return error.toString().contains('MONTH_CLOSED');
  }

  /// Formats a human-readable Spanish trip activity log summary.
  static String formatTripActivitySummary({
    required String actorName,
    required String verb,
    required Trip trip,
    required List<TripParticipant> participants,
    String? driverName,
  }) {
    final actor = actorName.trim().isEmpty ? 'Un miembro' : actorName.trim();
    final d = trip.tripDate;
    final dateLabel =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    if (participants.isEmpty && trip.totalCost == 0) {
      return '$actor marcó que no fue nadie el $dateLabel';
    }
    final count = participants.map((p) => p.memberId).toSet().length;
    final peopleLabel = count == 1 ? '1 persona' : '$count personas';
    final trimmedDriver = driverName?.trim() ?? '';
    final hasCustomDriver =
        trip.driverMemberId != null && trip.driverMemberId!.trim().isNotEmpty;
    final driverSuffix = hasCustomDriver && trimmedDriver.isNotEmpty
        ? ' · conduce $trimmedDriver'
        : '';
    return '$actor $verb del $dateLabel (${trip.mode.label} · $peopleLabel)$driverSuffix';
  }

  /// Formats a human-readable Spanish trip deletion log summary.
  static String formatTripDeleteSummary({
    required String actorName,
    required String tripSummary,
  }) {
    final actor = actorName.trim().isEmpty ? 'Un miembro' : actorName.trim();
    final detail = tripSummary.trim().isEmpty ? 'un viaje' : tripSummary.trim();
    return '$actor eliminó $detail';
  }
}
