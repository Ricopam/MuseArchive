import '../models/album.dart';
import '../models/song_decision.dart';
import '../models/track.dart';

/// 같은 곡 판정 규칙 하나 — 모든 곡 묶기와 공연 해금이 함께 쓴다(PRD 4.10).

final _bracketed = RegExp(r'[\(\[（［【「『〈《][^\)\]）］】」』〉》]*[\)\]）］】」』〉》]');
final _bracketInner = RegExp(r'[\(\[（［【「『〈《]([^\)\]）］】」』〉》]*)[\)\]）］】」』〉》]');
final _dashTail = RegExp(r'\s[-–—]\s([^-–—]+)$');
final _feat = RegExp(r'\b(feat\.?|ft\.?|featuring)\s.*$', caseSensitive: false);
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _nonDigit = RegExp(r'[^0-9]+');
final _mayHaveTag = RegExp(r'[\(\[（［【「『〈《\-–—]');

const _variousArtists = {'variousartists', 'various', 'va', 'vartists'};

/// 전각 영숫자·기호(！~～)와 전각 공백을 반각으로 바꾼다
String toHalfWidth(String s) {
  // 전각 문자가 없으면(대부분) 새 문자열을 만들지 않는다
  if (!s.codeUnits.any((c) => c == 0x3000 || (c >= 0xFF01 && c <= 0xFF5E))) {
    return s;
  }
  final units = s.codeUnits.map((c) {
    if (c >= 0xFF01 && c <= 0xFF5E) return c - 0xFEE0;
    if (c == 0x3000) return 0x20;
    return c;
  });
  return String.fromCharCodes(units);
}

/// 곡 제목 비교 키: 전각→반각, 괄호 속 표기·버전 꼬리표('- Live')·feat. 뒷부분,
/// 기호·공백·대소문자를 지운다. 로마자와 일본어 표기 대응은 하지 않는다(제안으로만 다룬다).
/// 곡 수만큼 불리므로 괄호·대시·feat가 실제로 있을 때만 해당 정규식을 돌린다.
String songKey(String title) {
  var t = toHalfWidth(title);
  if (_mayHaveTag.hasMatch(t)) {
    t = t.replaceAll(_bracketed, ' ');
    final dash = _dashTail.firstMatch(t);
    if (dash != null && _versionKind(dash.group(1)!) != null) {
      t = t.substring(0, dash.start);
    }
  }
  t = t.toLowerCase();
  if (t.contains('ft') || t.contains('feat')) t = t.replaceAll(_feat, '');
  return t.replaceAll(_nonWord, '');
}

/// 아티스트 비교 키. 'Various Artists' 같은 묶음 표기는 빈 문자열(겹침으로 세지 않는다)
String artistKey(String artist) {
  final key = toHalfWidth(artist).toLowerCase().replaceAll(_nonWord, '');
  return _variousArtists.contains(key) ? '' : key;
}

// region 버전

/// 원곡 버전 이름(Remaster 포함)
const originalVersion = '원곡';

/// 버전 표기 규칙. 영문은 단어 경계로만 맞춘다('Alive'·'Lively'는 Live가 아니다)
final _versionRules = <(RegExp, String)>[
  (
    _rule(r'instrumental|inst|off vocal|karaoke', 'インスト|オフボーカル|カラオケ'),
    'Instrumental',
  ),
  (_rule(r'tv size|tv ver|tv edit', 'tvサイズ'), 'TV size'),
  (_rule(r'acoustic', 'アコースティック'), 'Acoustic'),
  (_rule(r'remix|mix', 'リミックス'), 'Remix'),
  (_rule(r'live', 'ライブ'), 'Live'),
];
final _remaster = RegExp(r'\bremaster(ed)?\b');

/// 영문 단어(경계 있음) 또는 일본어 표기(경계 없음)
RegExp _rule(String latin, String japanese) =>
    RegExp(r'\b(?:' + latin + r')\b|' + japanese);

String? _versionKind(String tag) {
  final t = toHalfWidth(tag).toLowerCase().trim();
  if (_remaster.hasMatch(t)) return originalVersion;
  for (final (rule, name) in _versionRules) {
    if (rule.hasMatch(t)) return name;
  }
  return null;
}

