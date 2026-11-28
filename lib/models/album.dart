import 'package:uuid/uuid.dart';
import '../domain/edition.dart';
import 'track.dart';
import 'value_objects/release_date.dart';

/// 앨범 데이터 모델
class Album {
  // region 핵심 필드
  final String id;
  final String title;
  final String? titleKr;
  final List<String> artists;
  String get artist => artists.isNotEmpty ? artists.first : '';
  final String description;
  final String? catalogNumber;
  // endregion

  // region 메타데이터 필드
  final List<String> labels;
  final String? imagePath;
  final List<String> formats;
  final ReleaseDate releaseDate;
  final List<String> genres;
  final List<String> styles;
  final String? linkUrl;
  final List<Track> tracks;
  // endregion

  // region 플래그 필드
  /// 판 종류(한정판·초회판·사인반·기타). 비어 있으면 통상판.
  final List<Edition> editions;
  final bool isWishlist;

  /// 구버전 호환: 한정판 여부
  bool get isLimited => editions.contains(Edition.limited);

  /// 구버전 호환: 특이사항 여부(한정판 외 판 종류가 하나라도 있음)
  bool get isSpecial => editions.any((e) => e != Edition.limited);
  // endregion

  // region 생성자
  Album({
    String? id,
    required this.title,
    this.titleKr,
    required this.artists,
    this.catalogNumber,
    this.description = '',
    List<String>? labels,
    this.imagePath,
    List<String>? formats,
    ReleaseDate? releaseDate,
    List<String>? genres,
    List<String>? styles,
    this.linkUrl,
    List<Track>? tracks,
    List<Edition>? editions,
    bool isLimited = false,
    bool isSpecial = false,
    this.isWishlist = false,
  }) : id = id ?? const Uuid().v4(),
       // 판 종류를 주지 않으면 구버전 두 스위치에서 옮긴다
       editions = Edition.normalize(
         editions ??
             Edition.fromLegacy(isLimited: isLimited, isSpecial: isSpecial),
       ),
       labels = labels ?? [],
       formats = formats ?? [],
       releaseDate = releaseDate ?? const ReleaseDate(null),
       genres = genres ?? [],
       styles = styles ?? [],
       tracks = tracks ?? [];
  // endregion

  // region Getter 메서드
  String get label => labels.join(', ');
  String get format => formats.join(', ');
  String get genre => genres.join(', ');
  String get style => styles.join(', ');
  String get releaseDateString => releaseDate.format();
  // endregion

  // region 직렬화
  /// Map으로 변환
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'titleKr': titleKr,
      'artists': artists,
      'catalogNumber': catalogNumber,
      'description': description,
      'labels': labels,
      'imagePath': imagePath,
      'formats': formats,
      'releaseDate': releaseDate.format(),
      'genres': genres,
      'styles': styles,
      'linkUrl': linkUrl,
      'tracks': tracks.map((t) => t.toMap()).toList(),
      'editions': editions.map((e) => e.code).toList(),
      // 구버전 앱이 새 백업을 열어도 테두리가 유지되도록 함께 쓴다
      'isLimited': isLimited,
      'isSpecial': isSpecial,
      'isWishlist': isWishlist,
    };
  }

  /// Map에서 역직렬화
  factory Album.fromMap(Map<dynamic, dynamic> map) {
    List<Track> safeTracks = [];
    if (map['tracks'] != null) {
      try {
        safeTracks = (map['tracks'] as List)
            .map((e) => Track.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (e) {
        // ignore: avoid_print
        print("트랙 불러오기 오류: $e");
      }
    }

    List<String> parsedArtists = [];
    if (map['artists'] != null) {
      parsedArtists = List<String>.from(map['artists']);
    } else if (map['artist'] != null &&
        map['artist'].toString().trim().isNotEmpty) {
      parsedArtists = [map['artist'].toString().trim()];
    }

    return Album(
      id: map['id']?.toString(),
      title: map['title'] ?? '',
      titleKr: map['titleKr'],
      artists: parsedArtists,
      catalogNumber: map['catalogNumber'],
      description: map['description'] ?? '',
      labels: List<String>.from(map['labels'] ?? []),
      imagePath: map['imagePath'],
      formats: List<String>.from(map['formats'] ?? []),
      releaseDate: ReleaseDate.parse(map['releaseDate'] ?? ''),
      genres: List<String>.from(map['genres'] ?? []),
      styles: List<String>.from(map['styles'] ?? []),
      linkUrl: map['linkUrl'],
      tracks: safeTracks,
      editions: _readEditions(map['editions']),
      isLimited: map['isLimited'] == true,
      isSpecial: map['isSpecial'] == true,
      isWishlist: map['isWishlist'] ?? false,
    );
  }
  // endregion

  /// 판 종류 목록을 읽는다. 없거나, 알아볼 수 있는 값이 하나도 없으면
  /// null을 돌려 구버전 두 스위치(isLimited·isSpecial)에서 옮기게 한다.
  static List<Edition>? _readEditions(dynamic raw) {
    if (raw is! List) return null;
    final parsed = Edition.parseCodes(raw);
    return parsed.isEmpty && raw.isNotEmpty ? null : parsed;
  }

  // region 불변 복사
  /// 불변 객체 복사
  Album copyWith({
    String? id,
    String? title,
    String? titleKr,
    List<String>? artists,
    String? catalogNumber,
    String? description,
    List<String>? labels,
    String? imagePath,
    List<String>? formats,
    ReleaseDate? releaseDate,
    List<String>? genres,
    List<String>? styles,
    String? linkUrl,
    List<Track>? tracks,
    List<Edition>? editions,
    bool? isLimited,
    bool? isSpecial,
    bool? isWishlist,
  }) {
    // 구버전 스위치 변경(isLimited·isSpecial)은 해당 판 종류를 넣고 빼는 것으로 옮긴다
    var nextEditions = editions ?? this.editions;
    if (isLimited != null) {
      nextEditions = _toggled(nextEditions, Edition.limited, isLimited);
    }
    if (isSpecial != null) {
      nextEditions = isSpecial
          ? (nextEditions.any((e) => e != Edition.limited)
                ? nextEditions
                : [...nextEditions, Edition.other])
          : nextEditions.where((e) => e == Edition.limited).toList();
    }
    return Album(
      id: id ?? this.id,
      title: title ?? this.title,
      titleKr: titleKr ?? this.titleKr,
      artists: artists ?? this.artists,
      catalogNumber: catalogNumber ?? this.catalogNumber,
      description: description ?? this.description,
      labels: labels ?? this.labels,
      imagePath: imagePath ?? this.imagePath,
      formats: formats ?? this.formats,
      releaseDate: releaseDate ?? this.releaseDate,
      genres: genres ?? this.genres,
      styles: styles ?? this.styles,
      linkUrl: linkUrl ?? this.linkUrl,
      tracks: tracks ?? this.tracks,
      editions: nextEditions,
      isWishlist: isWishlist ?? this.isWishlist,
    );
  }

  static List<Edition> _toggled(List<Edition> list, Edition e, bool on) =>
      on ? [...list, e] : list.where((x) => x != e).toList();
  // endregion

  // region 연산자 오버라이드
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Album && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
  // endregion
}
