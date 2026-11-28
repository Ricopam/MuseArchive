import '../models/album.dart';
import '../models/track.dart';

final _bracketed = RegExp(r'[\(\[（［【「『〈《][^\)\]）］】」』〉》]*[\)\]）］】」』〉》]');
final _feat = RegExp(r'\b(feat\.?|ft\.?|featuring)\s.*$', caseSensitive: false);
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// 곡 제목 비교 키: 괄호 속 표기('(Live)'·'(otetsu cover)'), feat. 뒷부분,
/// 기호·공백·대소문자를 지운다. 로마자와 일본어 표기 대응은 하지 않는다(PRD 6장).
String songKey(String title) {
  var t = title.replaceAll(_bracketed, ' ');
  t = t.replaceAll(_feat, '');
  return t.toLowerCase().replaceAll(_nonWord, '');
}

/// 공연 곡의 해금 상태
enum UnlockState {
  /// 보관함 앨범에 있음(완전한 컬러)
  on,

  /// 위시리스트 앨범에만 있음(반투명)
  half,

  /// 연결된 앨범 없음(꺼짐)
  off,
}

/// 곡 → 그 곡이 실린 앨범 색인. 앨범 목록이 바뀔 때 한 번 만들고 곡마다 O(1)로 찾는다.
class SongIndex {
  SongIndex(Iterable<Album> albums) {
    for (final album in albums) {
      for (final track in album.tracks.where((t) => !t.isHeader)) {
        final key = songKey(track.title);
        if (key.isEmpty) continue;
        (_albumsByKey[key] ??= <Album>{}).add(album);
        (_tracksByKey[key] ??= []).add((album: album, track: track));
      }
    }
  }

  final Map<String, Set<Album>> _albumsByKey = {};
  final Map<String, List<({Album album, Track track})>> _tracksByKey = {};

  /// 이 제목의 곡이 실린 앨범들(보관함 먼저)
  List<Album> albumsFor(String title) {
    final albums = (_albumsByKey[songKey(title)] ?? const <Album>{}).toList();
    albums.sort(
      (a, b) => (a.isWishlist ? 1 : 0).compareTo(b.isWishlist ? 1 : 0),
    );
    return albums;
  }

  /// 곡 맞추기 후보: 제목 키가 같은 내 앨범의 곡(보관함 먼저)
  List<({Album album, Track track})> tracksFor(String title) {
    final hits = [...?_tracksByKey[songKey(title)]];
    hits.sort(
      (a, b) =>
          (a.album.isWishlist ? 1 : 0).compareTo(b.album.isWishlist ? 1 : 0),
    );
    return hits;
  }

  /// 연결된 곡 제목으로 해금 상태를 정한다. 연결이 없으면 꺼짐(사용자가 확인한 것만 연결).
  UnlockState stateFor(String? linkedTrackTitle) {
    if (linkedTrackTitle == null) return UnlockState.off;
    final albums = _albumsByKey[songKey(linkedTrackTitle)];
    if (albums == null || albums.isEmpty) return UnlockState.off;
    return albums.any((a) => !a.isWishlist) ? UnlockState.on : UnlockState.half;
  }
}

/// 켜짐·반쯤·꺼짐 개수와 진행도(켜짐/전체)
class UnlockSummary {
  const UnlockSummary({
    required this.on,
    required this.half,
    required this.off,
  });

  final int on;
  final int half;
  final int off;
  int get total => on + half + off;

  static UnlockSummary of(Iterable<UnlockState> states) {
    var on = 0, half = 0, off = 0;
    for (final s in states) {
      switch (s) {
        case UnlockState.on:
          on++;
        case UnlockState.half:
          half++;
        case UnlockState.off:
          off++;
      }
    }
    return UnlockSummary(on: on, half: half, off: off);
  }
}
