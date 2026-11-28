import 'package:flutter/foundation.dart';

import '../domain/artist_catalog.dart';
import '../domain/song_identity.dart';
import '../services/i_album_repository.dart';
import 'album_links_viewmodel.dart';
import 'home_viewmodel.dart';
import 'song_decisions_viewmodel.dart';

/// 아티스트 목록 정렬
enum ArtistSort {
  albumCount('앨범 많은 순'),
  name('이름순');

  const ArtistSort(this.label);
  final String label;
}

/// 아티스트 요약(PRD 4.11): 카테고리 아티스트 묶음·아티스트 목록·아티스트 상세가 함께 쓴다.
/// 앨범·같은 곡 결정·같은 앨범 묶음이 바뀌면 다음에 읽을 때 다시 계산한다.
class ArtistsViewModel extends ChangeNotifier {
  ArtistsViewModel(this._repository, this._home, this._decisions, this._links) {
    _home.addListener(_onHomeChanged);
    for (final source in [_decisions, _links]) {
      source.addListener(invalidate);
    }
  }

  final IAlbumRepository _repository;
  final HomeViewModel _home;
  final SongDecisionsViewModel _decisions;
  final AlbumLinksViewModel _links;

  List<ArtistSummary>? _summaries;

  /// 마지막으로 요약한 앨범 목록(홈의 검색어·보기 모드처럼 앨범과 무관한 알림은 건너뛴다)
  List<Object>? _summarizedAlbums;

  void _onHomeChanged() {
    if (identical(_home.allAlbums, _summarizedAlbums)) return;
    invalidate();
  }

  String _query = '';
  ArtistSort _sort = ArtistSort.albumCount;

  String get query => _query;
  ArtistSort get sort => _sort;

  /// 모든 아티스트(앨범 많은 순)
  List<ArtistSummary> get all => _summaries ??= _summarize();

  List<ArtistSummary> _summarize() {
    _summarizedAlbums = _home.allAlbums;
    return summarizeArtists(
      _home.allAlbums,
      groupSongs(
        _home.allAlbums,
        decisions: _decisions.decisions,
        albumGroupOf: _links.linkIdOf,
      ),
      records: _repository.getAllArtists(),
    );
  }

  /// 검색(이름·별명)과 정렬을 적용한 목록
  List<ArtistSummary> get visible {
    final list = all.where((a) => a.matches(_query)).toList();
    if (_sort == ArtistSort.name) list.sort(byName);
    return list;
  }

  /// 이름(또는 표기만 다른 이름)으로 찾는다
  ArtistSummary? find(String name) {
    final key = artistKey(name);
    return all.where((a) => a.key == key).firstOrNull;
  }

  /// 같은 앨범 묶음을 1장으로 센 앨범 수(목록 요약 줄)
  int get albumCount =>
      {for (final a in _home.allAlbums) _links.linkIdOf(a.id) ?? a.id}.length;

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  void setSort(ArtistSort value) {
    if (value == _sort) return;
    _sort = value;
    notifyListeners();
  }

  /// 사진·별명·그룹을 고친 뒤처럼 앨범 밖 정보가 바뀌었을 때 부른다
  void invalidate() {
    _summaries = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _home.removeListener(_onHomeChanged);
    for (final source in [_decisions, _links]) {
      source.removeListener(invalidate);
    }
    super.dispose();
  }
}
