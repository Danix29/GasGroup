import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Spanish currency, fuel price, month label, and decimal rounding helpers.
abstract final class CurrencyFormat {
  static final NumberFormat _eurosFormat = NumberFormat('#,##0.00', 'es_ES');
  static final NumberFormat _pricePerLiterFormat =
      NumberFormat('#,##0.000', 'es_ES');
  static final NumberFormat _oneDecimalFormat = NumberFormat('#,##0.0', 'es_ES');
  static final NumberFormat _intFormat = NumberFormat('#,##0', 'es_ES');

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

  /// Rounds [value] to 1 decimal place (`0.1`).
  static double round1(double value) => roundToDecimals(value, 1);

  /// Rounds [value] to 2 decimal places (`0.01 €`).
  static double round2(double value) => roundToDecimals(value, 2);

  /// Rounds [value] to 3 decimal places (`0.001 €/L`).
  static double round3(double value) => roundToDecimals(value, 3);

  /// Rounds [value] to 4 decimal places (`0.0001 €`).
  static double round4(double value) => roundToDecimals(value, 4);

  /// Formats [value] with 1 Spanish decimal, e.g. `8,8`.
  static String decimal1(double value) =>
      _oneDecimalFormat.format(round1(value));

  /// Formats [value] without decimals when whole, or with 1 Spanish decimal
  /// otherwise (e.g. `24` -> `'24'`, `7.5` -> `'7,5'`).
  static String compactDecimal(double value) {
    if (!value.isFinite) return '0';
    if ((value - value.roundToDouble()).abs() < 0.005) {
      return _intFormat.format(value.round());
    }
    return _oneDecimalFormat.format(round1(value));
  }

  /// Formats [value] in Spanish liters with 2 decimals, e.g. `2,11 L`.
  static String liters(double value) {
    final normalized = round2(value);
    return '${_eurosFormat.format(normalized)} L';
  }

  /// Formats [value] in Spanish liters with an explicit sign, e.g. `+0,25 L`.
  static String signedLiters(double value) {
    final normalized = round2(value);
    if (normalized > 0) {
      return '+${_eurosFormat.format(normalized)} L';
    }
    if (normalized < 0) {
      return '-${_eurosFormat.format(normalized.abs())} L';
    }
    return '0,00 L';
  }

  /// Formats [value] as Spanish L/100 km with 1 decimal, e.g. `8,8 L/100 km`.
  static String consumptionPer100Km(double value) =>
      '${decimal1(value)} L/100 km';

  /// Formats [value] as a signed Spanish percentage, preserving `,0` when
  /// non-integer input rounds to a whole value (e.g. `4.98` -> `+5,0 %`,
  /// `10.0` -> `+10 %`).
  static String signedPercent(double value) {
    if (!value.isFinite) return '+0 %';
    if ((value - value.roundToDouble()).abs() < 0.005) {
      final roundedInt = value.round();
      if (roundedInt < 0) {
        return '-${_intFormat.format(roundedInt.abs())} %';
      }
      return '+${_intFormat.format(roundedInt)} %';
    }
    final rounded = round1(value);
    if (rounded < 0) {
      return '-${_oneDecimalFormat.format(rounded.abs())} %';
    }
    return '+${_oneDecimalFormat.format(rounded)} %';
  }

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