/// 제목의 버전 이름: 원곡·Live·Remix·Instrumental·TV size·Acoustic.
/// Remaster는 원곡, feat. 표기는 버전이 아니며, 모르는 괄호 표기는 원문 그대로 쓴다.
String versionOf(String title) {
  // 괄호·대시가 없는 제목(대부분)은 정규식 없이 원곡
  if (!_mayHaveTag.hasMatch(title)) return originalVersion;
  final t = toHalfWidth(title);
  final bracketTags = [
    for (final m in _bracketInner.allMatches(t)) m.group(1)!.trim(),
  ].where((tag) => tag.isNotEmpty && !_feat.hasMatch(tag)).toList();
  // 대시 뒤 글자는 부제일 수 있어 알려진 버전일 때만 버전으로 본다
  final dashTag = _dashTail.firstMatch(t)?.group(1)!.trim();
  for (final tag in [...bracketTags, ?dashTag]) {
    final kind = _versionKind(tag);
    if (kind != null) return kind;
  }
  return bracketTags.firstOrNull ?? originalVersion;
}

// endregion

// region 묶기

/// 묶음 안의 곡 하나(어느 앨범의 어느 트랙인지와 버전)
class SongEntry {
  const SongEntry({
    required this.album,
    required this.track,
    required this.key,
    required this.version,
  });

  final Album album;
  final Track track;
  final String version;

  /// 제목 비교 키(만들 때 한 번만 계산)
  final String key;

  SongRef get ref => SongRef(albumId: album.id, trackId: track.id);
}

/// 같은 곡으로 판정된 곡들
class SongGroup {
  SongGroup._(this.entries, this.albumCount, this.collectionCount);

  /// 보관함 → 원곡 → 원래 순서로 정렬된 곡들(첫 항목이 대표)
  final List<SongEntry> entries;

  /// 실린 앨범 수(한 앨범에 두 번·같은 앨범 묶음은 1장)
  final int albumCount;

  /// 그중 보관함 앨범 수
  final int collectionCount;

  SongEntry get lead => entries.first;
  String get title => lead.track.title;
  String? get titleKr => entries
      .map((e) => e.track.titleKr)
      .whereType<String>()
      .where((t) => t.trim().isNotEmpty)
      .firstOrNull;
  List<String> get artists => lead.album.artists;
  int get wishlistCount => albumCount - collectionCount;
  bool get isWishlistOnly => collectionCount == 0;

  /// 버전 이름(원곡 먼저, 나머지는 처음 나온 순서)
  List<String> get versions {
    final seen = <String>{};
    final list = [
      for (final e in entries)
        if (seen.add(e.version)) e.version,
    ];
    list.sort(
      (a, b) => (a == originalVersion ? 0 : 1).compareTo(
        b == originalVersion ? 0 : 1,
      ),
    );
    return list;
  }

  bool contains(SongRef ref) => entries.any((e) => e.ref == ref);
}

/// 가장 최근 결정만 남긴다(같은 두 곡에 대한 결정은 마지막 것이 이긴다)
Map<(SongRef, SongRef), SongDecision> _latestByPair(
  Iterable<SongDecision> decisions,
) {
  final sorted = [...decisions]
    ..sort((x, y) => x.createdAt.compareTo(y.createdAt));
  return {for (final d in sorted) _pair(d.a, d.b): d};
}

(SongRef, SongRef) _pair(SongRef a, SongRef b) {
  final ka = '${a.albumId}/${a.trackId}';
  final kb = '${b.albumId}/${b.trackId}';
  return ka.compareTo(kb) <= 0 ? (a, b) : (b, a);
}

