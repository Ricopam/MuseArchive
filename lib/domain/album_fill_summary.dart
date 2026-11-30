import 'package:flutter/foundation.dart';

import '../models/album.dart';
import '../models/track.dart';
import '../models/value_objects/release_date.dart';

/// 찾은 정보로 양식을 채운 뒤 되돌리기 알림에 쓸 '무엇이 바뀌었는지' 문구.
/// 두 줄 안에 들어가도록 앞 세 항목만 이름으로 적고 나머지는 개수로 줄인다.
String albumFillSummary(Album before, Album after) {
  final changed = <String>[
    if (before.title != after.title) '제목',
    if (!listEquals(before.artists, after.artists)) '아티스트',
    if (!listEquals(_trackTitles(before), _trackTitles(after)))
      '수록곡 ${after.tracks.where((t) => !t.isHeader).length}곡',
    if (before.imagePath != after.imagePath) '커버',
    if (!listEquals(before.formats, after.formats)) '포맷',
    if (before.releaseDateString != after.releaseDateString) '발매일',
    if (!listEquals(before.labels, after.labels)) '레이블',
    if (before.catalogNumber != after.catalogNumber) '카탈로그 번호',
    if (!listEquals(before.genres, after.genres) ||
        !listEquals(before.styles, after.styles))
      '장르',
  ];
  if (changed.isEmpty) return '이미 같은 정보예요';
  const shown = 3;
  final head = changed.take(shown).join('·');
  final rest = changed.length - shown;
  final object = rest > 0 ? '$head 외 $rest개' : head;
  return '$object${_objectParticle(object)} 바꿨어요';
}

/// 목적격 조사: 마지막 한글에 받침이 있으면 '을', 없으면(또는 한글이 아니면) '를'
String _objectParticle(String word) {
  final last = word.runes.last;
  const hangulStart = 0xAC00, hangulEnd = 0xD7A3, finals = 28;
  final isHangul = last >= hangulStart && last <= hangulEnd;
  final hasFinal = isHangul && (last - hangulStart) % finals != 0;
  return hasFinal ? '을' : '를';
}

List<String> _trackTitles(Album album) => _titles(album.tracks);

/// 찾은 정보로 채운 것을 되돌린다. 채운 뒤 사용자가 다시 고친 칸은 그대로 두고,
/// 채운 값([after])이 그대로 남은 칸만 채우기 전 값([before])으로 돌린다.
/// copyWith는 null로 되돌릴 수 없어(커버·카탈로그 번호 등) 생성자로 새로 만든다.
Album revertFill({
  required Album before,
  required Album after,
  required Album current,
}) {
  T keepEdited<T>(T b, T a, T c, [bool Function(T, T)? same]) =>
      (same ?? (T x, T y) => x == y)(c, a) ? b : c;
  bool sameList<T>(List<T> x, List<T> y) => listEquals(x, y);

  return Album(
    id: current.id,
    title: keepEdited(before.title, after.title, current.title),
    titleKr: keepEdited(before.titleKr, after.titleKr, current.titleKr),
    artists: keepEdited(
      before.artists,
      after.artists,
      current.artists,
      sameList,
    ),
    catalogNumber: keepEdited(
      before.catalogNumber,
      after.catalogNumber,
      current.catalogNumber,
    ),
    description: keepEdited(
      before.description,
      after.description,
      current.description,
    ),
    labels: keepEdited<List<String>>(
      before.labels,
      after.labels,
      current.labels,
      sameList,
    ),
    imagePath: keepEdited(before.imagePath, after.imagePath, current.imagePath),
    formats: keepEdited<List<String>>(
      before.formats,
      after.formats,
      current.formats,
      sameList,
    ),
    releaseDate: keepEdited<ReleaseDate>(
      before.releaseDate,
      after.releaseDate,
      current.releaseDate,
      (x, y) => x.format() == y.format(),
    ),
    genres: keepEdited<List<String>>(
      before.genres,
      after.genres,
      current.genres,
      sameList,
    ),
    styles: keepEdited<List<String>>(
      before.styles,
      after.styles,
      current.styles,
      sameList,
    ),
    linkUrl: keepEdited(before.linkUrl, after.linkUrl, current.linkUrl),
    tracks: keepEdited<List<Track>>(
      before.tracks,
      after.tracks,
      current.tracks,
      (x, y) => listEquals(_titles(x), _titles(y)),
    ),
    // 판 종류·위시리스트는 찾기로 바뀌지 않으므로 지금 값을 유지한다
    editions: current.editions,
    isWishlist: current.isWishlist,
  );
}

List<String> _titles(List<Track> tracks) => tracks.map((t) => t.title).toList();
