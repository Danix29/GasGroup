import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../data/services/fuel_price_service.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';

/// Result returned when closing [StationSearchSheet].
class StationSearchSelection {
  const StationSearchSelection.average()
      : clearStation = true,
        station = null;

  const StationSearchSelection.station(FuelStation this.station)
      : clearStation = false;

  final bool clearStation;
  final FuelStation? station;
}

/// Opens the live MITECO fuel station search bottom sheet.
Future<StationSearchSelection?> showStationSearchSheet(
  BuildContext context, {
  required GroupConfig group,
}) {
  return showModalBottomSheet<StationSearchSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => StationSearchSheet(group: group),
  );
}

String _normalizeSearchText(String input) {
  const accents = {
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
  };

  final lower = input.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  final buffer = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    buffer.write(accents[ch] ?? ch);
  }
  return buffer.toString();
}

/// Interactive bottom sheet to search and select a Madrid fuel station
/// (defaulting to Torrejón de Ardoz & Alcalá de Henares, with full-province toggle).
class StationSearchSheet extends ConsumerStatefulWidget {
  const StationSearchSheet({
    super.key,
    required this.group,
  });

  static const List<String> defaultMunicipalities = [
    'TORREJÓN DE ARDOZ',
    'ALCALÁ DE HENARES',
  ];

  static const List<String> allMadridMunicipalities = ['ALL'];

  final GroupConfig group;

  @override
  ConsumerState<StationSearchSheet> createState() => _StationSearchSheetState();
}

class _StationSearchSheetState extends ConsumerState<StationSearchSheet> {
  static const Set<String> _corridorMunicipalityKeys = {
    'torrejon de ardoz',
    'alcala de henares',
  };

  final TextEditingController _searchController = TextEditingController();
  bool _includeAllMadrid = false;
  String _query = '';
  double? _corridorAveragePrice;
  late Future<FuelFetchResult> _fetchFuture;

  @override
  void initState() {
    super.initState();
    _fetchFuture = _loadStations();
  }

