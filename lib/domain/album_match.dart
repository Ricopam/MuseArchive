import '../models/album.dart';
import 'media.dart';

final _bracketed = RegExp(r'[\(\[（［【「『〈《][^\)\]）］】」』〉》]*[\)\]）］】」』〉》]');
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// 같은 앨범 판정용 제목 키: 괄호 속 판 표기(Limited Edition·初回限定盤 등)와
/// 기호·공백·대소문자를 지운다. 숫자는 남겨 'THE BOOK'과 'THE BOOK 3'을 구분한다.
String sameAlbumKey(String title) =>
    title.replaceAll(_bracketed, '').toLowerCase().replaceAll(_nonWord, '');

String _artistKey(String artist) =>
    artist.toLowerCase().replaceAll(_nonWord, '');

/// 같은 앨범으로 보이는 다른 판 후보. 제목 키가 같고 아티스트가 하나 이상 겹친다.
/// 자동으로 묶지 않고 사용자 승인을 받는 데만 쓴다(PRD 4.3).
List<Album> findSameAlbumCandidates(Album target, Iterable<Album> albums) {
  final key = sameAlbumKey(target.title);
  if (key.isEmpty) return const [];
  final artists = target.artists
      .map(_artistKey)
      .where((a) => a.isNotEmpty)
      .toSet();
  return albums
      .where(
        (a) =>
            a.id != target.id &&
            sameAlbumKey(a.title) == key &&
            a.artists.map(_artistKey).any(artists.contains),
      )
      .toList();
}

/// 묶인 판 여러 장을 카드 한 장으로 보일 때의 요약(예: 'CD·LP 2장')
String stackSummary(List<Album> albums) {
  final media = Medium.allOf(albums.expand((a) => a.formats));
  final names = media.map((m) => m.label).join('·');
  return names.isEmpty ? '${albums.length}장' : '$names ${albums.length}장';
}

/// 목록의 한 칸: 대표 앨범 + 같은 묶음의 다른 판(없으면 빈 목록)
class AlbumStack {
  const AlbumStack(this.representative, this.members);
  final Album representative;

  /// 대표 포함 전체 판(목록 순서)
  final List<Album> members;
  bool get isStacked => members.length > 1;
}

/// 묶음 연결대로 목록을 접는다. 묶음의 첫 판 자리에 카드 한 장만 두고 순서는 유지한다.
/// 같은 목록(보관함 또는 위시리스트) 안에 두 장 이상 있을 때만 접는다.
List<AlbumStack> stackLinkedAlbums(
  List<Album> albums,
  String? Function(String albumId) linkIdOf,
) {
  final byLink = <String, List<Album>>{};
  for (final a in albums) {
    final linkId = linkIdOf(a.id);
    if (linkId != null) byLink.putIfAbsent(linkId, () => []).add(a);
  }
  final placed = <String>{};
  final result = <AlbumStack>[];
  for (final a in albums) {
    final linkId = linkIdOf(a.id);
    final members = linkId == null ? null : byLink[linkId];
    if (members == null || members.length < 2) {
      result.add(AlbumStack(a, [a]));
    } else if (placed.add(linkId!)) {
      result.add(AlbumStack(a, members));
    }
  }
  return result;
}