/// 앨범 목록의 곡을 같은 곡끼리 묶는다(PRD 4.10).
/// - 기본 제목 키가 같거나 한국어 제목 키가 같고, 앨범 아티스트가 하나 이상 겹치면 같은 곡
/// - 사용자의 '따로 보기' 결정이 있는 곡은 자동으로 묶지 않고, '묶기' 결정은 그대로 묶는다
/// - [albumGroupOf]: 같은 앨범 묶음(CD·LP 판)의 묶음 id. 앨범 수를 셀 때 1장으로 센다
List<SongGroup> groupSongs(
  Iterable<Album> albums, {
  Iterable<SongDecision> decisions = const [],
  String? Function(String albumId)? albumGroupOf,
}) {
  final entries = <SongEntry>[];
  final artistKeysOf = <String, List<String>>{};
  final keyAndVersion = <String, (String, String)>{};
  for (final album in albums) {
    artistKeysOf[album.id] = album.artists
        .map(artistKey)
        .where((k) => k.isNotEmpty)
        .toList();
    for (final track in album.tracks) {
      if (track.isHeader) continue;
      // CD·LP 판처럼 같은 곡 목록이 반복되므로 제목마다 한 번만 계산한다
      final (key, version) = keyAndVersion[track.title] ??= (
        songKey(track.title),
        versionOf(track.title),
      );
      final entry = SongEntry(
        album: album,
        track: track,
        key: key,
        version: version,
      );
      if (entry.key.isNotEmpty) entries.add(entry);
    }
  }
  final parent = List<int>.generate(entries.length, (i) => i);
  int find(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra != rb) parent[rb] = ra;
  }

  final latest = _latestByPair(decisions).values;
  final detached = {
    for (final d in latest)
      if (d.kind == SongDecisionKind.split) d.b,
  };

  // 같은 키 안에서 아티스트가 겹치는 곡끼리 잇는다: 키·아티스트마다 처음 본 곡 하나와만 이어 O(곡 수)
  void linkBy(String Function(SongEntry e) keyOf) {
    final firstSeen = <String, Map<String, int>>{};
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      if (detached.isNotEmpty && detached.contains(e.ref)) continue;
      final key = keyOf(e);
      if (key.isEmpty) continue;
      final byArtist = firstSeen[key] ??= <String, int>{};
      for (final artist in artistKeysOf[e.album.id]!) {
        final seen = byArtist.putIfAbsent(artist, () => i);
        if (seen != i) union(seen, i);
      }
    }
  }

  linkBy((e) => e.key);
  linkBy((e) {
    final kr = e.track.titleKr;
    return kr == null || kr.trim().isEmpty ? '' : songKey(kr);
  });
  // 따로 보기가 묶기보다 나중이면 그 곡을 가리키는 예전 묶기 결정은 무시한다
  // (제안으로 묶은 뒤 그 곡을 따로 보면 다시 붙지 않게)
  final detachedAt = <SongRef, DateTime>{
    for (final d in latest)
      if (d.kind == SongDecisionKind.split) d.b: d.createdAt,
  };
  bool supersededBySplit(SongDecision d) =>
      [d.a, d.b].any((r) => detachedAt[r]?.isAfter(d.createdAt) ?? false);
  final merges = latest
      .where((d) => d.kind == SongDecisionKind.merge && !supersededBySplit(d))
      .toList();
  if (merges.isNotEmpty) {
    // 결정이 있을 때만 곡 → 위치 색인을 만든다(결정 없는 대부분의 경우 비용 0)
    final indexOf = {
      for (var i = 0; i < entries.length; i++) entries[i].ref: i,
    };
    for (final d in merges) {
      final a = indexOf[d.a], b = indexOf[d.b];
      if (a != null && b != null) union(a, b);
    }
  }

  final buckets = <int, List<SongEntry>>{};
  for (var i = 0; i < entries.length; i++) {
    (buckets[find(i)] ??= []).add(entries[i]);
  }
  return [for (final list in buckets.values) _toGroup(list, albumGroupOf)];
}

SongGroup _toGroup(
  List<SongEntry> list,
  String? Function(String albumId)? albumGroupOf,
) {
  // 보관함 → 원곡 순, 같으면 원래 순서(안정 정렬: 순위 4칸 버킷에 차례로 담는다)
  final List<SongEntry> sorted;
  if (list.length == 1) {
    sorted = list;
  } else {
    final buckets = List.generate(4, (_) => <SongEntry>[]);
    for (final e in list) {
      buckets[(e.album.isWishlist ? 2 : 0) +
              (e.version == originalVersion ? 0 : 1)]
          .add(e);
    }
    sorted = [for (final b in buckets) ...b];
  }
  final albumKeys = <String>{};
  final collectionKeys = <String>{};
  for (final e in sorted) {
    final key = albumGroupOf?.call(e.album.id) ?? e.album.id;
    albumKeys.add(key);
    if (!e.album.isWishlist) collectionKeys.add(key);
  }
  return SongGroup._(sorted, albumKeys.length, collectionKeys.length);
}

