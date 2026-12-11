import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Spanish currency, fuel price, month label, and decimal rounding helpers.
abstract final class CurrencyFormat {
  static final NumberFormat _eurosFormat = NumberFormat('#,##0.00', 'es_ES');
  static final NumberFormat _pricePerLiterFormat =
      NumberFormat('#,##0.000', 'es_ES');

  static const List<String> _spanishMonths = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  static final RegExp _yearMonthRegex = RegExp(r'^(\d{4})-(\d{2})$');

  /// Rounds [value] to [decimals] decimal places and normalizes `-0.0` to `0.0`.
  static double roundToDecimals(double value, int decimals) {
    if (!value.isFinite) return 0.0;
    final factor = math.pow(10, decimals).toDouble();
    final scaled = value * factor;
    final nudged = scaled == 0.0
        ? 0.0
        : (scaled >= 0 ? scaled + 1e-9 : scaled - 1e-9);
    final rounded = nudged.round() / factor;
    return rounded == 0 ? 0.0 : rounded;
  }

  /// Rounds [value] to 2 decimal places (`0.01 €`).
  static double round2(double value) => roundToDecimals(value, 2);

  /// Rounds [value] to 3 decimal places (`0.001 €/L`).
  static double round3(double value) => roundToDecimals(value, 3);

  /// Rounds [value] to 4 decimal places (`0.0001 €`).
  static double round4(double value) => roundToDecimals(value, 4);

  /// Formats [value] in Spanish euros, e.g. `12,40 €`.
  static String euros(double value) {
    final normalized = round2(value);
    return '${_eurosFormat.format(normalized)} €';
  }

  /// Formats [value] with an explicit `+`/`-` sign when non-zero, e.g. `+1,20 €`.
  static String signedEuros(double value) {
    final normalized = round2(value);
    if (normalized > 0) {
      return '+${_eurosFormat.format(normalized)} €';
    }
    if (normalized < 0) {
      return '-${_eurosFormat.format(normalized.abs())} €';
    }
    return '0,00 €';
  }

  /// Formats [value] in Spanish €/L with 3 decimals, e.g. `1,489 €/L`.
  static String pricePerLiter(double value) {
    final normalized = round3(value);
    return '${_pricePerLiterFormat.format(normalized)} €/L';
  }

  /// Formats a `YYYY-MM` string to capitalized Spanish month and year,
  /// e.g. `'2026-12'` -> `'Diciembre 2026'`.
  static String monthYearEs(String yearMonth) {
    final (year, month) = _parseYearMonth(yearMonth);
    return '${_spanishMonths[month - 1]} $year';
  }

  /// Returns only the capitalized Spanish month name for `YYYY-MM`,
  /// e.g. `'2026-12'` -> `'Diciembre'`.
  static String monthNameEs(String yearMonth) {
    final (_, month) = _parseYearMonth(yearMonth);
    return _spanishMonths[month - 1];
  }

  static (int year, int month) _parseYearMonth(String yearMonth) {
    final match = _yearMonthRegex.firstMatch(yearMonth.trim());
    if (match == null) {
      throw FormatException('Invalid yearMonth format: $yearMonth');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    if (month < 1 || month > 12) {
      throw FormatException('Invalid month in yearMonth: $yearMonth');
    }
    return (year, month);
  }
}
