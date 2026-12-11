/// Supported Spanish MITECO fuel types persisted in `groups.fuel_type`
/// and `fuel_price_history.fuel_type`.
enum FuelType {
  gasolina95('gasolina95', 'Gasolina 95 E5'),
  gasolina98('gasolina98', 'Gasolina 98 E5'),
  gasoleoA('gasoleoA', 'Gasóleo A'),
  gasoleoPremium('gasoleoPremium', 'Gasóleo Premium'),
  glp('glp', 'GLP');

  const FuelType(this.dbValue, this.label);

  /// Database and Edge Function identifier string.
  final String dbValue;

  /// Human-readable Spanish label.
  final String label;

  /// Resolves a [FuelType] from its database / API [value].
  static FuelType fromDbValue(String value) {
    for (final item in values) {
      if (item.dbValue == value) return item;
    }
    throw ArgumentError.value(value, 'value', 'Unknown FuelType');
  }
}

/// Normalized fuel station DTO returned by the `fuel-prices` Edge Function.
class FuelStation {
  const FuelStation({
    required this.stationId,
    required this.name,
    required this.address,
    required this.municipality,
    required this.price,
    required this.schedule,
  });

  final String stationId;
  final String name;
  final String address;
  final String municipality;
  final double price;
  final String schedule;

  /// Parses the Edge Function camelCase DTO (`stationId`, `name`, `address`,
  /// `municipality`, `price`, `schedule`).
  factory FuelStation.fromJson(Map<String, dynamic> json) {
    return FuelStation(
      stationId: json['stationId'] as String,
      name: json['name'] as String? ?? '',
      address: json['address'] as String? ?? '',
      municipality: json['municipality'] as String? ?? '',
      price: (json['price'] as num).toDouble(),
      schedule: json['schedule'] as String? ?? '',
    );
  }

  /// Serializes to the Edge Function camelCase DTO JSON format.
  Map<String, dynamic> toJson() {
    return {
      'stationId': stationId,
      'name': name,
      'address': address,
      'municipality': municipality,
      'price': price,
      'schedule': schedule,
    };
  }

  FuelStation copyWith({
    String? stationId,
    String? name,
    String? address,
    String? municipality,
    double? price,
    String? schedule,
  }) {
    return FuelStation(
      stationId: stationId ?? this.stationId,
      name: name ?? this.name,
      address: address ?? this.address,
      municipality: municipality ?? this.municipality,
      price: price ?? this.price,
      schedule: schedule ?? this.schedule,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FuelStation &&
            other.stationId == stationId &&
            other.name == name &&
            other.address == address &&
            other.municipality == municipality &&
            other.price == price &&
            other.schedule == schedule;
  }

  @override
  int get hashCode => Object.hash(
        stationId,
        name,
        address,
        municipality,
        price,
        schedule,
      );

  @override
  String toString() =>
      'FuelStation(stationId: $stationId, name: $name, price: $price)';
}

/// Daily historical price snapshot row from `fuel_price_history`.
class FuelPriceSnapshot {
  const FuelPriceSnapshot({
    required this.stationId,
    required this.fuelType,
    required this.price,
    required this.recordedDate,
  });

  final String stationId;
  final FuelType fuelType;
  final double price;
  final DateTime recordedDate;

  factory FuelPriceSnapshot.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.parse(json['recorded_date'] as String);
    return FuelPriceSnapshot(
      stationId: json['station_id'] as String,
      fuelType: FuelType.fromDbValue(json['fuel_type'] as String),
      price: _parseNum(json['price']),
      recordedDate: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'station_id': stationId,
      'fuel_type': fuelType.dbValue,
      'price': price,
      'recorded_date': _formatIsoDate(recordedDate),
    };
  }

  FuelPriceSnapshot copyWith({
    String? stationId,
    FuelType? fuelType,
    double? price,
    DateTime? recordedDate,
  }) {
    return FuelPriceSnapshot(
      stationId: stationId ?? this.stationId,
      fuelType: fuelType ?? this.fuelType,
      price: price ?? this.price,
      recordedDate: recordedDate ?? this.recordedDate,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FuelPriceSnapshot &&
            other.stationId == stationId &&
            other.fuelType == fuelType &&
            other.price == price &&
            other.recordedDate == recordedDate;
  }

  @override
  int get hashCode => Object.hash(stationId, fuelType, price, recordedDate);

  @override
  String toString() =>
      'FuelPriceSnapshot(stationId: $stationId, fuelType: ${fuelType.dbValue}, price: $price, recordedDate: ${_formatIsoDate(recordedDate)})';

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.parse(value.toString());
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
