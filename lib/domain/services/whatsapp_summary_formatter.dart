import '../../core/utils/currency_format.dart';
import '../models/settlement_models.dart';

/// Generates clean Spanish WhatsApp/Bizum monthly summaries from a
/// [MonthlyBalanceReport].
abstract final class WhatsappSummaryFormatter {
  static String format({
    required String groupName,
    required MonthlyBalanceReport report,
    String? driverName,
  }) {
    final monthLabel = CurrencyFormat.monthYearEs(report.yearMonth);
    final tripsLabel =
        report.totalTrips == 1 ? '1 viaje' : '${report.totalTrips} viajes';
    final avgPrice = CurrencyFormat.pricePerLiter(report.averageFuelPrice);
    final totalSpend = CurrencyFormat.euros(report.totalCarSpend);
    final resolvedDriver =
        (driverName != null && driverName.trim().isNotEmpty)
            ? driverName.trim()
            : 'Conductor';

    final buffer = StringBuffer()
      ..writeln('🚗 *$groupName* — $monthLabel')
      ..writeln('📊 $tripsLabel · Precio medio: $avgPrice')
      ..writeln('⛽ Gasto total del coche: $totalSpend');

    if (report.memberBalances.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('💶 *Desglose por persona:*');

      for (final balance in report.memberBalances) {
        if (balance.totalOwed < 0) {
          final absOwed = CurrencyFormat.euros(balance.totalOwed.abs());
          buffer.writeln(
            '• $resolvedDriver debe a ${balance.member.name} $absOwed',
          );
        } else {
          final owed = CurrencyFormat.euros(balance.totalOwed);
          final status = _formatStatus(balance);
          buffer.writeln('• ${balance.member.name}: $owed — $status');
        }
      }

      final collectible =
          CurrencyFormat.euros(report.totalCollectibleFromFriends);
      buffer
        ..writeln()
        ..write('💰 Pendiente por cobrar: $collectible');
    }

    if (report.otherDebts.isNotEmpty) {
      if (report.memberBalances.isNotEmpty) {
        buffer.writeln();
      }
      buffer
        ..writeln()
        ..writeln('🤝 *Entre amigos:*');
      for (final debt in report.otherDebts) {
        buffer.writeln(
          '• ${debt.debtor.name} → ${debt.creditor.name}: ${CurrencyFormat.euros(debt.amount)}',
        );
      }
    }

    return buffer.toString().trimRight();
  }

  static String _formatStatus(MemberMonthlyBalance balance) {
    if (!balance.isPaid) {
      return '⏳ Pendiente';
    }
    if (balance.pendingDelta == 0.0) {
      return '✅ Pagado';
    }
    final paid = CurrencyFormat.euros(balance.paidAmount);
    final adjustment = CurrencyFormat.signedEuros(balance.pendingDelta);
    return '⚠️ Pagado $paid · Ajuste $adjustment';
  }
}
