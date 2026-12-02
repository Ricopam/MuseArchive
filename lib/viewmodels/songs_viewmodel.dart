import 'package:flutter/foundation.dart';

import '../domain/song_identity.dart';
import '../models/album.dart';
import '../models/song_decision.dart';
import '../services/i_album_repository.dart';
import '../utils/korean_search_utils.dart';
import 'album_links_viewmodel.dart';
import 'concerts_viewmodel.dart';
import 'favorite_songs_viewmodel.dart';
import 'song_decisions_viewmodel.dart';

/// 곡 거르기 칩(시안 songs·artist-songs)
enum SongFilter {
  all('전체'),
  favorites('즐겨찾기'),
  multiAlbum('여러 앨범'),
  // 라이브·리믹스처럼 다른 버전이 있는 곡(이름만으로 뜻이 보이게 '다른 버전'으로 적는다)
  versions('다른 버전 있음'),
  collection('보관함'),
  wishlistOnly('위시리스트에만'),
  concertOn('공연 켜짐');

  const SongFilter(this.label);
  final String label;

  /// 모든 곡의 칩
  static const songs = [all, favorites, multiAlbum, versions, wishlistOnly];

  /// 아티스트별 내 곡의 칩
  static const artist = [all, collection, wishlistOnly, concertOn];
}

/// 모든 곡 정렬(앱바 정렬 시트)
enum SongSort {
  artist('아티스트순'),
  title('곡 이름순'),
  albumCount('많이 실린 순');

  const SongSort(this.label);
  final String label;
}

/// 모든 곡·아티스트별 내 곡 목록 상태(PRD 4.10·4.11).
/// 같은 곡 결정과 같은 앨범 묶음이 바뀌면 다시 묶는다.
class SongsViewModel extends ChangeNotifier {
  SongsViewModel(
    this._repository,
    this._decisions,
    this._links, {
    this.artistName,
    ConcertsViewModel? concerts,
    FavoriteSongsViewModel? favorites,
  }) : _concerts = concerts,
       _favorites = favorites {
    _decisions.addListener(_regroup);
    _links.addListener(_regroup);
    _concerts?.addListener(_invalidate);
    _favorites?.addListener(_invalidate);
  }

  final IAlbumRepository _repository;
  final SongDecisionsViewModel _decisions;
  final AlbumLinksViewModel _links;

  /// '공연 켜짐' 칩: 공연 곡에 연결된 곡(없으면 칩이 아무것도 고르지 않는다)
  final ConcertsViewModel? _concerts;

  /// '즐겨찾기' 칩과 곡 줄의 별 표시(없으면 즐겨찾은 곡이 없는 것으로 본다)
  final FavoriteSongsViewModel? _favorites;

  bool isFavorite(SongGroup group) => _favorites?.isFavorite(group) ?? false;

  /// 즐겨찾은 곡 수(요약 줄)
  int get favoriteCount => _groups.where(isFavorite).length;

  /// 아티스트별 내 곡: 이 아티스트가 앨범 아티스트 목록에 있는 곡만(null이면 모든 곡)
  final String? artistName;

  List<Album> _albums = const [];
  List<SongGroup> _groups = const [];
  List<(SongGroup, SongGroup)> _suggestions = const [];
  bool _loading = true;
  bool _failed = false;

  String _query = '';
  SongFilter _filter = SongFilter.all;
  SongSort _sort = SongSort.artist;
  List<SongGroup>? _visible;

  bool get isLoading => _loading;
  bool get loadFailed => _failed;
  String get query => _query;
  SongFilter get filter => _filter;
  SongSort get sort => _sort;

  /// 묶인 곡 전체(거르기 전)
  List<SongGroup> get groups => _groups;

  /// 같은 곡 후보 쌍
  List<(SongGroup, SongGroup)> get suggestions => _suggestions;

  /// 여러 앨범에 실린 곡 수(요약 줄)
  int get multiAlbumCount => _groups.where((g) => g.albumCount > 1).length;

  /// 앨범 수(요약 줄, 같은 앨범 묶음은 1장)
  int get albumCount {
    final keys = <String>{
      for (final g in _groups)
        for (final e in g.entries) _links.linkIdOf(e.album.id) ?? e.album.id,
    };
    return keys.length;
  }

