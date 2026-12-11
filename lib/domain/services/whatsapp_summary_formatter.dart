import '../../core/utils/currency_format.dart';
import '../models/settlement_models.dart';

/// Generates clean Spanish WhatsApp/Bizum monthly summaries from a
/// [MonthlyBalanceReport].
abstract final class WhatsappSummaryFormatter {
  static String format({
    required String groupName,
    required MonthlyBalanceReport report,
  }) {
    final monthLabel = CurrencyFormat.monthYearEs(report.yearMonth);
    final tripsLabel =
        report.totalTrips == 1 ? '1 viaje' : '${report.totalTrips} viajes';
    final avgPrice = CurrencyFormat.pricePerLiter(report.averageFuelPrice);
    final totalSpend = CurrencyFormat.euros(report.totalCarSpend);

    final buffer = StringBuffer()
      ..writeln('🚗 *$groupName* — $monthLabel')
      ..writeln('📊 $tripsLabel · Precio medio: $avgPrice')
      ..writeln('⛽ Gasto total del coche: $totalSpend');

    if (report.memberBalances.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('💶 *Desglose por persona:*');

      for (final balance in report.memberBalances) {
        final owed = CurrencyFormat.euros(balance.totalOwed);
        final status = _formatStatus(balance);
        buffer.writeln('• ${balance.member.name}: $owed — $status');
      }

      final collectible =
          CurrencyFormat.euros(report.totalCollectibleFromFriends);
      buffer
        ..writeln()
        ..write('💰 Pendiente por cobrar: $collectible');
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
