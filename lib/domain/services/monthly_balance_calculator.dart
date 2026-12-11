import '../../core/utils/currency_format.dart';
import '../models/group_models.dart';
import '../models/settlement_models.dart';
import '../models/trip_models.dart';

/// Pure monthly aggregation calculator for member balances, post-payment
/// adjustments, solo savings, and car totals.
abstract final class MonthlyBalanceCalculator {
  static MonthlyBalanceReport compute({
    required String yearMonth,
    required List<Member> allMembers,
    required List<Trip> monthTrips,
    required List<MonthlySettlement> settlements,
    required String driverId,
  }) {
    final rawOwedByMember = <String, double>{};
    final rawSavingsByMember = <String, double>{};
    final tripCountByMember = <String, int>{};

    var rawCarSpend = 0.0;
    var rawFuelPriceSum = 0.0;
    var actualTripCount = 0;

    for (final trip in monthTrips) {
      if (trip.isNoTrip) continue;
      actualTripCount++;
      rawCarSpend += trip.totalCost;
      rawFuelPriceSum += trip.fuelPricePerL;

      final tripSharesByMember = <String, double>{};
      for (final participant in trip.participants) {
        tripSharesByMember[participant.memberId] =
            (tripSharesByMember[participant.memberId] ?? 0.0) +
                participant.shareAmount;
      }

      for (final entry in tripSharesByMember.entries) {
        final memberId = entry.key;
        final share = entry.value;
        tripCountByMember[memberId] = (tripCountByMember[memberId] ?? 0) + 1;
        rawOwedByMember[memberId] = (rawOwedByMember[memberId] ?? 0.0) + share;
        rawSavingsByMember[memberId] =
            (rawSavingsByMember[memberId] ?? 0.0) + (trip.totalCost - share);
      }
    }

    final settlementByMember = <String, MonthlySettlement>{};
    for (final settlement in settlements) {
      if (settlement.yearMonth == yearMonth) {
        settlementByMember[settlement.memberId] = settlement;
      }
    }

    final memberBalances = <MemberMonthlyBalance>[];
    for (final member in allMembers) {
      if (member.id == driverId) continue;

      final tripCount = tripCountByMember[member.id] ?? 0;
      final settlement = settlementByMember[member.id];
      final hasHistory = tripCount > 0 || settlement != null;
      if (!member.isActive && !hasHistory) continue;

      final totalOwedRaw =
          CurrencyFormat.round4(rawOwedByMember[member.id] ?? 0.0);
      final totalOwed = CurrencyFormat.round2(totalOwedRaw);
      final isPaid = settlement?.isPaid ?? false;
      final paidAmount =
          settlement != null ? CurrencyFormat.round2(settlement.paidAmount) : 0.0;
      final pendingDelta = isPaid
          ? CurrencyFormat.round2(totalOwed - paidAmount)
          : totalOwed;
      final savingsVsSolo =
          CurrencyFormat.round2(rawSavingsByMember[member.id] ?? 0.0);

      memberBalances.add(
        MemberMonthlyBalance(
          member: member,
          totalOwedRaw: totalOwedRaw,
          totalOwed: totalOwed,
          isPaid: isPaid,
          paidAmount: paidAmount,
          pendingDelta: pendingDelta,
          tripCount: tripCount,
          savingsVsSolo: savingsVsSolo,
        ),
      );
    }

    final totalTrips = actualTripCount;
    final averageFuelPrice = totalTrips == 0
        ? 0.0
        : CurrencyFormat.round3(rawFuelPriceSum / totalTrips);
    final totalCollectibleFromFriends = CurrencyFormat.round2(
      memberBalances.fold<double>(
        0.0,
        (sum, balance) =>
            sum + (balance.pendingDelta > 0 ? balance.pendingDelta : 0.0),
      ),
    );
    final paidFriendsCount =
        memberBalances.where((balance) => balance.isPaid).length;

    return MonthlyBalanceReport(
      yearMonth: yearMonth,
      memberBalances: List.unmodifiable(memberBalances),
      driverSavingsVsSolo:
          CurrencyFormat.round2(rawSavingsByMember[driverId] ?? 0.0),
      totalCarSpend: CurrencyFormat.round2(rawCarSpend),
      totalTrips: totalTrips,
      averageFuelPrice: averageFuelPrice,
      totalCollectibleFromFriends: totalCollectibleFromFriends,
      paidFriendsCount: paidFriendsCount,
      activeFriendsCount: memberBalances.length,
    );
  }
}
