import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/theme_models.dart';
import '../../core/utils/currency_format.dart';
import '../../data/services/fuel_price_service.dart';
import '../../domain/models/fuel_models.dart';
import '../../domain/models/group_models.dart';
import 'today_shared_widgets.dart';

/// Default fallback fuel price (`€/L`) used so API failures never block logging.
const double kDefaultFallbackFuelPricePerL = 1.500;

/// Resolved fuel quote combining group manual override, live MITECO fetch,
/// quick one-off trip override, and resilient fallback pricing.
class ResolvedFuelQuote {
  const ResolvedFuelQuote({
    required this.pricePerL,
    required this.sourceLabel,
    required this.isFromCache,
    required this.isManualOverride,
    required this.isFallbackEstimate,
    this.stationId,
    this.deltaVsPrevious,
  });

  final double pricePerL;
  final String sourceLabel;
  final bool isFromCache;
  final bool isManualOverride;
  final bool isFallbackEstimate;
  final String? stationId;
  final double? deltaVsPrevious;
}

/// Resolves the effective fuel price and metadata from group config, live/cached
/// station results, historical snapshots, and an optional one-off trip override.
ResolvedFuelQuote resolveFuelQuote({
  required GroupConfig? group,
  required AsyncValue<FuelFetchResult> liveFuelAsync,
  List<FuelPriceSnapshot> historySnapshots = const [],
  double? quickOverridePrice,
}) {
  if (quickOverridePrice != null) {
    return ResolvedFuelQuote(
      pricePerL: CurrencyFormat.round3(quickOverridePrice),
      sourceLabel: 'Manual (este viaje)',
      isFromCache: false,
      isManualOverride: true,
      isFallbackEstimate: false,
      stationId: group?.stationId,
    );
  }

  if (group?.manualPriceOverride != null) {
    final stationName = group!.stationName?.trim();
    final label = (stationName != null && stationName.isNotEmpty)
        ? stationName
        : 'Precio manual del grupo';
    return ResolvedFuelQuote(
      pricePerL: CurrencyFormat.round3(group.manualPriceOverride!),
      sourceLabel: label,
      isFromCache: false,
      isManualOverride: true,
      isFallbackEstimate: false,
      stationId: group.stationId,
    );
  }

  final fetchResult = liveFuelAsync.value;
  if (fetchResult != null) {
    final station = fetchResult.findStation(group?.stationId);
    if (station != null) {
      return ResolvedFuelQuote(
        pricePerL: station.price,
        sourceLabel: station.name,
        isFromCache: fetchResult.isFromCache,
        isManualOverride: false,
        isFallbackEstimate: false,
        stationId: station.stationId,
        deltaVsPrevious: _computeDeltaVsPrevious(station.price, historySnapshots),
      );
    }

    if (fetchResult.municipalityAverages.isNotEmpty) {
      final double avgPrice;
      final String label;
      if (fetchResult.municipalityAverages.length == 1) {
        final entry = fetchResult.municipalityAverages.entries.first;
        avgPrice = entry.value;
        label = 'Media ${_titleCaseMunicipality(entry.key)}';
      } else {
        avgPrice = fetchResult.overallAveragePrice ??
            (fetchResult.municipalityAverages.values
                    .reduce((a, b) => a + b) /
                fetchResult.municipalityAverages.length);
        label = 'Media municipal';
      }

      return ResolvedFuelQuote(
        pricePerL: CurrencyFormat.round3(avgPrice),
        sourceLabel: label,
        isFromCache: fetchResult.isFromCache,
        isManualOverride: false,
        isFallbackEstimate: false,
        deltaVsPrevious: _computeDeltaVsPrevious(avgPrice, historySnapshots),
      );
    }

    final overallAvg = fetchResult.overallAveragePrice;
    if (overallAvg != null) {
      return ResolvedFuelQuote(
        pricePerL: CurrencyFormat.round3(overallAvg),
        sourceLabel: 'Media estaciones',
        isFromCache: fetchResult.isFromCache,
        isManualOverride: false,
        isFallbackEstimate: false,
        deltaVsPrevious: _computeDeltaVsPrevious(overallAvg, historySnapshots),
      );
    }
  }

  final isLoading = liveFuelAsync.isLoading && !liveFuelAsync.hasError;
  return ResolvedFuelQuote(
    pricePerL: kDefaultFallbackFuelPricePerL,
    sourceLabel: isLoading ? 'Cargando gasolinera...' : 'Sin conexión MITECO',
    isFromCache: false,
    isManualOverride: false,
    isFallbackEstimate: true,
    stationId: group?.stationId,
  );
}

double? _computeDeltaVsPrevious(
  double currentPrice,
  List<FuelPriceSnapshot> historySnapshots,
) {
  if (historySnapshots.isEmpty) return null;

  final latest = historySnapshots.last.price;
  double previousPrice;
  if ((latest - currentPrice).abs() >= 0.0005) {
    previousPrice = latest;
  } else if (historySnapshots.length >= 2) {
    previousPrice = historySnapshots[historySnapshots.length - 2].price;
  } else {
    return null;
  }

  final delta = CurrencyFormat.round3(currentPrice - previousPrice);
  if (delta.abs() < 0.0005) return null;
  return delta;
}