  @override
  void didUpdateWidget(covariant StationSearchSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.fuelType != widget.group.fuelType) {
      _corridorAveragePrice = null;
      _fetchFuture = _loadStations();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  double? _extractCorridorAverage(FuelFetchResult result) {
    final corridorStations = result.stations.where((station) {
      return _corridorMunicipalityKeys.contains(
        _normalizeSearchText(station.municipality),
      );
    }).toList(growable: false);

    if (corridorStations.isNotEmpty) {
      final sum = corridorStations.fold<double>(0.0, (acc, s) => acc + s.price);
      return sum / corridorStations.length;
    }

    final matchingAverages = <double>[];
    for (final entry in result.municipalityAverages.entries) {
      if (_corridorMunicipalityKeys.contains(_normalizeSearchText(entry.key))) {
        matchingAverages.add(entry.value);
      }
    }
    if (matchingAverages.isNotEmpty) {
      final sum = matchingAverages.fold<double>(0.0, (acc, v) => acc + v);
      return sum / matchingAverages.length;
    }

    return null;
  }

  Future<FuelFetchResult> _loadStations() async {
    final isAllMadrid = _includeAllMadrid;
    final result = await ref.read(fuelPriceServiceProvider).fetchMadridStations(
          fuelType: widget.group.fuelType,
          municipalities: isAllMadrid
              ? StationSearchSheet.allMadridMunicipalities
              : StationSearchSheet.defaultMunicipalities,
          selectedStationId: widget.group.stationId,
        );
    if (!isAllMadrid && mounted) {
      final corridorAverage =
          _extractCorridorAverage(result) ?? result.overallAveragePrice;
      if (corridorAverage != null && corridorAverage != _corridorAveragePrice) {
        setState(() => _corridorAveragePrice = corridorAverage);
      }
    }
    return result;
  }

  void _reload({bool? includeAllMadrid}) {
    setState(() {
      if (includeAllMadrid != null) {
        _includeAllMadrid = includeAllMadrid;
      }
      _fetchFuture = _loadStations();
    });
  }

  List<FuelStation> _filterAndSort(List<FuelStation> stations) {
    final normalizedQuery = _normalizeSearchText(_query);
    final filtered = normalizedQuery.isEmpty
        ? List<FuelStation>.from(stations)
        : stations.where((station) {
            final name = _normalizeSearchText(station.name);
            final address = _normalizeSearchText(station.address);
            final municipality = _normalizeSearchText(station.municipality);
            return name.contains(normalizedQuery) ||
                address.contains(normalizedQuery) ||
                municipality.contains(normalizedQuery);
          }).toList(growable: false);

    filtered.sort(
      (a, b) => a.price.compareTo(b.price) != 0
          ? a.price.compareTo(b.price)
          : a.name.compareTo(b.name),
    );
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final isUsingAverage =
        widget.group.stationId == null || widget.group.stationId!.isEmpty;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: maxHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Elegir gasolinera',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          widget.group.fuelType.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('station_search_field'),
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Buscar por rótulo, dirección o municipio',
                  hintText: 'Ej. Plenoil, Repsol, Alcalá...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear_rounded),
                        )
                      : null,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _reload(includeAllMadrid: !_includeAllMadrid),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.map_outlined,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Toda la provincia de Madrid',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Switch(
                        key: const ValueKey('all_madrid_toggle'),
                        value: _includeAllMadrid,
                        onChanged: (next) => _reload(includeAllMadrid: next),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FutureBuilder<FuelFetchResult>(
                future: _fetchFuture,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  final avgPrice = _corridorAveragePrice ??
                      (data == null
                          ? null
                          : (_includeAllMadrid
                              ? _extractCorridorAverage(data)
                              : (data.overallAveragePrice ??
                                  _extractCorridorAverage(data))));
                  return _AverageStationTile(
                    selected: isUsingAverage,
                    averagePrice: avgPrice,
                    onTap: () => Navigator.of(context)
                        .pop(const StationSearchSelection.average()),
                  );
                },
              ),
              const SizedBox(height: 10),
              Expanded(
                child: FutureBuilder<FuelFetchResult>(
                  future: _fetchFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text('Consultando precios en MITECO...'),
                          ],
                        ),
                      );
                    }

                    if (snapshot.hasError) {
                      return _OfflineStationsError(
                        ext: ext,
                        onRetry: () => _reload(),
                      );
                    }

                    final result = snapshot.data;
                    if (result == null) {
                      return _OfflineStationsError(
                        ext: ext,
                        onRetry: () => _reload(),
                      );
                    }

                    final filtered = _filterAndSort(result.stations);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${filtered.length} gasolineras · ordenadas por €/L',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            if (result.isFromCache)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      ext.pendingColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Caché local',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: ext.pendingColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: filtered.isEmpty
                              ? Center(
                                  child: Text(
                                    _query.trim().isEmpty
                                        ? 'No hay gasolineras disponibles para este combustible.'
                                        : 'Sin resultados para "$_query".',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (context, index) {
                                    final station = filtered[index];
                                    final isSelected = station.stationId ==
                                        widget.group.stationId;
                                    return _StationResultTile(
                                      station: station,
                                      selected: isSelected,
                                      onTap: () => Navigator.of(context).pop(
                                        StationSearchSelection.station(station),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AverageStationTile extends StatelessWidget {
  const _AverageStationTile({
    required this.selected,
    required this.averagePrice,
    required this.onTap,
  });

  final bool selected;
  final double? averagePrice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('station_average_option'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : ext.surfaceCardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? colorScheme.primary : ext.subtleBorderColor,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.auto_graph_rounded,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Media automática (Torrejón/Alcalá)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Usa la media actualizada de las estaciones del trayecto',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (averagePrice != null) ...[
                const SizedBox(width: 8),
                Text(
                  CurrencyFormat.pricePerLiter(averagePrice!),
                  key: const ValueKey('station_average_price'),
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StationResultTile extends StatelessWidget {
  const _StationResultTile({
    required this.station,
    required this.selected,
    required this.onTap,
  });

  final FuelStation station;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final subtitleParts = <String>[
      if (station.municipality.isNotEmpty) station.municipality,
      if (station.address.isNotEmpty) station.address,
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.4)
                : ext.surfaceCardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? colorScheme.primary : ext.subtleBorderColor,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      station.name.isNotEmpty
                          ? station.name
                          : 'Estación ${station.stationId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (station.schedule.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        station.schedule,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormat.pricePerLiter(station.price),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineStationsError extends StatelessWidget {
  const _OfflineStationsError({
    required this.ext,
    required this.onRetry,
  });

  final GasGroupThemeExtension ext;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ext.warningDeltaColor.withValues(alpha: 0.45)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 32,
              color: ext.warningDeltaColor,
            ),
            const SizedBox(height: 10),
            Text(
              'Sin acceso a gasolineras en vivo',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'No se pudieron descargar los precios de MITECO y no hay caché local. Puedes usar la media automática o fijar un precio manual.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
