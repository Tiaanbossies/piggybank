import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../data/portfolios_api.dart';
import '../models/comparison_entry.dart';
import '../models/ticker_history.dart';
import '../models/ticker_lookup.dart';
import 'portfolios_provider.dart';

/// Holds the list of instruments currently being compared, plus the active
/// period and display mode. Mutable multi-item client state (add/remove/
/// period-change), unlike this feature's other `FutureProvider`s — follows
/// the same `StateNotifier` pattern as `AuthController`.
class ComparisonState {
  const ComparisonState({this.entries = const [], this.period = ComparisonPeriod.oneYear, this.percentMode = true});

  final List<ComparisonEntry> entries;
  final ComparisonPeriod period;
  final bool percentMode;

  ComparisonState copyWith({List<ComparisonEntry>? entries, ComparisonPeriod? period, bool? percentMode}) =>
      ComparisonState(
        entries: entries ?? this.entries,
        period: period ?? this.period,
        percentMode: percentMode ?? this.percentMode,
      );
}

class ComparisonController extends StateNotifier<ComparisonState> {
  ComparisonController(this._ref) : super(const ComparisonState());

  final Ref _ref;
  final _addTokens = <String, CancelToken>{};
  CancelToken? _periodToken;

  Future<void> addTicker(String rawTicker) async {
    final ticker = rawTicker.trim().toUpperCase();
    if (ticker.isEmpty) return;
    if (state.entries.length >= maxComparisonEntries) return;
    if (state.entries.any((e) => e.ticker == ticker)) return;

    final id = '$ticker-${DateTime.now().microsecondsSinceEpoch}';
    final provisional = ComparisonEntry(id: id, ticker: ticker, name: ticker, currency: 'ZAR', loading: true);
    state = state.copyWith(entries: [...state.entries, provisional]);

    final api = _ref.read(portfoliosApiProvider);
    final cancel = _addTokens[id] = CancelToken();
    try {
      // Lookup runs alongside history and is non-fatal: a missing factsheet must not block the chart.
      final (history, lookup) = await (
        api.tickerHistory(ticker, period: state.period.apiValue, cancelToken: cancel),
        _lookupOrNull(api, ticker, cancel),
      ).wait;
      _updateEntry(
        id,
        (e) => e.copyWith(name: history.name, currency: history.currency, data: history.data, loading: false, lookup: lookup),
      );
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) return;
      _updateEntry(
        id,
        (entry) => entry.copyWith(loading: false, error: e is ApiError ? e.message : 'Failed to fetch history'),
      );
    } finally {
      _addTokens.remove(id);
    }
  }

  Future<TickerLookup?> _lookupOrNull(PortfoliosApi api, String ticker, CancelToken cancel) async {
    try {
      return await api.tickerLookup(ticker, cancelToken: cancel);
    } catch (_) {
      return null;
    }
  }

  void removeTicker(String id) {
    _addTokens.remove(id)?.cancel();
    state = state.copyWith(entries: state.entries.where((e) => e.id != id).toList());
  }

  /// Re-fetches every entry in one batch request for the newly selected period.
  /// A switch that lands while an earlier one is in flight cancels the earlier one.
  Future<void> setPeriod(ComparisonPeriod period) async {
    if (period == state.period) return;
    state = state.copyWith(period: period, entries: [for (final e in state.entries) e.copyWith(loading: true)]);
    if (state.entries.isEmpty) return;

    _periodToken?.cancel();
    final cancel = _periodToken = CancelToken();
    final api = _ref.read(portfoliosApiProvider);
    try {
      final items = await api.tickerHistoryBatch(
        [for (final e in state.entries) e.ticker],
        period: period.apiValue,
        cancelToken: cancel,
      );
      if (cancel.isCancelled) return;
      final byTicker = {for (final item in items) item.ticker: item};
      state = state.copyWith(entries: [for (final e in state.entries) _applyBatchItem(e, byTicker[e.ticker])]);
    } catch (err) {
      if (err is DioException && CancelToken.isCancel(err)) return;
      final message = err is ApiError ? err.message : 'Failed to fetch history';
      state = state.copyWith(entries: [for (final e in state.entries) e.copyWith(loading: false, error: message)]);
    }
  }

  void setPercentMode(bool percent) {
    state = state.copyWith(percentMode: percent);
  }

  ComparisonEntry _applyBatchItem(ComparisonEntry entry, TickerHistoryBatchItem? item) {
    if (item == null) return entry.copyWith(loading: false);
    final history = item.history;
    if (history == null) return entry.copyWith(loading: false, error: item.error);
    return entry.copyWith(data: history.data, loading: false);
  }

  void _updateEntry(String id, ComparisonEntry Function(ComparisonEntry) update) {
    state = state.copyWith(
      entries: [for (final e in state.entries) if (e.id == id) update(e) else e],
    );
  }

  @override
  void dispose() {
    for (final token in _addTokens.values) {
      token.cancel();
    }
    _periodToken?.cancel();
    super.dispose();
  }
}

final comparisonControllerProvider = StateNotifierProvider.autoDispose<ComparisonController, ComparisonState>((ref) {
  return ComparisonController(ref);
});
