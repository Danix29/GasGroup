import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/data/repositories/trip_repository.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/models/trip_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockTripDataSource extends Mock implements TripDataSource {}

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
  });
}
