import 'package:decimal/decimal.dart';

class PricePoint {
  const PricePoint({required this.date, required this.close});

  final DateTime date;
  final Decimal close;

  factory PricePoint.fromJson(Map<String, dynamic> json) => PricePoint(
        date: DateTime.parse(json['price_date'] as String),
        close: Decimal.parse(json['close'].toString()),
      );
}

/// Mirrors `GET /portfolios/ticker-history`'s response — feeds both the
/// holdings-list sparkline and the holding detail sheet's price chart.
class TickerHistory {
  const TickerHistory({
    required this.ticker,
    required this.name,
    required this.currency,
    required this.data,
    this.asOf,
    this.isStale = false,
  });

  final String ticker;
  final String name;
  final String currency;
  final List<PricePoint> data;

  /// When the cached price was last refreshed; null if the backend omits it.
  final DateTime? asOf;

  /// True when the cached price is older than the backend's freshness window.
  final bool isStale;

  factory TickerHistory.fromJson(Map<String, dynamic> json) => TickerHistory(
        ticker: json['ticker'] as String,
        name: json['name'] as String,
        currency: json['currency'] as String,
        asOf: DateTime.tryParse(json['as_of'] as String? ?? ''),
        isStale: json['is_stale'] == true,
        // The trading day still in progress has no close yet, so the backend
        // sends it with close: null — skip it rather than let Decimal.parse
        // throw on "null".
        data: (json['data'] as List)
            .cast<Map<String, dynamic>>()
            .where((e) => e['close'] != null)
            .map(PricePoint.fromJson)
            .toList(),
      );
}

/// One ticker's slot in a `GET /portfolios/ticker-history/batch` response:
/// exactly one of [history] or [error] is set.
class TickerHistoryBatchItem {
  const TickerHistoryBatchItem({required this.ticker, this.history, this.error});

  final String ticker;
  final TickerHistory? history;
  final String? error;

  factory TickerHistoryBatchItem.fromJson(Map<String, dynamic> json) {
    final error = json['error'] as String?;
    return TickerHistoryBatchItem(
      ticker: json['ticker'] as String,
      history: error == null ? TickerHistory.fromJson(json) : null,
      error: error,
    );
  }
}
