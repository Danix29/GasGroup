import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockTripDataSource extends Mock implements TripDataSource {}

class _FakePostgrestTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  _FakePostgrestTransformBuilder(this._resultFactory);

  final Future<T> Function() _resultFactory;

  @override
  PostgrestTransformBuilder<PostgrestList> select([String columns = '*']) {
    return _FakePostgrestTransformBuilder<PostgrestList>(
      () async {
        final result = await _resultFactory();
        if (result is PostgrestList) return result;
        if (result is PostgrestMap) return <PostgrestMap>[result];
        return (result as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      },
    );
  }

  @override
  PostgrestTransformBuilder<PostgrestMap> single() {
    return _FakePostgrestTransformBuilder<PostgrestMap>(
      () async {
        final result = await _resultFactory();
        if (result is PostgrestMap) return result;
        final list = result as List;
        return Map<String, dynamic>.from(list.single as Map);
      },
    );
  }

  @override
  PostgrestTransformBuilder<T> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) {
    return this;
  }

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

  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) => this;

  @override
  PostgrestFilterBuilder<T> gte(String column, Object value) => this;

  @override
  PostgrestFilterBuilder<T> lte(String column, Object value) => this;
}

class _FakeSupabaseQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeSupabaseQueryBuilder({
    this.onInsert,
    this.onSelectTrips,
  });

  final Future<dynamic> Function(Object values)? onInsert;
  final Future<PostgrestList> Function()? onSelectTrips;

  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) {
    return _FakePostgrestFilterBuilder<PostgrestList>(
      () => onSelectTrips!(),
    );
  }

  @override
  PostgrestFilterBuilder<dynamic> insert(
    Object values, {
    bool defaultToNull = true,
  }) {
    return _FakePostgrestFilterBuilder<dynamic>(
      () => onInsert!(values),
    );
  }
}

class _FakeRealtimeChannel extends Fake implements RealtimeChannel {
  void Function(RealtimeSubscribeStatus status, Object? error)?
      subscribeCallback;
  bool removed = false;

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) {
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
    Duration? timeout,
  ]) {
    subscribeCallback = callback;
    return this;
  }

  void emitStatus(RealtimeSubscribeStatus status, [Object? error]) {
    subscribeCallback?.call(status, error);
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  _FakeSupabaseClient({
    required this.tables,
    required this.realtimeChannel,
    this.onRpc,
  });

  final Map<String, SupabaseQueryBuilder> tables;
  final _FakeRealtimeChannel realtimeChannel;
  final Future<dynamic> Function(String fn, Map<String, dynamic>? params)? onRpc;

  @override
  SupabaseQueryBuilder from(String table) => tables[table]!;

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    return _FakePostgrestFilterBuilder<T>(
      () async => (await onRpc!(fn, params)) as T,
    );
  }

  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) {
    return realtimeChannel;
  }

  @override
  Future<String> removeChannel(RealtimeChannel channel) async {
    if (identical(channel, realtimeChannel)) {
      realtimeChannel.removed = true;
    }
    return 'ok';
  }
}

