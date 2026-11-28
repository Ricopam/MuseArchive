import '../models/track.dart';
import 'media.dart';

/// 수록곡 한 줄: 화면에 보일 번호(1, 2 / A1, B2)와 곡
class NumberedTrack {
  const NumberedTrack(this.number, this.track);
  final String number;
  final Track track;
}

/// 디스크 안의 묶음 하나. LP는 면(Side A·B)마다 하나씩 생긴다.
class DiscSection {
  const DiscSection({
    required this.discNumber,
    required this.medium,
    required this.side,
    required this.tracks,
  });

  final int discNumber;
  final Medium? medium;

  /// LP 면 글자(A·B·C…). LP가 아니면 null.
  final String? side;
  final List<NumberedTrack> tracks;

  /// 머리 행 이름(예: 'Disc 1 · CD', 'Disc 2 · LP Side C')
  String get title {
    final mediumText = medium == null ? '' : ' · ${medium!.label}';
    final sideText = side == null ? '' : ' Side $side';
    return 'Disc $discNumber$mediumText$sideText';
  }
}

/// 수록곡을 디스크·면 단위로 나누고 번호를 다시 매긴 결과
class DiscLayout {
  const DiscLayout(this.sections);

  final List<DiscSection> sections;

  /// 매체별 장수 요약(예: 'CD 1장 + Blu-ray 1장'). 디스크가 없으면 빈 문자열.
  String get composition {
    final counts = <Medium, Set<int>>{};
    final unknownDiscs = <int>{};
    for (final s in sections) {
      if (s.medium == null) {
        unknownDiscs.add(s.discNumber);
      } else {
        counts.putIfAbsent(s.medium!, () => {}).add(s.discNumber);
      }
    }
    final parts = [
      for (final m in Medium.values)
        if (counts[m] != null) '${m.label} ${counts[m]!.length}장',
    ];
    if (parts.isEmpty && unknownDiscs.isNotEmpty) {
      parts.add('${unknownDiscs.length}장');
    }
    return parts.join(' + ');
  }

  bool get hasMultipleDiscs =>
      sections.map((s) => s.discNumber).toSet().length > 1;
}

final _discMediumPattern = RegExp(
  r'\b(lp|vinyl|cd|dvd|blu-?ray|bd)\b',
  caseSensitive: false,
);
final _sidePattern = RegExp(
  r'side\s*([a-z])\b|([a-z])\s*面',
  caseSensitive: false,
);

/// 기존 저장 형식(디스크 머리 행 isHeader가 섞인 트랙 목록)에서 디스크 구성을 계산한다.
///
/// - 머리 행이 없으면 디스크 1장으로 본다.
/// - 머리 행 이름에 매체가 있으면 그것을, 없으면 앨범 포맷으로 추정한다
///   (포맷 매체 수와 디스크 수가 같으면 순서대로, 매체가 하나면 모든 디스크에).
/// - 곡 번호는 디스크마다 1부터. LP는 면 글자+순번(A1, B1)이며,
///   면 정보가 없으면 디스크의 앞 절반을 앞면, 뒤 절반을 뒷면으로 나눈다.
/// - 저장 형식은 바꾸지 않는다(PRD 4.7).
DiscLayout layoutDiscs(List<Track> tracks, List<String> formats) {
  final groups = _splitByHeader(tracks);
  if (groups.isEmpty) return const DiscLayout([]);

  final albumMedia = Medium.allOf(formats);
  final sections = <DiscSection>[];
  var discNumber = 0;
  var lpDiscOrdinal = 0;

  for (var i = 0; i < groups.length; i++) {
    final group = groups[i];
    final explicitSide = _sideOf(group.header);
    // 'Side B'처럼 매체 없이 면만 적힌 머리 행은 앞 LP를 잇는다.
    // 같은 장의 면(A·B, C·D …)이면 같은 디스크, 다음 짝이면 다음 디스크다.
    final followsLp =
        explicitSide != null &&
        sections.isNotEmpty &&
        _mediumOf(group.header) == null &&
        sections.last.medium == Medium.lp;
    final previousSide = followsLp ? sections.last.side : null;
    final continuesPreviousDisc =
        previousSide != null &&
        _sidePair(explicitSide!) == _sidePair(previousSide);
    if (!continuesPreviousDisc) discNumber++;

    final medium = followsLp
        ? Medium.lp
        : (_mediumOf(group.header) ??
              _guessMedium(albumMedia, discNumber - 1, groups.length));

    if (medium == Medium.lp && explicitSide == null) {
      lpDiscOrdinal++;
      sections.addAll(_splitIntoSides(group.tracks, discNumber, lpDiscOrdinal));
      continue;
    }

    sections.add(
      DiscSection(
        discNumber: discNumber,
        medium: medium,
        side: medium == Medium.lp ? explicitSide : null,
        tracks: _number(
          group.tracks,
          prefix: medium == Medium.lp ? explicitSide : null,
        ),
      ),
    );
  }
  return DiscLayout(sections);
}

class _Group {
  _Group(this.header);
  final String? header;
  final List<Track> tracks = [];
}

List<_Group> _splitByHeader(List<Track> tracks) {
  final groups = <_Group>[];
  for (final t in tracks) {
    if (t.isHeader) {
      groups.add(_Group(t.title));
    } else {
      if (groups.isEmpty) groups.add(_Group(null));
      groups.last.tracks.add(t);
    }
  }
  // 곡 없는 머리 행만 있는 디스크는 표시하지 않는다
  return groups.where((g) => g.tracks.isNotEmpty).toList();
}

Medium? _mediumOf(String? header) {
  if (header == null) return null;
  final match = _discMediumPattern.firstMatch(header);
  if (match == null) return null;
  final word = match.group(1)!.toLowerCase();
  return word == 'bd' ? Medium.bluray : Medium.of(word);
}

/// 면 글자의 장 번호(A·B → 0, C·D → 1 …)
int _sidePair(String side) => (side.codeUnitAt(0) - 'A'.codeUnitAt(0)) ~/ 2;

String? _sideOf(String? header) {
  if (header == null) return null;
  final match = _sidePattern.firstMatch(header);
  final letter = match?.group(1) ?? match?.group(2);
  return letter?.toUpperCase();
}

Medium? _guessMedium(List<Medium> albumMedia, int discIndex, int discCount) {
  if (albumMedia.length == 1) return albumMedia.first;
  if (albumMedia.length == discCount && discIndex < albumMedia.length) {
    return albumMedia[discIndex];
  }
  return null;
}

/// 면 정보 없는 LP 한 장을 앞·뒷면으로 나눈다(두 번째 장은 C·D)
List<DiscSection> _splitIntoSides(
  List<Track> tracks,
  int discNumber,
  int lpOrdinal,
) {
  final front = String.fromCharCode('A'.codeUnitAt(0) + (lpOrdinal - 1) * 2);
  final back = String.fromCharCode(front.codeUnitAt(0) + 1);
  final half = (tracks.length + 1) ~/ 2;
  return [
    DiscSection(
      discNumber: discNumber,
      medium: Medium.lp,
      side: front,
      tracks: _number(tracks.sublist(0, half), prefix: front),
    ),
    if (tracks.length > half)
      DiscSection(
        discNumber: discNumber,
        medium: Medium.lp,
        side: back,
        tracks: _number(tracks.sublist(half), prefix: back),
      ),
  ];
}

List<NumberedTrack> _number(List<Track> tracks, {String? prefix}) => [
  for (var i = 0; i < tracks.length; i++)
    NumberedTrack('${prefix ?? ''}${i + 1}', tracks[i]),
];
