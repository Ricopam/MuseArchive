import '../models/album.dart';
import 'edition.dart';
import 'media.dart';

/// 자동 묶음 기준. 저장된 앨범 정보로만 계산하고 저장 데이터는 바꾸지 않는다(PRD 4.2).
enum CategoryAxis {
  format('포맷'),
  genre('장르'),
  style('스타일'),
  recordLabel('레이블'),
  year('발매 연도'),
  edition('판 종류');

  const CategoryAxis(this.label);
  final String label;
}

/// 묶음 하나: 이름과 들어 있는 앨범(입력 순서 유지)
class CategoryGroup {
  const CategoryGroup({required this.name, required this.albums});
  final String name;
  final List<Album> albums;
  int get count => albums.length;
}

/// 정보가 없는 앨범을 모으는 묶음 이름
const String unknownGroupName = '정보 없음';

/// 판 종류가 없는 앨범 묶음 이름
const String standardEditionName = '통상판';

/// 앨범을 [axis] 기준으로 묶는다. 한 앨범이 여러 값을 가지면 각 묶음에 모두 들어간다.
///
/// 정렬: 포맷은 LP·CD·DVD·Blu-ray 순, 발매 연도는 최신순, 판 종류는 정의 순,
/// 그 밖은 장수 많은 순 → 이름순. '정보 없음'은 항상 맨 끝.
/// 시간 복잡도 O(앨범 수 × 앨범당 값 수).
List<CategoryGroup> groupAlbums(List<Album> albums, CategoryAxis axis) {
  final buckets = <String, List<Album>>{};
  for (final album in albums) {
    final keys = _keysOf(album, axis);
    for (final key in keys.isEmpty ? const [unknownGroupName] : keys) {
      buckets.putIfAbsent(key, () => []).add(album);
    }
  }

  final groups = [
    for (final e in buckets.entries)
      CategoryGroup(name: e.key, albums: List.unmodifiable(e.value)),
  ];
  groups.sort((a, b) => _compare(axis, a, b));
  return groups;
}

/// 한 묶음 이름에 속한 앨범만 고른다(묶음 상세 화면용)
List<Album> albumsInGroup(List<Album> albums, CategoryAxis axis, String name) =>
    albums.where((a) {
      final keys = _keysOf(a, axis);
      return keys.isEmpty ? name == unknownGroupName : keys.contains(name);
    }).toList();

Set<String> _keysOf(Album album, CategoryAxis axis) {
  Set<String> clean(Iterable<String> values) =>
      values.map((v) => v.trim()).where((v) => v.isNotEmpty).toSet();

  switch (axis) {
    case CategoryAxis.format:
      final media = Medium.allOf(album.formats).map((m) => m.label);
      // 네 매체로 맞출 수 없는 포맷은 원문 그대로 묶는다
      final others = album.formats.where((f) => Medium.of(f) == null);
      return clean([...media, ...others]);
    case CategoryAxis.genre:
      return clean(album.genres);
    case CategoryAxis.style:
      return clean(album.styles);
    case CategoryAxis.recordLabel:
      return clean(album.labels);
    case CategoryAxis.year:
      final year = album.releaseDate.date?.year;
      return year == null ? {} : {'$year'};
    case CategoryAxis.edition:
      return album.editions.isEmpty
          ? {standardEditionName}
          : album.editions.map((e) => e.label).toSet();
  }
}

int _compare(CategoryAxis axis, CategoryGroup a, CategoryGroup b) {
  final aUnknown = a.name == unknownGroupName;
  final bUnknown = b.name == unknownGroupName;
  if (aUnknown != bUnknown) return aUnknown ? 1 : -1;

  switch (axis) {
    case CategoryAxis.format:
      final ai = Medium.values.indexWhere((m) => m.label == a.name);
      final bi = Medium.values.indexWhere((m) => m.label == b.name);
      if (ai != bi) {
        if (ai < 0) return 1;
        if (bi < 0) return -1;
        return ai.compareTo(bi);
      }
    case CategoryAxis.year:
      return b.name.compareTo(a.name);
    case CategoryAxis.edition:
      int order(String name) {
        final i = Edition.values.indexWhere((e) => e.label == name);
        return i < 0 ? Edition.values.length : i;
      }
      return order(a.name).compareTo(order(b.name));
    case CategoryAxis.genre:
    case CategoryAxis.style:
    case CategoryAxis.recordLabel:
      break;
  }
  final byCount = b.count.compareTo(a.count);
  return byCount != 0 ? byCount : a.name.compareTo(b.name);
}
