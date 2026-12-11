import 'group_models.dart';

const Object _unset = Object();

/// Persisted monthly payment record from `monthly_settlements`.
class MonthlySettlement {
  const MonthlySettlement({
    this.id = '',
    required this.groupId,
    required this.yearMonth,
    required this.memberId,
    this.isPaid = false,
    this.paidAmount = 0.0,
    this.paidAt,
  });

  final String id;
  final String groupId;
  final String yearMonth;
  final String memberId;
  final bool isPaid;
  final double paidAmount;
  final DateTime? paidAt;

  factory MonthlySettlement.fromJson(Map<String, dynamic> json) {
    return MonthlySettlement(
      id: json['id'] as String? ?? '',
      groupId: json['group_id'] as String,
      yearMonth: json['year_month'] as String,
      memberId: json['member_id'] as String,
      isPaid: json['is_paid'] as bool? ?? false,
      paidAmount: json['paid_amount'] != null
          ? _parseNum(json['paid_amount'])
          : 0.0,
      paidAt: json['paid_at'] != null
          ? DateTime.parse(json['paid_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      'group_id': groupId,
      'year_month': yearMonth,
      'member_id': memberId,
      'is_paid': isPaid,
      'paid_amount': paidAmount,
      'paid_at': paidAt?.toUtc().toIso8601String(),
    };
  }

  MonthlySettlement copyWith({
    String? id,
    String? groupId,
    String? yearMonth,
    String? memberId,
    bool? isPaid,
    double? paidAmount,
    Object? paidAt = _unset,
  }) {
    return MonthlySettlement(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      yearMonth: yearMonth ?? this.yearMonth,
      memberId: memberId ?? this.memberId,
      isPaid: isPaid ?? this.isPaid,
      paidAmount: paidAmount ?? this.paidAmount,
      paidAt:
          identical(paidAt, _unset) ? this.paidAt : paidAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MonthlySettlement &&
            other.id == id &&
            other.groupId == groupId &&
            other.yearMonth == yearMonth &&
            other.memberId == memberId &&
            other.isPaid == isPaid &&
            other.paidAmount == paidAmount &&
            other.paidAt == paidAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        groupId,
        yearMonth,
        memberId,
        isPaid,
        paidAmount,
        paidAt,
      );

  @override
  String toString() =>
      'MonthlySettlement(yearMonth: $yearMonth, memberId: $memberId, isPaid: $isPaid, paidAmount: $paidAmount)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }
}

/// Collaborative audit log row from `activity_logs`.
class ActivityLogEntry {
  const ActivityLogEntry({
    this.id = '',
    required this.groupId,
    this.tripId,
    this.actorMemberId,
    required this.action,
    required this.summary,
    this.createdAt,
  });

  final String id;
  final String groupId;
  final String? tripId;
  final String? actorMemberId;
  final String action;
  final String summary;
  final DateTime? createdAt;

  factory ActivityLogEntry.fromJson(Map<String, dynamic> json) {
    return ActivityLogEntry(
      id: json['id'] as String? ?? '',
      groupId: json['group_id'] as String,
      tripId: json['trip_id'] as String?,
      actorMemberId: json['actor_member_id'] as String?,
      action: json['action'] as String,
      summary: json['summary'] as String,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      'group_id': groupId,
      'trip_id': tripId,
      'actor_member_id': actorMemberId,
      'action': action,
      'summary': summary,
      if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    };
  }

  ActivityLogEntry copyWith({
    String? id,
    String? groupId,
    Object? tripId = _unset,
    Object? actorMemberId = _unset,
    String? action,
    String? summary,
    Object? createdAt = _unset,
  }) {
    return ActivityLogEntry(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      tripId: identical(tripId, _unset) ? this.tripId : tripId as String?,
      actorMemberId: identical(actorMemberId, _unset)
          ? this.actorMemberId
          : actorMemberId as String?,
      action: action ?? this.action,
      summary: summary ?? this.summary,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ActivityLogEntry &&
            other.id == id &&
            other.groupId == groupId &&
            other.tripId == tripId &&
            other.actorMemberId == actorMemberId &&
            other.action == action &&
            other.summary == summary &&
            other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        groupId,
        tripId,
        actorMemberId,
        action,
        summary,
        createdAt,
      );

  @override
  String toString() =>
      'ActivityLogEntry(action: $action, summary: $summary)';
}

/// Computed monthly balance and settlement state for one non-driver friend.
class MemberMonthlyBalance {
  const MemberMonthlyBalance({
    required this.member,
    required this.totalOwedRaw,
    required this.totalOwed,
    required this.isPaid,
    required this.paidAmount,
    required this.pendingDelta,
    required this.tripCount,
    required this.savingsVsSolo,
  });

  final Member member;

  /// Accumulated sum of 4-decimal trip shares before cent rounding.
  final double totalOwedRaw;

  /// Displayed and settled monthly total rounded to `0.01 €`.
  final double totalOwed;

  final bool isPaid;
  final double paidAmount;

  /// Remaining adjustment (`totalOwed - paidAmount` if paid, else `totalOwed`).
  final double pendingDelta;

  final int tripCount;
  final double savingsVsSolo;

  factory MemberMonthlyBalance.fromJson(Map<String, dynamic> json) {
    return MemberMonthlyBalance(
      member: Member.fromJson(json['member'] as Map<String, dynamic>),
      totalOwedRaw: _parseNum(json['total_owed_raw']),
      totalOwed: _parseNum(json['total_owed']),
      isPaid: json['is_paid'] as bool? ?? false,
      paidAmount: _parseNum(json['paid_amount']),
      pendingDelta: _parseNum(json['pending_delta']),
      tripCount: (json['trip_count'] as num).toInt(),
      savingsVsSolo: _parseNum(json['savings_vs_solo']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'member': member.toJson(),
      'total_owed_raw': totalOwedRaw,
      'total_owed': totalOwed,
      'is_paid': isPaid,
      'paid_amount': paidAmount,
      'pending_delta': pendingDelta,
      'trip_count': tripCount,
      'savings_vs_solo': savingsVsSolo,
    };
  }

  MemberMonthlyBalance copyWith({
    Member? member,
    double? totalOwedRaw,
    double? totalOwed,
    bool? isPaid,
    double? paidAmount,
    double? pendingDelta,
    int? tripCount,
    double? savingsVsSolo,
  }) {
    return MemberMonthlyBalance(
      member: member ?? this.member,
      totalOwedRaw: totalOwedRaw ?? this.totalOwedRaw,
      totalOwed: totalOwed ?? this.totalOwed,
      isPaid: isPaid ?? this.isPaid,
      paidAmount: paidAmount ?? this.paidAmount,
      pendingDelta: pendingDelta ?? this.pendingDelta,
      tripCount: tripCount ?? this.tripCount,
      savingsVsSolo: savingsVsSolo ?? this.savingsVsSolo,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MemberMonthlyBalance &&
            other.member == member &&
            other.totalOwedRaw == totalOwedRaw &&
            other.totalOwed == totalOwed &&
            other.isPaid == isPaid &&
            other.paidAmount == paidAmount &&
            other.pendingDelta == pendingDelta &&
            other.tripCount == tripCount &&
            other.savingsVsSolo == savingsVsSolo;
  }

  @override
  int get hashCode => Object.hash(
        member,
        totalOwedRaw,
        totalOwed,
        isPaid,
        paidAmount,
        pendingDelta,
        tripCount,
        savingsVsSolo,
      );

  @override
  String toString() =>
      'MemberMonthlyBalance(member: ${member.name}, totalOwed: $totalOwed, pendingDelta: $pendingDelta)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }
}

/// Aggregated monthly report returned by `MonthlyBalanceCalculator`.
class MonthlyBalanceReport {
  const MonthlyBalanceReport({
    required this.yearMonth,
    required this.memberBalances,
    required this.driverSavingsVsSolo,
    required this.totalCarSpend,
    required this.totalTrips,
    required this.averageFuelPrice,
    required this.totalCollectibleFromFriends,
    required this.paidFriendsCount,
    required this.activeFriendsCount,
  });

  final String yearMonth;
  final List<MemberMonthlyBalance> memberBalances;
  final double driverSavingsVsSolo;
  final double totalCarSpend;
  final int totalTrips;
  final double averageFuelPrice;
  final double totalCollectibleFromFriends;
  final int paidFriendsCount;

  /// Number of friend entries included in this month's report (`memberBalances.length`).
  final int activeFriendsCount;

  factory MonthlyBalanceReport.fromJson(Map<String, dynamic> json) {
    final balancesJson = json['member_balances'] as List<dynamic>? ?? const [];
    return MonthlyBalanceReport(
      yearMonth: json['year_month'] as String,
      memberBalances: balancesJson
          .map(
            (e) => MemberMonthlyBalance.fromJson(e as Map<String, dynamic>),
          )
          .toList(growable: false),
      driverSavingsVsSolo: _parseNum(json['driver_savings_vs_solo']),
      totalCarSpend: _parseNum(json['total_car_spend']),
      totalTrips: (json['total_trips'] as num).toInt(),
      averageFuelPrice: _parseNum(json['average_fuel_price']),
      totalCollectibleFromFriends:
          _parseNum(json['total_collectible_from_friends']),
      paidFriendsCount: (json['paid_friends_count'] as num).toInt(),
      activeFriendsCount: (json['active_friends_count'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'year_month': yearMonth,
      'member_balances': memberBalances.map((b) => b.toJson()).toList(),
      'driver_savings_vs_solo': driverSavingsVsSolo,
      'total_car_spend': totalCarSpend,
      'total_trips': totalTrips,
      'average_fuel_price': averageFuelPrice,
      'total_collectible_from_friends': totalCollectibleFromFriends,
      'paid_friends_count': paidFriendsCount,
      'active_friends_count': activeFriendsCount,
    };
  }

  MonthlyBalanceReport copyWith({
    String? yearMonth,
    List<MemberMonthlyBalance>? memberBalances,
    double? driverSavingsVsSolo,
    double? totalCarSpend,
    int? totalTrips,
    double? averageFuelPrice,
    double? totalCollectibleFromFriends,
    int? paidFriendsCount,
    int? activeFriendsCount,
  }) {
    return MonthlyBalanceReport(
      yearMonth: yearMonth ?? this.yearMonth,
      memberBalances: memberBalances ?? this.memberBalances,
      driverSavingsVsSolo: driverSavingsVsSolo ?? this.driverSavingsVsSolo,
      totalCarSpend: totalCarSpend ?? this.totalCarSpend,
      totalTrips: totalTrips ?? this.totalTrips,
      averageFuelPrice: averageFuelPrice ?? this.averageFuelPrice,
      totalCollectibleFromFriends:
          totalCollectibleFromFriends ?? this.totalCollectibleFromFriends,
      paidFriendsCount: paidFriendsCount ?? this.paidFriendsCount,
      activeFriendsCount: activeFriendsCount ?? this.activeFriendsCount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MonthlyBalanceReport &&
            other.yearMonth == yearMonth &&
            _listEquals(other.memberBalances, memberBalances) &&
            other.driverSavingsVsSolo == driverSavingsVsSolo &&
            other.totalCarSpend == totalCarSpend &&
            other.totalTrips == totalTrips &&
            other.averageFuelPrice == averageFuelPrice &&
            other.totalCollectibleFromFriends == totalCollectibleFromFriends &&
            other.paidFriendsCount == paidFriendsCount &&
            other.activeFriendsCount == activeFriendsCount;
  }

  @override
  int get hashCode => Object.hash(
        yearMonth,
        Object.hashAll(memberBalances),
        driverSavingsVsSolo,
        totalCarSpend,
        totalTrips,
        averageFuelPrice,
        totalCollectibleFromFriends,
        paidFriendsCount,
        activeFriendsCount,
      );

  @override
  String toString() =>
      'MonthlyBalanceReport(yearMonth: $yearMonth, totalTrips: $totalTrips, totalCarSpend: $totalCarSpend)';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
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