String _titleCaseMunicipality(String raw) {
  final words = raw.trim().split(RegExp(r'\s+'));
  return words
      .map((w) {
        if (w.isEmpty) return w;
        final lower = w.toLowerCase();
        if (lower == 'de' || lower == 'del' || lower == 'la') return lower;
        return '${lower[0].toUpperCase()}${lower.substring(1)}';
      })
      .join(' ');
}

/// Interactive fuel status banner showing live station price, cache/manual
/// badges, delta vs previous snapshot, and tap-to-override for the active trip.
class FuelBanner extends ConsumerWidget {
  const FuelBanner({
    super.key,
    required this.quickPriceOverride,
    required this.onQuickPriceChanged,
  });

  final double? quickPriceOverride;
  final ValueChanged<double?> onQuickPriceChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(currentGroupProvider).value;
    final liveFuelAsync = ref.watch(liveFuelProvider);
    final fuelType = group?.fuelType ?? FuelType.gasolina95;

    final stationIdForHistory =
        liveFuelAsync.value?.findStation(group?.stationId)?.stationId ??
            group?.stationId ??
            '';

    final historyAsync = stationIdForHistory.isNotEmpty
        ? ref.watch(
            fuelHistoryProvider((
              stationId: stationIdForHistory,
              fuelType: fuelType,
              limitDays: 7,
            )),
          )
        : const AsyncData<List<FuelPriceSnapshot>>([]);

    final quote = resolveFuelQuote(
      group: group,
      liveFuelAsync: liveFuelAsync,
      historySnapshots: historyAsync.value ?? const [],
      quickOverridePrice: quickPriceOverride,
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ext = GasGroupThemeExtension.of(context);

    final isFallbackError = quote.isFallbackEstimate && liveFuelAsync.hasError;
    final accentColor = isFallbackError
        ? ext.warningDeltaColor
        : (quote.isManualOverride ? colorScheme.tertiary : colorScheme.primary);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openQuickPriceDialog(
          context,
          initialPrice: quote.pricePerL,
          hasQuickOverride: quickPriceOverride != null,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: ext.surfaceCardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isFallbackError
                  ? ext.warningDeltaColor.withValues(alpha: 0.5)
                  : ext.subtleBorderColor,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isFallbackError
                      ? Icons.cloud_off_rounded
                      : Icons.local_gas_station_rounded,
                  color: accentColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quote.sourceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          fuelType.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (quote.isFromCache)
                          _FuelMetaBadge(
                            label: 'Caché',
                            icon: Icons.offline_pin_outlined,
                            color: ext.pendingColor,
                          ),
                        if (quote.isManualOverride)
                          _FuelMetaBadge(
                            label: 'Manual',
                            icon: Icons.tune_rounded,
                            color: colorScheme.tertiary,
                          ),
                        if (isFallbackError)
                          _FuelMetaBadge(
                            label: 'Respaldo · Toca para ajustar',
                            icon: Icons.edit_outlined,
                            color: ext.warningDeltaColor,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        CurrencyFormat.pricePerLiter(quote.pricePerL),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  if (quote.deltaVsPrevious != null) ...[
                    const SizedBox(height: 3),
                    _FuelDeltaBadge(delta: quote.deltaVsPrevious!),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openQuickPriceDialog(
    BuildContext context, {
    required double initialPrice,
    required bool hasQuickOverride,
  }) async {
    final action = await showDialog<({bool reset, double? price})>(
      context: context,
      builder: (_) => _QuickFuelPriceDialog(
        initialPrice: initialPrice,
        hasQuickOverride: hasQuickOverride,
      ),
    );
    if (action == null) return;
    onQuickPriceChanged(action.reset ? null : action.price);
  }
}

class _QuickFuelPriceDialog extends StatefulWidget {
  const _QuickFuelPriceDialog({
    required this.initialPrice,
    required this.hasQuickOverride,
  });

  final double initialPrice;
  final bool hasQuickOverride;

  @override
  State<_QuickFuelPriceDialog> createState() => _QuickFuelPriceDialogState();
}

class _QuickFuelPriceDialogState extends State<_QuickFuelPriceDialog> {
  late final TextEditingController _controller;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialPrice.toStringAsFixed(3),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      scrollable: true,
      title: const Text('Precio para este viaje'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ajusta puntualmente el precio del combustible para el cálculo de hoy.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Precio (€/L)',
                suffixText: '€/L',
              ),
              validator: (raw) {
                final parsed = parseFlexibleDecimal(raw ?? '');
                if (parsed == null || parsed < 0) {
                  return 'Introduce un precio válido.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        if (widget.hasQuickOverride)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop((reset: true, price: null)),
            child: const Text('Usar automático'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final parsed = parseFlexibleDecimal(_controller.text)!;
            Navigator.of(context)
                .pop((reset: false, price: CurrencyFormat.round3(parsed)));
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

class _FuelMetaBadge extends StatelessWidget {
  const _FuelMetaBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _FuelDeltaBadge extends StatelessWidget {
  const _FuelDeltaBadge({required this.delta});

  final double delta;

  @override
  Widget build(BuildContext context) {
    final ext = GasGroupThemeExtension.of(context);
    final isUp = delta > 0;
    final color = isUp ? ext.fuelUpColor : ext.fuelDownColor;
    final arrow = isUp ? '↑' : '↓';
    final formatted = CurrencyFormat.pricePerLiter(delta.abs());

    return Text(
      '$arrow $formatted',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
    );
  }
}
