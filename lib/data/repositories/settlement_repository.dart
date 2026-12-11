import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/currency_format.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/settlement_models.dart';

/// Repository contract for monthly settlements, closed-month locks, and
/// historical fuel price series.
abstract class SettlementRepository {
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  );

  Future<void> setMemberPaid({
    required String groupId,
    required String yearMonth,
    required String memberId,
    required bool isPaid,
    required double paidAmount,
  });

  Stream<Set<String>> watchClosedMonths(String groupId);

  Future<void> setMonthClosed({
    required String groupId,
    required String yearMonth,
    required bool closed,
    required String driverId,
  });

  Future<List<FuelPriceSnapshot>> fetchFuelHistory({
    required String stationId,
    required FuelType fuelType,
    int limitDays = 90,
  });
}

/// Supabase Postgres + Realtime implementation of [SettlementRepository].
class SupabaseSettlementRepository implements SettlementRepository {
  SupabaseSettlementRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<MonthlySettlement>> watchSettlements(
    String groupId,
    String yearMonth,
  ) {
    if (groupId.trim().isEmpty) {
      return Stream.value(const <MonthlySettlement>[]);
    }

    // Keep a single Realtime eq filter on group_id and filter year_month
    // client-side to stay within Supabase Realtime's single-filter support.
    return _client
        .from('monthly_settlements')
        .stream(primaryKey: const ['id'])
        .eq('group_id', groupId)
        .map(
          (rows) => rows
              .where((row) => row['year_month'] == yearMonth)
              .map(MonthlySettlement.fromJson)
              .toList(growable: false),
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
    await _client.from('monthly_settlements').upsert(
      {
        'group_id': groupId,
        'year_month': yearMonth,
        'member_id': memberId,
        'is_paid': isPaid,
        'paid_amount': isPaid ? CurrencyFormat.round2(paidAmount) : 0.0,
        'paid_at': isPaid ? DateTime.now().toUtc().toIso8601String() : null,
      },
      onConflict: 'group_id,year_month,member_id',
    );
  }

  @override
  Stream<Set<String>> watchClosedMonths(String groupId) {
    if (groupId.trim().isEmpty) {
      return Stream.value(const <String>{});
    }

    return _client
        .from('closed_months')
        .stream(primaryKey: const ['group_id', 'year_month'])
        .eq('group_id', groupId)
        .map(
          (rows) =>
              rows.map((row) => row['year_month'] as String).toSet(),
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
      await _client.from('closed_months').upsert(
        {
          'group_id': groupId,
          'year_month': yearMonth,
          'closed_by': driverId.trim().isEmpty ? null : driverId,
        },
        onConflict: 'group_id,year_month',
      );
      return;
    }

    await _client
        .from('closed_months')
        .delete()
        .eq('group_id', groupId)
        .eq('year_month', yearMonth);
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

    final cutoff = DateTime.now().toUtc().subtract(Duration(days: limitDays));
    final cutoffIso = _formatIsoDate(cutoff);

    final rows = await _client
        .from('fuel_price_history')
        .select()
        .eq('station_id', trimmedStation)
        .eq('fuel_type', fuelType.dbValue)
        .gte('recorded_date', cutoffIso)
        .order('recorded_date', ascending: true);

    return rows
        .map(
          (row) => FuelPriceSnapshot.fromJson(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
