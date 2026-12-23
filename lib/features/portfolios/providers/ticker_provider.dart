import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ticker_history.dart';
import '../models/ticker_search_result.dart';
import 'portfolios_provider.dart';

/// Keyed by the raw (debounced) search query — feeds
/// [TickerAutocompleteField]'s suggestions dropdown.
final tickerSearchProvider = FutureProvider.autoDispose.family<List<TickerSearchResult>, String>((ref, query) {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  return ref.watch(portfoliosApiProvider).tickerSearch(query, cancelToken: cancel);
});

typedef TickerHistoryKey = ({String ticker, String period});

/// How long an unwatched 1-month sparkline stays cached.
const sparklineTtl = Duration(minutes: 10);

/// Keyed by ticker+period — feeds both the holdings-list sparkline
/// (period: '1mo') and the holding detail sheet's price chart.
final tickerHistoryProvider = FutureProvider.autoDispose.family<TickerHistory, TickerHistoryKey>((ref, key) {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  // Sparklines (1mo) stay cached between visits, then drop, so a long session
  // neither refetches on every return nor holds stale prices.
  if (key.period == '1mo') {
    final link = ref.keepAlive();
    Timer? eviction;
    ref.onCancel(() => eviction = Timer(sparklineTtl, link.close));
    ref.onResume(() => eviction?.cancel());
    ref.onDispose(() => eviction?.cancel());
  }
  return ref.watch(portfoliosApiProvider).tickerHistory(key.ticker, period: key.period, cancelToken: cancel);
});
