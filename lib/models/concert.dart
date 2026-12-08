import 'package:flutter/foundation.dart';

/// 곡 맞추기로 사용자가 확인한 '내 앨범의 곡' 연결
class SongLink {
  const SongLink({
    required this.albumId,
    required this.trackId,
    required this.trackTitle,
  });

  final String albumId;
  final String trackId;

  /// 연결 당시 곡 제목(앨범이 지워져도 같은 곡이 다른 앨범에 있으면 해금 판정에 쓴다)
  final String trackTitle;

  Map<String, dynamic> toMap() => {
    'albumId': albumId,
    'trackId': trackId,
    'trackTitle': trackTitle,
  };

  static SongLink? fromMap(dynamic map) {
    if (map is! Map) return null;
    final albumId = map['albumId'], trackId = map['trackId'];
    final title = map['trackTitle'];
    if (albumId is! String || trackId is! String || title is! String) {
      return null;
    }
    return SongLink(albumId: albumId, trackId: trackId, trackTitle: title);
  }
}

/// 공연 곡 한 줄(불러온 제목 그대로 + 연결)
class ConcertSong {
  const ConcertSong({
    required this.id,
    required this.title,
    this.link,
    this.info,
  });

  final String id;
  final String title;
  final SongLink? link;

  /// 내 앨범과 잇지 않고 곡에만 붙인 표지·앨범 정보(해금 상태에는 쓰지 않는다)
  final SongInfo? info;

  ConcertSong withLink(SongLink? link) =>
      ConcertSong(id: id, title: title, link: link, info: info);

  ConcertSong withInfo(SongInfo? info) =>
      ConcertSong(id: id, title: title, link: link, info: info);

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'link': link?.toMap(),
    // 옛 기록과 같은 모양을 유지하려고 비어 있으면 키를 쓰지 않는다
    if (info != null) 'info': info!.toMap(),
  };

  static ConcertSong fromMap(Map map) => ConcertSong(
    id: map['id'].toString(),
    title: map['title']?.toString() ?? '',
    link: SongLink.fromMap(map['link']),
    info: SongInfo.fromMap(map['info']),
  );
}

/// 공연 곡에 붙인 곡 정보: 검색 결과에서 고르거나 직접 넣은 앨범 이름·아티스트·연도·표지.
/// 표지는 이미지 주소(http) 또는 앱 폴더에 복사한 사진 경로, 없으면 빈 문자열.
@immutable
class SongInfo {
  const SongInfo({
    required this.album,
    this.artist = '',
    this.year = '',
    this.cover = '',
    this.from = '',
  });

  final String album;
  final String artist;
  final String year;
  final String cover;

  /// 붙인 곳(검색 출처 이름, 직접 넣었으면 빈 값)
  final String from;

  bool get hasCover => cover.isNotEmpty;

  /// 검색 결과의 발매일('2017.5.24'·'2021-03-01' 등)에서 네 자리 연도만 뽑는다(없으면 빈 값)
  static String yearOf(String released) =>
      RegExp(r'\d{4}').firstMatch(released)?.group(0) ?? '';
  bool get isRemoteCover => cover.startsWith('http');

  SongInfo withCover(String cover) => SongInfo(
    album: album,
    artist: artist,
    year: year,
    cover: cover,
    from: from,
  );

  Map<String, dynamic> toMap() => {
    'album': album,
    'artist': artist,
    'year': year,
    'cover': cover,
    'from': from,
  };

  /// 저장소·백업 경계 검사: 앨범 이름이 없으면 붙인 정보가 없는 것으로 본다
  static SongInfo? fromMap(dynamic map) {
    if (map is! Map) return null;
    final album = map['album'];
    if (album is! String || album.trim().isEmpty) return null;
    String text(String key) => map[key]?.toString() ?? '';
    return SongInfo(
      album: album,
      artist: text('artist'),
      year: text('year'),
      cover: text('cover'),
      from: text('from'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SongInfo &&
      other.album == album &&
      other.artist == artist &&
      other.year == year &&
      other.cover == cover &&
      other.from == from;

  @override
  int get hashCode => Object.hash(album, artist, year, cover, from);
}

/// 곡 목록을 어디서 채웠는지(출처 표시용)
enum ConcertSource {
  manual('직접 입력'),
  setlistFm('setlist.fm'),
  spotify('Spotify');

  const ConcertSource(this.label);
  final String label;

  static ConcertSource fromName(String? name) => ConcertSource.values
      .firstWhere((s) => s.name == name, orElse: () => ConcertSource.manual);
}

/// 다녀온 공연 하나(공연 플레이리스트)
class Concert {
  const Concert({
    required this.id,
    required this.name,
    required this.artist,
    required this.date,
    required this.venue,
    required this.songs,
    required this.source,
    required this.createdAt,
    this.photoPath,
    this.sourceUrl,
  });

  final String id;
  final String name;
  final String artist;

  /// 'YYYY-MM-DD'(모르면 빈 문자열)
  final String date;
  final String venue;
  final List<ConcertSong> songs;
  final ConcertSource source;

  /// setlist.fm 셋리스트 주소(출처 링크 표시용). 원본 응답은 저장하지 않는다.
  final String? sourceUrl;
  final String? photoPath;
  final DateTime createdAt;

  Concert copyWith({
    String? name,
    String? artist,
    String? date,
    String? venue,
    List<ConcertSong>? songs,
    String? photoPath,
  }) => Concert(
    id: id,
    name: name ?? this.name,
    artist: artist ?? this.artist,
    date: date ?? this.date,
    venue: venue ?? this.venue,
    songs: songs ?? this.songs,
    source: source,
    sourceUrl: sourceUrl,
    photoPath: photoPath ?? this.photoPath,
    createdAt: createdAt,
  );

  /// 사진만 뺀 복사본(copyWith는 null로 지울 수 없어 따로 둔다)
  Concert withoutPhoto() => Concert(
    id: id,
    name: name,
    artist: artist,
    date: date,
    venue: venue,
    songs: songs,
    source: source,
    sourceUrl: sourceUrl,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'artist': artist,
    'date': date,
    'venue': venue,
    'songs': songs.map((s) => s.toMap()).toList(),
    'source': source.name,
    'sourceUrl': sourceUrl,
    'photoPath': photoPath,
    'createdAt': createdAt.toIso8601String(),
  };

  /// 저장소·백업 경계 검사: id·이름이 없으면 예외로 건너뛴다
  factory Concert.fromMap(Map<String, dynamic> map) {
    final id = map['id'], name = map['name'];
    if (id is! String || id.isEmpty || name is! String) {
      throw const FormatException('공연 id·이름이 없음');
    }
    final songs = map['songs'];
    return Concert(
      id: id,
      name: name,
      artist: map['artist']?.toString() ?? '',
      date: map['date']?.toString() ?? '',
      venue: map['venue']?.toString() ?? '',
      songs: songs is List
          ? songs.whereType<Map>().map(ConcertSong.fromMap).toList()
          : const [],
      source: ConcertSource.fromName(map['source']?.toString()),
      sourceUrl: map['sourceUrl']?.toString(),
      photoPath: map['photoPath']?.toString(),
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
