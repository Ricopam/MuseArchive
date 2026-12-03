import 'package:flutter/foundation.dart';

/// 이름으로 찾기의 출처. 화면의 묶음 순서도 이 순서로 고정한다(결과가 오는 순서로 밀리지 않게).
enum AlbumSearchSource {
  discogs('Discogs'),
  vocadb('VocaDB'),
  musicBrainz('MusicBrainz');

  const AlbumSearchSource(this.label);
  final String label;
}

enum SourceStatus { idle, loading, done, failed, needsToken }

/// 출처 하나의 검색 상태
@immutable
class SourceSearchState {
  const SourceSearchState._(
    this.status,
    this.results,
    this.message, {
    this.isTokenRejected = false,
  });

  const SourceSearchState.idle() : this._(SourceStatus.idle, const [], null);
  const SourceSearchState.loading()
    : this._(SourceStatus.loading, const [], null);
  const SourceSearchState.done(List<Map<String, dynamic>> results)
    : this._(SourceStatus.done, results, null);
  const SourceSearchState.failed(String message)
    : this._(SourceStatus.failed, const [], message);
  const SourceSearchState.needsToken()
    : this._(SourceStatus.needsToken, const [], null);

  /// 넣어 둔 토큰을 서비스가 거절했다(다시 시도로는 풀리지 않는다)
  const SourceSearchState.tokenRejected()
    : this._(SourceStatus.needsToken, const [], null, isTokenRejected: true);

  final SourceStatus status;
  final List<Map<String, dynamic>> results;

  /// 실패 이유(실패일 때만)
  final String? message;

  /// 토큰 필요 상태 가운데 '없음'이 아니라 '거절됨'인지
  final bool isTokenRejected;
}

typedef AlbumSearcher = Future<List<Map<String, dynamic>>> Function(String);

/// 이름으로 찾기 시트의 상태: 세 출처를 동시에 찾고, 출처마다 결과·실패·토큰 필요를 따로 둔다.
/// 범위(scope)는 보이는 묶음만 고르고 다시 찾지 않는다(개수는 늘 세 출처 기준).
class AlbumNameSearchViewModel extends ChangeNotifier {
  AlbumNameSearchViewModel({
    required Map<AlbumSearchSource, AlbumSearcher> searchers,
    required Future<bool> Function() hasDiscogsToken,
    required String Function(Object error) describeError,
    bool Function(Object error)? isTokenError,
  }) : _searchers = searchers,
       _hasDiscogsToken = hasDiscogsToken,
       _describeError = describeError,
       _isTokenError = isTokenError ?? ((_) => false);

  final Map<AlbumSearchSource, AlbumSearcher> _searchers;
  final Future<bool> Function() _hasDiscogsToken;
  final String Function(Object error) _describeError;
  final bool Function(Object error) _isTokenError;

  final Map<AlbumSearchSource, SourceSearchState> _states = {
    for (final s in AlbumSearchSource.values) s: const SourceSearchState.idle(),
  };

  /// 검색마다 늘어나는 번호: 늦게 온 이전 검색 결과가 새 결과를 덮지 않게 한다
  int _generation = 0;
  bool _disposed = false;

  String _query = '';
  String get query => _query;

  AlbumSearchSource? _scope;

  /// null이면 전체
  AlbumSearchSource? get scope => _scope;

  SourceSearchState stateOf(AlbumSearchSource source) => _states[source]!;

  /// 끝난 출처의 결과 수(아직 찾는 중·실패·토큰 필요면 null)
  int? countOf(AlbumSearchSource source) {
    final state = _states[source]!;
    return state.status == SourceStatus.done ? state.results.length : null;
  }

  /// 끝난 출처만 더한 전체 결과 수(끝난 출처가 없으면 null)
  int? get totalCount {
    final counts = AlbumSearchSource.values.map(countOf).whereType<int>();
    return counts.isEmpty ? null : counts.fold<int>(0, (a, b) => a + b);
  }

  bool get isSearching =>
      _states.values.any((s) => s.status == SourceStatus.loading);

  List<AlbumSearchSource> get visibleSources =>
      _scope == null ? AlbumSearchSource.values : [_scope!];

  void selectScope(AlbumSearchSource? scope) {
    if (_scope == scope) return;
    _scope = scope;
    _notify();
  }

  /// 세 출처를 동시에 찾는다. 빈 검색어는 찾지 않는다.
  Future<void> search(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;
    _query = query;
    final generation = ++_generation;
    await Future.wait(
      AlbumSearchSource.values.map((s) => _run(s, query, generation)),
    );
  }

  /// 검색어와 결과를 비운다. 늦게 오는 진행 중 검색 결과는 버린다
  void clear() {
    _generation++;
    _query = '';
    for (final s in AlbumSearchSource.values) {
      _states[s] = const SourceSearchState.idle();
    }
    _notify();
  }

  /// 실패한(또는 토큰을 넣은) 출처 하나만 다시 찾는다
  Future<void> retry(AlbumSearchSource source) {
    if (_query.isEmpty) return Future.value();
    return _run(source, _query, _generation);
  }

  Future<void> _run(
    AlbumSearchSource source,
    String query,
    int generation,
  ) async {
    _set(source, const SourceSearchState.loading(), generation);
    try {
      if (source == AlbumSearchSource.discogs && !await _hasDiscogsToken()) {
        _set(source, const SourceSearchState.needsToken(), generation);
        return;
      }
      final results = await _searchers[source]!(query);
      _set(source, SourceSearchState.done(results), generation);
    } catch (e) {
      debugPrint('${source.label} 이름 검색 실패: $e');
      _set(
        source,
        _isTokenError(e)
            ? const SourceSearchState.tokenRejected()
            : SourceSearchState.failed(_describeError(e)),
        generation,
      );
    }
  }

  void _set(AlbumSearchSource source, SourceSearchState state, int generation) {
    if (generation != _generation) return;
    _states[source] = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