void main() {
  const groupId = 'group-1111';
  const driverId = 'member-driver';
  const anaId = 'member-ana';
  const hugoId = 'member-hugo';

  final sampleParticipants = [
    const TripParticipant(
      memberId: driverId,
      leg: TripLeg.both,
      shareAmount: 0.78,
    ),
    const TripParticipant(
      memberId: anaId,
      leg: TripLeg.both,
      shareAmount: 0.78,
    ),
    const TripParticipant(
      memberId: hugoId,
      leg: TripLeg.both,
      shareAmount: 0.78,
    ),
  ];

  final sampleStandardTrip = Trip(
    groupId: groupId,
    tripDate: DateTime(2026, 12, 11),
    isSpecial: false,
    mode: TripMode.roundTrip,
    distanceKm: 24.0,
    fuelPricePerL: 1.5,
    fuelSourceLabel: 'Plenoil Torrejón',
    totalCost: 2.34,
    participants: sampleParticipants,
  );

  final sampleSpecialTrip = Trip(
    groupId: groupId,
    tripDate: DateTime(2026, 12, 11),
    isSpecial: true,
    mode: TripMode.custom,
    distanceKm: 18.0,
    fuelPricePerL: 1.5,
    fuelSourceLabel: 'Repsol Alcalá',
    totalCost: 1.755,
    notes: 'Excursión biblioteca',
    participants: sampleParticipants.take(2).toList(),
  );

  setUpAll(() {
    registerFallbackValue(sampleStandardTrip);
    registerFallbackValue(sampleParticipants);
    registerFallbackValue(
      const ActivityLogEntry(
        groupId: groupId,
        action: 'trip_created',
        summary: 'fallback',
      ),
    );
  });

  group('SupabaseTripRepository', () {
    late _MockTripDataSource dataSource;
    late SupabaseTripRepository repository;

    setUp(() {
      dataSource = _MockTripDataSource();
      repository = SupabaseTripRepository(dataSource);
    });

    test(
      'upsertStandardTrip enforces isSpecial=false, invokes atomic upsert, and passes a Spanish activity summary',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(
          () => dataSource.upsertStandardTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
            activitySummary: any(named: 'activitySummary'),
          ),
        ).thenAnswer((invocation) async {
          final incomingTrip = invocation.namedArguments[#trip] as Trip;
          final incomingParticipants =
              invocation.namedArguments[#participants] as List<TripParticipant>;
          return incomingTrip.copyWith(
            id: 'trip-std-1',
            participants: incomingParticipants
                .map((p) => p.copyWith(tripId: 'trip-std-1'))
                .toList(),
          );
        });

        final saved = await repository.upsertStandardTrip(
          trip: sampleStandardTrip.copyWith(isSpecial: true),
          participants: sampleParticipants,
          actorMemberId: anaId,
          actorName: 'Ana',
        );

        expect(saved.id, 'trip-std-1');
        expect(saved.isSpecial, isFalse);

        final captured = verify(
          () => dataSource.upsertStandardTrip(
            trip: captureAny(named: 'trip'),
            participants: captureAny(named: 'participants'),
            actorMemberId: anaId,
            activitySummary: captureAny(named: 'activitySummary'),
          ),
        ).captured;

        final passedTrip = captured[0] as Trip;
        final passedParticipants = captured[1] as List<TripParticipant>;
        final activitySummary = captured[2] as String;

        expect(passedTrip.isSpecial, isFalse);
        expect(passedTrip.groupId, groupId);
        expect(passedParticipants, hasLength(3));
        expect(activitySummary, contains('Ana'));
        expect(activitySummary, contains('Ida y vuelta'));
        expect(activitySummary, contains('3 personas'));

        // Calling a second time for the same date invokes the same atomic upsert
        // path instead of creating a duplicate row.
        await repository.upsertStandardTrip(
          trip: sampleStandardTrip,
          participants: sampleParticipants,
          actorMemberId: driverId,
          actorName: 'Carlos',
        );
        verify(
          () => dataSource.upsertStandardTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: driverId,
            activitySummary: any(named: 'activitySummary'),
          ),
        ).called(1);
      },
    );

    test(
      'createSpecialTrip inserts isSpecial=true trip + participants and logs Spanish activity',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(
          () => dataSource.insertSpecialTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenAnswer((invocation) async {
          final incomingTrip = invocation.namedArguments[#trip] as Trip;
          return incomingTrip.copyWith(id: 'trip-special-1');
        });
        when(() => dataSource.insertActivityLog(any()))
            .thenAnswer((_) async {});

        final specialParticipants = sampleParticipants.take(2).toList();
        final saved = await repository.createSpecialTrip(
          trip: sampleSpecialTrip.copyWith(isSpecial: false),
          participants: specialParticipants,
          actorMemberId: driverId,
          actorName: 'Carlos',
        );

        expect(saved.id, 'trip-special-1');
        expect(saved.isSpecial, isTrue);

        final capturedTrip = verify(
          () => dataSource.insertSpecialTrip(
            trip: captureAny(named: 'trip'),
            participants: specialParticipants,
            actorMemberId: driverId,
          ),
        ).captured.single as Trip;
        expect(capturedTrip.isSpecial, isTrue);

        final capturedLog = verify(
          () => dataSource.insertActivityLog(captureAny()),
        ).captured.single as ActivityLogEntry;
        expect(capturedLog.groupId, groupId);
        expect(capturedLog.tripId, 'trip-special-1');
        expect(capturedLog.actorMemberId, driverId);
        expect(capturedLog.action, 'special_trip_created');
        expect(capturedLog.summary, contains('Carlos'));
        expect(capturedLog.summary, contains('especial'));
        expect(capturedLog.summary, contains('2 personas'));
      },
    );

    test(
      'updateTrip updates trip + participants and logs Spanish activity',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(
          () => dataSource.updateTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenAnswer((invocation) async => invocation.namedArguments[#trip] as Trip);
        when(() => dataSource.insertActivityLog(any()))
            .thenAnswer((_) async {});

        final existing = sampleStandardTrip.copyWith(id: 'trip-edit-1');
        final updated = await repository.updateTrip(
          trip: existing,
          participants: sampleParticipants,
          actorMemberId: hugoId,
          actorName: 'Hugo',
        );

        expect(updated.id, 'trip-edit-1');
        verify(
          () => dataSource.updateTrip(
            trip: any(named: 'trip'),
            participants: sampleParticipants,
            actorMemberId: hugoId,
          ),
        ).called(1);

        final capturedLog = verify(
          () => dataSource.insertActivityLog(captureAny()),
        ).captured.single as ActivityLogEntry;
        expect(capturedLog.action, 'trip_updated');
        expect(capturedLog.tripId, 'trip-edit-1');
        expect(capturedLog.summary, contains('Hugo'));
      },
    );

    test(
      'deleteTrip deletes trip and records Spanish activity log with null tripId',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(() => dataSource.deleteTrip('trip-del-1'))
            .thenAnswer((_) async {});
        when(() => dataSource.insertActivityLog(any()))
            .thenAnswer((_) async {});

        await repository.deleteTrip(
          groupId: groupId,
          tripId: 'trip-del-1',
          yearMonth: '2026-12',
          actorMemberId: anaId,
          actorName: 'Ana',
          tripSummary: 'viaje del 11/12',
        );

        verify(() => dataSource.deleteTrip('trip-del-1')).called(1);
        final capturedLog = verify(
          () => dataSource.insertActivityLog(captureAny()),
        ).captured.single as ActivityLogEntry;
        expect(capturedLog.groupId, groupId);
        expect(capturedLog.tripId, isNull);
        expect(capturedLog.actorMemberId, anaId);
        expect(capturedLog.action, 'trip_deleted');
        expect(capturedLog.summary, contains('Ana'));
        expect(capturedLog.summary, contains('viaje del 11/12'));
      },
    );

    test(
      'all mutations throw MonthClosedException and perform zero writes when month is closed',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => true);

        await expectLater(
          () => repository.upsertStandardTrip(
            trip: sampleStandardTrip,
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        await expectLater(
          () => repository.createSpecialTrip(
            trip: sampleSpecialTrip,
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        await expectLater(
          () => repository.updateTrip(
            trip: sampleStandardTrip.copyWith(id: 'trip-1'),
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        await expectLater(
          () => repository.deleteTrip(
            groupId: groupId,
            tripId: 'trip-1',
            yearMonth: '2026-12',
            actorMemberId: driverId,
            actorName: 'Carlos',
            tripSummary: 'viaje del 11/12',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        verifyNever(
          () => dataSource.upsertStandardTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
            activitySummary: any(named: 'activitySummary'),
          ),
        );
        verifyNever(
          () => dataSource.insertSpecialTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        );
        verifyNever(
          () => dataSource.updateTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        );
        verifyNever(() => dataSource.deleteTrip(any()));
        verifyNever(() => dataSource.insertActivityLog(any()));
      },
    );

    test(
      'maps Postgres MONTH_CLOSED PostgrestException to MonthClosedException on all mutations',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);

        const monthClosedError = PostgrestException(
          message: 'MONTH_CLOSED',
          code: 'P0001',
          details: 'Cannot modify or delete trips in a closed month.',
        );

        when(
          () => dataSource.upsertStandardTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
            activitySummary: any(named: 'activitySummary'),
          ),
        ).thenThrow(monthClosedError);
        when(
          () => dataSource.insertSpecialTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenThrow(monthClosedError);
        when(
          () => dataSource.updateTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenThrow(monthClosedError);
        when(() => dataSource.deleteTrip(any())).thenThrow(monthClosedError);

        await expectLater(
          () => repository.upsertStandardTrip(
            trip: sampleStandardTrip,
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(
            isA<MonthClosedException>()
                .having((e) => e.yearMonth, 'yearMonth', '2026-12'),
          ),
        );

        await expectLater(
          () => repository.createSpecialTrip(
            trip: sampleSpecialTrip,
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        await expectLater(
          () => repository.updateTrip(
            trip: sampleStandardTrip.copyWith(id: 'trip-1'),
            participants: sampleParticipants,
            actorMemberId: driverId,
            actorName: 'Carlos',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        await expectLater(
          () => repository.deleteTrip(
            groupId: groupId,
            tripId: 'trip-1',
            yearMonth: '2026-12',
            actorMemberId: driverId,
            actorName: 'Carlos',
            tripSummary: 'viaje del 11/12',
          ),
          throwsA(isA<MonthClosedException>()),
        );

        verifyNever(() => dataSource.insertActivityLog(any()));
      },
    );

    test(
      'createSpecialTrip and upsertStandardTrip normalize empty createdBy and actorMemberId to null',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(
          () => dataSource.insertSpecialTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenAnswer((invocation) async {
          final incomingTrip = invocation.namedArguments[#trip] as Trip;
          return incomingTrip.copyWith(id: 'trip-special-empty-actor');
        });
        when(
          () => dataSource.upsertStandardTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
            activitySummary: any(named: 'activitySummary'),
          ),
        ).thenAnswer((invocation) async {
          final incomingTrip = invocation.namedArguments[#trip] as Trip;
          return incomingTrip.copyWith(id: 'trip-std-empty-actor');
        });
        when(() => dataSource.insertActivityLog(any()))
            .thenAnswer((_) async {});

        await repository.createSpecialTrip(
          trip: sampleSpecialTrip.copyWith(createdBy: ''),
          participants: sampleParticipants.take(2).toList(),
          actorMemberId: '',
          actorName: '',
        );

        final specialTripCaptured = verify(
          () => dataSource.insertSpecialTrip(
            trip: captureAny(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: '',
          ),
        ).captured.single as Trip;
        expect(specialTripCaptured.createdBy, isNull);
        expect(specialTripCaptured.updatedBy, isNull);

        final specialLog = verify(
          () => dataSource.insertActivityLog(captureAny()),
        ).captured.single as ActivityLogEntry;
        expect(specialLog.actorMemberId, isNull);

        await repository.upsertStandardTrip(
          trip: sampleStandardTrip.copyWith(createdBy: '   '),
          participants: sampleParticipants,
          actorMemberId: '   ',
          actorName: 'Carlos',
        );

        final standardTripCaptured = verify(
          () => dataSource.upsertStandardTrip(
            trip: captureAny(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: '',
            activitySummary: any(named: 'activitySummary'),
          ),
        ).captured.single as Trip;
        expect(standardTripCaptured.createdBy, isNull);
        expect(standardTripCaptured.updatedBy, isNull);
      },
    );

    test(
      'createSpecialTrip, updateTrip, and deleteTrip succeed even when insertActivityLog throws',
      () async {
        when(() => dataSource.isMonthClosed(groupId, '2026-12'))
            .thenAnswer((_) async => false);
        when(
          () => dataSource.insertSpecialTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenAnswer((invocation) async {
          final incomingTrip = invocation.namedArguments[#trip] as Trip;
          return incomingTrip.copyWith(id: 'trip-special-committed');
        });
        when(
          () => dataSource.updateTrip(
            trip: any(named: 'trip'),
            participants: any(named: 'participants'),
            actorMemberId: any(named: 'actorMemberId'),
          ),
        ).thenAnswer((invocation) async => invocation.namedArguments[#trip] as Trip);
        when(() => dataSource.deleteTrip('trip-del-committed'))
            .thenAnswer((_) async {});
        when(() => dataSource.insertActivityLog(any())).thenThrow(
          const PostgrestException(message: 'activity_logs insert failed'),
        );

        final savedSpecial = await repository.createSpecialTrip(
          trip: sampleSpecialTrip,
          participants: sampleParticipants.take(2).toList(),
          actorMemberId: driverId,
          actorName: 'Carlos',
        );
        expect(savedSpecial.id, 'trip-special-committed');

        final savedUpdated = await repository.updateTrip(
          trip: sampleStandardTrip.copyWith(id: 'trip-upd-committed'),
          participants: sampleParticipants,
          actorMemberId: driverId,
          actorName: 'Carlos',
        );
        expect(savedUpdated.id, 'trip-upd-committed');

        await expectLater(
          repository.deleteTrip(
            groupId: groupId,
            tripId: 'trip-del-committed',
            yearMonth: '2026-12',
            actorMemberId: driverId,
            actorName: 'Carlos',
            tripSummary: 'viaje del 11/12',
          ),
          completes,
        );

        verify(() => dataSource.insertActivityLog(any())).called(3);
      },
    );
  });

  group('SupabaseTripDataSource', () {
    Map<String, dynamic> buildTripRow({String id = 'trip-rt-1'}) => {
          'id': id,
          'group_id': groupId,
          'trip_date': '2026-12-11',
          'is_special': false,
          'mode': 'round_trip',
          'distance_km': 24.0,
          'fuel_price_per_l': 1.5,
          'fuel_source_label': 'Plenoil Torrejón',
          'total_cost': 2.34,
          'notes': null,
          'created_by': null,
          'updated_by': null,
          'trip_participants': const <Map<String, dynamic>>[],
        };

    test(
      'insertSpecialTrip normalizes empty createdBy and actorMemberId to null before Postgres insert',
      () async {
        Map<String, dynamic>? insertedTripPayload;
        final channel = _FakeRealtimeChannel();
        final client = _FakeSupabaseClient(
          realtimeChannel: channel,
          tables: {
            'trips': _FakeSupabaseQueryBuilder(
              onInsert: (values) async {
                insertedTripPayload = Map<String, dynamic>.from(values as Map);
                return {
                  ...insertedTripPayload!,
                  'id': 'trip-special-db-1',
                };
              },
            ),
            'trip_participants': _FakeSupabaseQueryBuilder(
              onInsert: (values) async {
                final rows = values as List<dynamic>;
                return rows
                    .map(
                      (row) => {
                        ...Map<String, dynamic>.from(row as Map),
                        'id': 'tp-db-1',
                      },
                    )
                    .toList();
              },
            ),
          },
        );

        final ds = SupabaseTripDataSource(client);
        final saved = await ds.insertSpecialTrip(
          trip: sampleSpecialTrip.copyWith(createdBy: '', driverMemberId: ''),
          participants: const [],
          actorMemberId: '',
        );

        expect(saved.id, 'trip-special-db-1');
        expect(insertedTripPayload, isNotNull);
        expect(insertedTripPayload!.containsKey('created_by'), isTrue);
        expect(insertedTripPayload!['created_by'], isNull);
        expect(insertedTripPayload!.containsKey('updated_by'), isTrue);
        expect(insertedTripPayload!['updated_by'], isNull);
        expect(insertedTripPayload!.containsKey('driver_member_id'), isTrue);
        expect(insertedTripPayload!['driver_member_id'], isNull);

        await ds.insertSpecialTrip(
          trip: sampleSpecialTrip.copyWith(driverMemberId: anaId),
          participants: const [],
          actorMemberId: anaId,
        );
        expect(insertedTripPayload!['driver_member_id'], anaId);
      },
    );

    test(
      '_watchTrips recovers after initial fetch error when Realtime first subscribes',
      () async {
        var fetchAttempt = 0;
        final channel = _FakeRealtimeChannel();
        final client = _FakeSupabaseClient(
          realtimeChannel: channel,
          tables: {
            'trips': _FakeSupabaseQueryBuilder(
              onSelectTrips: () async {
                fetchAttempt++;
                if (fetchAttempt == 1) {
                  throw const PostgrestException(message: 'offline at startup');
                }
                return [buildTripRow(id: 'trip-recovered-1')];
              },
            ),
          },
        );

        final ds = SupabaseTripDataSource(client);
        final events = <Object>[];
        final dataCompleter = Completer<List<Trip>>();

        final sub = ds.watchMonthTrips(groupId, '2026-12').listen(
          (trips) {
            events.add(trips);
            if (!dataCompleter.isCompleted) {
              dataCompleter.complete(trips);
            }
          },
          onError: (Object err) {
            events.add(err);
          },
        );
        addTearDown(sub.cancel);

        // Wait for initial fetch error to propagate.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(events, hasLength(1));
        expect(events.first, isA<PostgrestException>());

        // First Realtime subscribe must recover from lastLoadFailed!
        channel.emitStatus(RealtimeSubscribeStatus.subscribed);

        final recovered =
            await dataCompleter.future.timeout(const Duration(seconds: 2));
        expect(recovered.single.id, 'trip-recovered-1');
        expect(fetchAttempt, 2);
      },
    );

    test(
      '_watchTrips recovers cleanly via fallback reload after channelError/timedOut without getting stuck',
      () async {
        var fetchAttempt = 0;
        final channel = _FakeRealtimeChannel();
        final client = _FakeSupabaseClient(
          realtimeChannel: channel,
          tables: {
            'trips': _FakeSupabaseQueryBuilder(
              onSelectTrips: () async {
                fetchAttempt++;
                if (fetchAttempt == 1) {
                  throw const PostgrestException(message: 'initial failure');
                }
                return [buildTripRow(id: 'trip-recovered-2')];
              },
            ),
          },
        );

        final ds = SupabaseTripDataSource(client);
        final errors = <Object>[];
        final dataCompleter = Completer<List<Trip>>();

        final sub = ds.watchAllTrips(groupId).listen(
          (trips) {
            if (!dataCompleter.isCompleted) {
              dataCompleter.complete(trips);
            }
          },
          onError: errors.add,
        );
        addTearDown(sub.cancel);

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(errors, hasLength(1));

        channel.emitStatus(RealtimeSubscribeStatus.channelError);
        channel.emitStatus(RealtimeSubscribeStatus.timedOut);

        final recovered =
            await dataCompleter.future.timeout(const Duration(seconds: 2));
        expect(recovered.single.id, 'trip-recovered-2');
        expect(fetchAttempt, 2);

        await sub.cancel();
        expect(channel.removed, isTrue);
      },
    );

    test(
      'updateTrip calls atomic update_trip_with_participants RPC in a single transaction',
      () async {
        String? calledFn;
        Map<String, dynamic>? calledParams;
        final channel = _FakeRealtimeChannel();
        final client = _FakeSupabaseClient(
          realtimeChannel: channel,
          tables: const {},
          onRpc: (fn, params) async {
            calledFn = fn;
            calledParams = params;
            return {
              ...buildTripRow(id: 'trip-special-upd'),
              'is_special': true,
              'mode': 'custom',
              'distance_km': 18.0,
              'notes': 'Actualizado atómico',
              'updated_by': driverId,
            };
          },
        );

        final ds = SupabaseTripDataSource(client);
        final saved = await ds.updateTrip(
          trip: sampleSpecialTrip.copyWith(
            id: 'trip-special-upd',
            notes: 'Actualizado atómico',
          ),
          participants: sampleParticipants.take(2).toList(),
          actorMemberId: '   ',
        );

        expect(calledFn, 'update_trip_with_participants');
        expect(calledParams, isNotNull);
        expect(calledParams!['p_trip_id'], 'trip-special-upd');
        expect(calledParams!['p_group_id'], groupId);
        expect(calledParams!['p_trip_date'], '2026-12-11');
        expect(calledParams!['p_mode'], 'custom');
        expect(calledParams!['p_distance_km'], 18.0);
        expect(calledParams!['p_notes'], 'Actualizado atómico');
        expect(calledParams!['p_actor_member_id'], isNull);
        expect(calledParams!['p_activity_summary'], isNull);
        expect(calledParams!.containsKey('p_driver_member_id'), isTrue);
        expect(calledParams!['p_driver_member_id'], isNull);
        expect(calledParams!['p_participants'], [
          {'member_id': driverId, 'leg': 'both', 'share_amount': 0.78},
          {'member_id': anaId, 'leg': 'both', 'share_amount': 0.78},
        ]);
        expect(saved.id, 'trip-special-upd');
        expect(saved.participants, hasLength(2));
        expect(saved.participants.first.tripId, 'trip-special-upd');

        await ds.updateTrip(
          trip: sampleSpecialTrip.copyWith(
            id: 'trip-special-upd',
            driverMemberId: anaId,
          ),
          participants: sampleParticipants.take(2).toList(),
          actorMemberId: anaId,
        );
        expect(calledParams!['p_driver_member_id'], anaId);

        await expectLater(
          () => ds.updateTrip(
            trip: sampleSpecialTrip.copyWith(id: ''),
            participants: const [],
            actorMemberId: driverId,
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'upsertStandardTrip RPC forwards p_driver_member_id and normalizes empty/null to null',
      () async {
        String? calledFn;
        Map<String, dynamic>? calledParams;
        final channel = _FakeRealtimeChannel();
        final client = _FakeSupabaseClient(
          realtimeChannel: channel,
          tables: const {},
          onRpc: (fn, params) async {
            calledFn = fn;
            calledParams = params;
            return {
              ...buildTripRow(id: 'trip-std-rpc-1'),
              'driver_member_id': params?['p_driver_member_id'],
            };
          },
        );

        final ds = SupabaseTripDataSource(client);
        final savedCustom = await ds.upsertStandardTrip(
          trip: sampleStandardTrip.copyWith(driverMemberId: anaId),
          participants: sampleParticipants,
          actorMemberId: anaId,
          activitySummary: 'Ana guardó viaje',
        );
        expect(calledFn, 'upsert_standard_trip');
        expect(calledParams!['p_driver_member_id'], anaId);
        expect(savedCustom.driverMemberId, anaId);

        final savedRegular = await ds.upsertStandardTrip(
          trip: sampleStandardTrip.copyWith(driverMemberId: '  '),
          participants: sampleParticipants,
          actorMemberId: driverId,
          activitySummary: 'Carlos guardó viaje',
        );
        expect(calledParams!.containsKey('p_driver_member_id'), isTrue);
        expect(calledParams!['p_driver_member_id'], isNull);
        expect(savedRegular.driverMemberId, isNull);
      },
    );

    test(
      'formatTripActivitySummary formats "no fue nadie" log cleanly and appends custom driver suffix when provided',
      () {
        final noTrip = Trip(
          id: 'trip-no-riders',
          groupId: groupId,
          tripDate: DateTime(2026, 12, 11),
          isSpecial: false,
          mode: TripMode.roundTrip,
          distanceKm: 0.0,
          fuelPricePerL: 1.5,
          fuelSourceLabel: 'Plenoil',
          totalCost: 0.0,
          notes: 'Sin viaje',
          participants: const [],
        );

        final summary = SupabaseTripRepository.formatTripActivitySummary(
          actorName: 'Ana',
          verb: 'guardó viaje',
          trip: noTrip,
          participants: const [],
        );
        expect(summary, 'Ana marcó que no fue nadie el 11/12');

        final customDriverTrip = sampleStandardTrip.copyWith(
          driverMemberId: anaId,
        );
        final withDriver = SupabaseTripRepository.formatTripActivitySummary(
          actorName: 'Carlos',
          verb: 'guardó viaje',
          trip: customDriverTrip,
          participants: sampleParticipants,
          driverName: 'Ana',
        );
        expect(
          withDriver,
          'Carlos guardó viaje del 11/12 (Ida y vuelta · 3 personas) · conduce Ana',
        );

        final withoutDriverId = SupabaseTripRepository.formatTripActivitySummary(
          actorName: 'Carlos',
          verb: 'guardó viaje',
          trip: sampleStandardTrip,
          participants: sampleParticipants,
          driverName: 'Ana',
        );
        expect(withoutDriverId, isNot(contains('conduce')));
      },
    );
  });
}
