/// 공연 곡이 실린 앨범 후보(외부 서비스에서 찾은 것)와 보이는 순서.
/// 외부 연결 없이 정렬·중복 제거만 하는 순수 계산이라 화면·서비스와 따로 둔다.
library;

import '../models/album.dart';
import '../viewmodels/album_name_search_viewmodel.dart' show AlbumSearchSource;
import 'song_identity.dart';

/// 곡이 실린 앨범 하나
class SongAlbumCandidate {
  const SongAlbumCandidate({
    required this.source,
    required this.id,
    required this.title,
    this.year = '',
    this.kind = '',
    this.extraKinds = const [],
    this.isOfficial = true,
    this.format = '',
    this.country = '',
    this.thumbUrl = '',
  });

  /// 찾은 곳(앨범 추가 화면이 이름으로 찾기와 같은 경로로 앨범 정보를 불러온다)
  final AlbumSearchSource source;

  /// 그 곳의 앨범 ID(MusicBrainz는 문자열, VocaDB는 숫자)
  final Object id;
  final String title;

  /// 발매 연도(모르면 빈 값)
  final String year;

  /// 앨범 종류(Album·Single·EP 등, 모르면 빈 값)
  final String kind;

  /// 덧붙은 종류(Live·Compilation 등)
  final List<String> extraKinds;

  /// 정식 발매반인지(MusicBrainz status Official)
  final bool isOfficial;
  final String format;
  final String country;

  /// 목록 썸네일 표지 주소(없으면 빈 값 → 빈 칸)
  final String thumbUrl;

  /// 목록 부제: '싱글 · 2020 · CD · JP'처럼 아는 것만 잇는다
  String get subtitle => [
    ...[kind, ...extraKinds].where((k) => k.isNotEmpty).map(_kindLabel),
    year,
    format,
    country,
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// 보이는 순서: 원래 앨범·싱글이 라이브·모음집보다 먼저, 정식 발매반 먼저, 오래된 것 먼저.
/// 같은 제목(같은 앨범의 다른 판·다른 서비스)은 하나만 남기고, [ownedTitles](내 앨범)는 뺀다.
List<SongAlbumCandidate> rankSongAlbums(
  Iterable<SongAlbumCandidate> candidates, {
  Set<String> ownedTitles = const {},
}) {
  String key(String title) => title.trim().toLowerCase();
  final owned = {for (final t in ownedTitles) key(t)};
  final sorted = [...candidates]..sort(_compare);
  final seen = <String>{};
  return [
    for (final c in sorted)
      if (key(c.title).isNotEmpty &&
          !owned.contains(key(c.title)) &&
          seen.add(key(c.title)))
        c,
  ];
}

/// 서비스의 영어 종류 이름을 화면 말로(모르는 것은 그대로)
String _kindLabel(String kind) => switch (kind.toLowerCase()) {
  'album' || 'original' => '앨범',
  'single' => '싱글',
  'ep' => 'EP',
  'live' => '라이브',
  'compilation' => '모음집',
  'remix' => '리믹스',
  'soundtrack' => '사운드트랙',
  'video' => '영상',
  'interview' => '인터뷰',
  'spokenword' => '낭독',
  'other' => '기타',
  _ => kind,
};

int _compare(SongAlbumCandidate a, SongAlbumCandidate b) {
  final byRank = _rank(a).compareTo(_rank(b));
  if (byRank != 0) return byRank;
  // 연도를 모르면 뒤로
  final ya = a.year.isEmpty ? '9999' : a.year;
  final yb = b.year.isEmpty ? '9999' : b.year;
  return ya.compareTo(yb);
}

/// 작을수록 먼저: 라이브·모음집·영상 +10, 비정식 +5, 종류(앨범 0·EP 1·싱글 2·그 밖 3).
/// VocaDB는 모음집·영상을 덧붙은 종류가 아니라 종류 자체로 주므로 둘 다 본다.
int _rank(SongAlbumCandidate c) {
  const derived = {
    'live',
    'compilation',
    'remix',
    'dj-mix',
    'soundtrack',
    'video',
    // 노래가 아닌 부록(실측: Queen 'Making of' 인터뷰판이 라이브 앨범보다 위에 옴)
    'interview',
    'spokenword',
    'audiobook',
    'audio drama',
  };
  final isDerived = [
    c.kind,
    ...c.extraKinds,
  ].any((k) => derived.contains(k.toLowerCase()));
  final kind = switch (c.kind.toLowerCase()) {
    'album' || 'original' => 0,
    'ep' => 1,
    'single' => 2,
    _ => 3,
  };
  return (isDerived ? 10 : 0) + (c.isOfficial ? 0 : 5) + kind;
}

/// Discogs 검색 결과는 제목이 '아티스트 - 제목'이고 아티스트 칸이 비어 있어 둘로 나눈다.
/// 나눌 수 없으면 그대로 둔다.
({String title, String artist}) splitDiscogsTitle(String title, String artist) {
  const separator = ' - ';
  final at = title.indexOf(separator);
  if (artist.trim().isNotEmpty || at <= 0) {
    return (title: title, artist: artist);
  }
  return (
    title: title.substring(at + separator.length).trim(),
    artist: title.substring(0, at).trim(),
  );
}

/// 직접 찾은 앨범이 이미 내 앨범(보관함·위시리스트)인지 찾는 색인.
/// 제목 키와 아티스트가 모두 맞을 때만 같다고 본다. 아티스트를 모르면 막지 않는다
/// (다른 아티스트의 같은 이름 앨범을 '있음'으로 잘못 막지 않게).
class OwnedAlbumIndex {
  OwnedAlbumIndex(Iterable<Album> albums) {
    for (final album in albums) {
      final key = songKey(album.title);
      if (key.isEmpty) continue;
      (_byTitle[key] ??= []).add(album);
    }
  }

  final Map<String, List<Album>> _byTitle = {};

  Album? match(String title, String artist) {
    final key = songKey(title);
    final wanted = _artistNames(artist);
    if (key.isEmpty || wanted.isEmpty) return null;
    for (final album in _byTitle[key] ?? const <Album>[]) {
      final mine = {for (final a in album.artists) ..._artistNames(a)};
      if (mine.any(wanted.contains)) return album;
    }
    return null;
  }
}

/// 아티스트 문자열을 이름 하나씩(소문자)으로 나눈다('A, B', 'A & B', 'A / B')
Set<String> _artistNames(String artists) => {
  for (final name in artists.split(RegExp(r'\s*[,&/]\s*')))
    if (name.trim().isNotEmpty) name.trim().toLowerCase(),
};

/// 직접 찾은 결과를 공연 아티스트의 앨범이 먼저 오게 둔다.
/// 같은 이름의 다른 가수 앨범이 앞을 채워 원하는 앨범이 아래로 밀리지 않게 한다.
/// 나머지 순서(출처·검색 점수)는 그대로 둔다. 공연 아티스트를 모르면 바꾸지 않는다.
List<T> concertArtistFirst<T>(
  List<T> items,
  String Function(T item) artistOf,
  String concertArtist,
) {
  final wanted = _artistNames(concertArtist);
  if (wanted.isEmpty) return items;
  bool isConcertArtist(T item) =>
      _artistNames(artistOf(item)).any(wanted.contains);
  return [
    ...items.where(isConcertArtist),
    ...items.where((item) => !isConcertArtist(item)),
  ];
}
