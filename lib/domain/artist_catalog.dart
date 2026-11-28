import '../models/album.dart';
import '../models/artist.dart';
import 'song_identity.dart';

/// 아티스트 목록·상세·카테고리 아티스트 묶음이 함께 쓰는 분류 규칙(PRD 4.11).
/// - 앨범의 아티스트 목록 첫 번째가 이 아티스트면 직접 낸 앨범, 그 밖이면 참여한 앨범
///   (첫 번째가 'Various Artists'면 실린 아티스트 모두 참여한 앨범)
/// - 포맷 정보에 Single·EP·Compilation이 있으면 싱글·EP, 정보가 없으면 앨범

final _word = RegExp(r'[a-z]+');
const _singleWords = {'single', 'ep', 'compilation'};

/// 포맷 정보로 본 싱글·EP 여부
bool isSingleOrEp(Album album) => album.formats.any(
  (f) => _word
      .allMatches(f.toLowerCase())
      .any((m) => _singleWords.contains(m.group(0))),
);

/// 이 앨범을 [key] 아티스트가 직접 냈는가(아티스트 목록 첫 번째)
bool isOwnRelease(Album album, String key) =>
    album.artists.isNotEmpty && artistKey(album.artists.first) == key;

/// 아티스트 한 명의 내 컬렉션 요약
class ArtistSummary {
  ArtistSummary._({
    required this.name,
    required this.key,
    required this.albums,
    required this.songGroups,
    required this.record,
  });

  /// 표시 이름(앨범에 처음 나온 표기)
  final String name;
  final String key;

  /// 이 아티스트가 아티스트 목록에 있는 모든 판(직접 낸 앨범 + 참여한 앨범, 보관함·위시)
  final List<Album> albums;

  /// 이 아티스트의 내 곡(같은 곡끼리 묶은 것)
  final List<SongGroup> songGroups;

  /// 저장된 아티스트 정보(사진·별명·그룹). 없으면 null
  final Artist? record;

  List<Album> get own => albums.where((a) => isOwnRelease(a, key)).toList();
  List<Album> get appearsOn =>
      albums.where((a) => !isOwnRelease(a, key)).toList();

  /// 디스코그래피 칩 숫자: 직접 낸 앨범(싱글·EP 제외) · 싱글·EP · 위시리스트
  List<Album> get ownAlbums => own.where((a) => !isSingleOrEp(a)).toList();
  List<Album> get ownSingles => own.where(isSingleOrEp).toList();
  List<Album> get ownWishlist => own.where((a) => a.isWishlist).toList();

  int get collectionCount => albums.where((a) => !a.isWishlist).length;
  int get wishlistCount => albums.where((a) => a.isWishlist).length;

  /// 위시리스트에만 있는 아티스트(목록에서 흐리게)
  bool get isWishlistOnly => collectionCount == 0;

  /// 대표 사진: 직접 고른 사진, 없으면 보관함 앨범 커버, 그것도 없으면 아무 커버
  String? get coverPath {
    final photo = record?.imagePath;
    if (photo != null && photo.isNotEmpty) return photo;
    final withCover = albums.where((a) => a.imagePath?.isNotEmpty ?? false);
    return withCover.where((a) => !a.isWishlist).firstOrNull?.imagePath ??
        withCover.firstOrNull?.imagePath;
  }

  /// 많이 가진 곡: 실린 앨범 수 → 보관함 수 → 제목 순 상위 [n]곡
  List<SongGroup> topSongs([int n = 5]) {
    final sorted = [...songGroups]
      ..sort((a, b) {
        final c = b.albumCount.compareTo(a.albumCount);
        if (c != 0) return c;
        final d = b.collectionCount.compareTo(a.collectionCount);
        return d != 0 ? d : a.title.compareTo(b.title);
      });
    return sorted.take(n).toList();
  }

  /// 이름·별명으로 찾기
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        (record?.aliases.any((a) => a.toLowerCase().contains(q)) ?? false);
  }
}

/// 앨범 전체에서 아티스트별 요약을 만든다(앨범 많은 순).
/// [groups]는 같은 앨범 목록으로 묶은 곡(groupSongs 결과)을 넘긴다.
List<ArtistSummary> summarizeArtists(
  List<Album> albums,
  List<SongGroup> groups, {
  Iterable<Artist> records = const [],
}) {
  final recordByKey = {for (final r in records) artistKey(r.name): r};
  final names = <String, String>{};
  final albumsByKey = <String, List<Album>>{};
  for (final album in albums) {
    final seen = <String>{};
    for (final name in album.artists) {
      final key = artistKey(name);
      if (key.isEmpty || !seen.add(key)) continue;
      names.putIfAbsent(key, () => name);
      (albumsByKey[key] ??= []).add(album);
    }
  }
  final groupsByKey = <String, List<SongGroup>>{};
  for (final g in groups) {
    final keys = {
      for (final e in g.entries)
        for (final name in e.album.artists) artistKey(name),
    }..remove('');
    for (final key in keys) {
      (groupsByKey[key] ??= []).add(g);
    }
  }
  final result = [
    for (final MapEntry(:key, value: list) in albumsByKey.entries)
      ArtistSummary._(
        name: names[key]!,
        key: key,
        albums: list,
        songGroups: groupsByKey[key] ?? const [],
        record: recordByKey[key],
      ),
  ];
  result.sort(byAlbumCount);
  return result;
}

/// 정렬: 앨범 많은 순(같으면 이름순)
int byAlbumCount(ArtistSummary a, ArtistSummary b) {
  final c = b.albums.length.compareTo(a.albums.length);
  return c != 0 ? c : byName(a, b);
}

/// 정렬: 이름순
int byName(ArtistSummary a, ArtistSummary b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());

/// 그룹 멤버: 소속 그룹에 [groupName]을 둔 아티스트 이름
List<String> membersOf(String groupName, Iterable<Artist> records) {
  final key = artistKey(groupName);
  return [
    for (final r in records)
      if (r.groups.any((g) => artistKey(g) == key)) r.name,
  ];
}