  /// 검색·칩·정렬을 적용한 목록
  List<SongGroup> get visible => _visible ??= _applyView();

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _albums = await _repository.getAll();
      if (_disposed) return;
      _failed = false;
    } catch (e) {
      debugPrint('[SongsViewModel] 앨범 목록 불러오기 실패: $e');
      _failed = true;
    }
    _loading = false;
    _regroup();
  }

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    _invalidate();
  }

  void setFilter(SongFilter value) {
    if (value == _filter) return;
    _filter = value;
    _invalidate();
  }

  void setSort(SongSort value) {
    if (value == _sort) return;
    _sort = value;
    _invalidate();
  }

  /// [refs] 중 하나라도 들어 있는 지금의 묶음(대표 곡의 앨범을 지워도 남은 곡을 따라간다)
  SongGroup? groupContainingAny(List<SongRef> refs) {
    for (final ref in refs) {
      for (final g in _groups) {
        if (g.contains(ref)) return g;
      }
    }
    return null;
  }

  void _regroup() {
    // 아티스트별 내 곡도 전체 앨범으로 묶은 뒤 그 아티스트 곡만 남긴다
    // (아티스트 상세의 곡·앨범 수와 같은 기준)
    final all = groupSongs(
      _albums,
      decisions: _decisions.decisions,
      albumGroupOf: _links.linkIdOf,
    );
    final artist = artistName == null ? null : artistKey(artistName!);
    bool isMine(SongGroup g) => g.entries.any(
      (e) => e.album.artists.any((name) => artistKey(name) == artist),
    );
    _groups = artist == null ? all : all.where(isMine).toList();
    _suggestions = suggestSameSongs(_groups, decisions: _decisions.decisions);
    _invalidate();
  }

  void _invalidate() {
    _visible = null;
    if (!_disposed) notifyListeners();
  }

  /// 불러오는 도중 화면이 닫혀도 정리된 뒤에 알리지 않는다
  bool _disposed = false;

  List<SongGroup> _applyView() {
    final matched = _query.trim().isEmpty
        ? _groups
        : _groups.where(_matchesQuery(_query.trim())).toList();
    final filtered = matched.where(switch (_filter) {
      SongFilter.all => (_) => true,
      SongFilter.favorites => isFavorite,
      SongFilter.multiAlbum => (g) => g.albumCount > 1,
      SongFilter.versions => (g) => g.versions.length > 1,
      SongFilter.collection => (g) => g.collectionCount > 0,
      SongFilter.wishlistOnly => (g) => g.isWishlistOnly,
      SongFilter.concertOn => _isConcertLinked(),
    }).toList();
    int byText(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    filtered.sort(switch (_sort) {
      SongSort.artist => (a, b) {
        final c = byText(a.lead.album.artist, b.lead.album.artist);
        return c != 0 ? c : byText(a.title, b.title);
      },
      SongSort.title => (a, b) => byText(a.title, b.title),
      SongSort.albumCount => (a, b) {
        final c = b.albumCount.compareTo(a.albumCount);
        return c != 0 ? c : byText(a.title, b.title);
      },
    });
    return filtered;
  }

  /// 공연 곡이 연결된 트랙 id 또는 연결 제목 키에 해당하는 곡
  bool Function(SongGroup) _isConcertLinked() {
    final trackIds = <String>{};
    final keys = <String>{};
    for (final c in _concerts?.concerts ?? const []) {
      for (final s in c.songs) {
        final link = s.link;
        if (link == null) continue;
        trackIds.add(link.trackId);
        keys.add(songKey(link.trackTitle));
      }
    }
    return (g) => g.entries.any(
      (e) => trackIds.contains(e.track.id) || keys.contains(e.key),
    );
  }

  /// 곡 제목·한국어 제목·아티스트·별명·초성으로 찾는다(기존 모든 곡 검색과 같은 범위)
  bool Function(SongGroup) _matchesQuery(String q) {
    final lower = q.toLowerCase();
    final aliasArtists = _repository.getArtistNamesMatching(q).toSet();
    final choseong = isChoseongQuery(q);
    bool hit(String? text) =>
        text != null &&
        (text.toLowerCase().contains(lower) ||
            (choseong && matchesChoseong(q, text)));
    return (g) => g.entries.any(
      (e) =>
          hit(e.track.title) ||
          hit(e.track.titleKr) ||
          e.album.artists.any(hit) ||
          e.album.artists.any(aliasArtists.contains),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _decisions.removeListener(_regroup);
    _links.removeListener(_regroup);
    _concerts?.removeListener(_invalidate);
    _favorites?.removeListener(_invalidate);
    super.dispose();
  }
}