// endregion

// region 같은 곡 제안

/// 제목이 비슷한(글자 쌍 겹침 비율 [threshold] 이상) 두 묶음을 아티스트가 겹칠 때만 제안한다.
/// 제목 속 숫자가 다르면('Part 1'·'Part 2') 다른 곡으로 보고 제안하지 않는다.
/// 두 묶음 사이에 이미 결정(묶기·따로 보기·다른 곡)이 있으면 다시 제안하지 않는다.
List<(SongGroup, SongGroup)> suggestSameSongs(
  List<SongGroup> groups, {
  Iterable<SongDecision> decisions = const [],
  double threshold = 0.6,
}) {
  final decided = <(SongRef, SongRef)>{
    for (final d in decisions) _pair(d.a, d.b),
  };
  bool hasDecision(SongGroup x, SongGroup y) {
    for (final a in x.entries) {
      for (final b in y.entries) {
        if (decided.contains(_pair(a.ref, b.ref))) return true;
      }
    }
    return false;
  }

  final artistKeysOf = <String, Iterable<String>>{};
  final byArtist = <String, List<int>>{};
  for (var i = 0; i < groups.length; i++) {
    final artists = groups[i].entries
        .expand(
          (e) => artistKeysOf[e.album.id] ??= e.album.artists
              .map(artistKey)
              .where((k) => k.isNotEmpty)
              .toList(),
        )
        .toSet();
    for (final a in artists) {
      (byArtist[a] ??= []).add(i);
    }
  }
  final keys = [for (final g in groups) g.lead.key];
  final digits = [for (final k in keys) k.replaceAll(_nonDigit, '')];
  // 글자 쌍은 숫자 조건을 통과한 묶음만 필요할 때 만든다
  final bigrams = List<Map<String, int>?>.filled(keys.length, null);
  Map<String, int> bigramsOf(int i) => bigrams[i] ??= _bigrams(keys[i]);
  final seenPairs = <(int, int)>{};
  final result = <(SongGroup, SongGroup)>[];
  for (final members in byArtist.values) {
    for (var x = 0; x < members.length; x++) {
      for (var y = x + 1; y < members.length; y++) {
        final i = members[x], j = members[y];
        if (digits[i] != digits[j]) continue;
        // 글자 쌍 겹침의 최댓값(2·짧은 길이/두 길이 합)이 기준 미만이면 비교하지 않는다
        final li = keys[i].length, lj = keys[j].length;
        if (2 * (li < lj ? li : lj) < threshold * (li + lj)) continue;
        if (!seenPairs.add((i, j))) continue;
        if (_dice(bigramsOf(i), bigramsOf(j)) < threshold) continue;
        if (hasDecision(groups[i], groups[j])) continue;
        result.add((groups[i], groups[j]));
      }
    }
  }
  return result;
}

Map<String, int> _bigrams(String s) {
  final map = <String, int>{};
  if (s.length < 2) {
    if (s.isNotEmpty) map[s] = 1;
    return map;
  }
  for (var i = 0; i < s.length - 1; i++) {
    final g = s.substring(i, i + 2);
    map[g] = (map[g] ?? 0) + 1;
  }
  return map;
}

/// 글자 쌍 겹침 비율(Sørensen–Dice)
double _dice(Map<String, int> a, Map<String, int> b) {
  final total =
      a.values.fold(0, (s, v) => s + v) + b.values.fold(0, (s, v) => s + v);
  if (total == 0) return 0;
  var common = 0;
  a.forEach((g, n) => common += n < (b[g] ?? 0) ? n : (b[g] ?? 0));
  return 2 * common / total;
}

// endregion
