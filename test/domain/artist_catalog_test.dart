import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/domain/artist_catalog.dart';
import 'package:my_album_app/domain/song_identity.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/models/track.dart';

Album album(
  String id,
  List<String> artists, {
  List<String> songs = const [],
  List<String> formats = const [],
  bool wish = false,
  String? cover,
}) => Album(
  id: id,
  title: 'Album $id',
  artists: artists,
  formats: formats,
  isWishlist: wish,
  imagePath: cover,
  tracks: [
    for (var i = 0; i < songs.length; i++) Track(id: '$id-$i', title: songs[i]),
  ],
);

List<ArtistSummary> summarize(
  List<Album> albums, {
  List<Artist> records = const [],
}) => summarizeArtists(albums, groupSongs(albums), records: records);

ArtistSummary of(List<ArtistSummary> list, String name) =>
    list.firstWhere((a) => a.name == name);

void main() {
  test('아티스트 목록 첫 번째면 직접 낸 앨범, 그 밖이면 참여한 앨범', () {
    final list = summarize([
      album('own', ['YOASOBI']),
      album('feat', ['Ayase', 'YOASOBI']),
      album('va', ['Various Artists', 'YOASOBI']),
    ]);
    final y = of(list, 'YOASOBI');
    expect(y.own.map((a) => a.id), ['own']);
    expect(y.appearsOn.map((a) => a.id), ['feat', 'va']);
    expect(list.map((a) => a.name), isNot(contains('Various Artists')));
  });

  test('포맷 정보에 Single·EP·Compilation이 있을 때만 싱글·EP로 나눈다', () {
    expect(isSingleOrEp(album('a', ['X'], formats: ['CD', 'Single'])), isTrue);
    expect(
      isSingleOrEp(album('b', ['X'], formats: ['Vinyl, 12", EP'])),
      isTrue,
    );
    expect(
      isSingleOrEp(album('c', ['X'], formats: ['CD, Compilation'])),
      isTrue,
    );
    expect(isSingleOrEp(album('d', ['X'], formats: ['CD, Album'])), isFalse);
    expect(isSingleOrEp(album('e', ['X'])), isFalse, reason: '정보 없으면 앨범');
    expect(
      isSingleOrEp(album('f', ['X'], formats: ['Deep Purple LP'])),
      isFalse,
    );
  });

  test('보관함·위시 수와 위시리스트에만 있는 아티스트', () {
    final list = summarize([
      album('a', ['YOASOBI']),
      album('b', ['YOASOBI'], wish: true),
      album('c', ['Aimer'], wish: true),
    ]);
    expect(of(list, 'YOASOBI').collectionCount, 1);
    expect(of(list, 'YOASOBI').wishlistCount, 1);
    expect(of(list, 'Aimer').isWishlistOnly, isTrue);
    expect(list.first.name, 'YOASOBI', reason: '앨범 많은 순');
  });

  test('대표 사진은 직접 고른 사진 → 보관함 커버 → 아무 커버 순', () {
    final albums = [
      album('w', ['YOASOBI'], wish: true, cover: 'wish.jpg'),
      album('c', ['YOASOBI'], cover: 'own.jpg'),
    ];
    expect(of(summarize(albums), 'YOASOBI').coverPath, 'own.jpg');
    expect(
      of(
        summarize(
          albums,
          records: [Artist(name: 'YOASOBI', imagePath: 'me.jpg')],
        ),
        'YOASOBI',
      ).coverPath,
      'me.jpg',
    );
  });

  test('많이 가진 곡은 실린 앨범 수 순이고 내 곡은 참여한 앨범 곡도 포함한다', () {
    final list = summarize([
      album('cd', ['YOASOBI'], songs: ['夜に駆ける', '群青']),
      album('lp', ['YOASOBI'], songs: ['夜に駆ける']),
      album('va', ['Various Artists', 'YOASOBI'], songs: ['アイドル']),
    ]);
    final y = of(list, 'YOASOBI');
    expect(y.songGroups, hasLength(3));
    expect(y.topSongs(2).first.title, '夜に駆ける', reason: '앨범 2장으로 1위');
    expect(y.topSongs(2), hasLength(2));
  });

  test('이름·별명으로 찾고, 소속 그룹으로 멤버를 찾는다', () {
    final records = [
      Artist(name: 'YOASOBI', aliases: ['요아소비']),
      Artist(name: 'Ayase', groups: ['YOASOBI']),
      Artist(name: '幾田りら', groups: ['YOASOBI']),
    ];
    final y = of(
      summarize([
        album('a', ['YOASOBI']),
      ], records: records),
      'YOASOBI',
    );
    expect(y.matches('요아'), isTrue);
    expect(y.matches('yoa'), isTrue);
    expect(y.matches('zzz'), isFalse);
    expect(membersOf('YOASOBI', records), ['Ayase', '幾田りら']);
  });

  test('앨범 1,000장 아티스트 요약이 50ms 이하(단독 측정 기준)', () {
    final albums = [
      for (var a = 0; a < 1000; a++)
        album(
          'a$a',
          ['Artist ${a % 120}', if (a.isEven) 'Guest ${a % 7}'],
          songs: [for (var t = 0; t < 12; t++) 'Song ${a % 120}-${t % 40}'],
          formats: [a % 5 == 0 ? 'CD, Single' : 'CD, Album'],
        ),
    ];
    final groups = groupSongs(albums);
    summarizeArtists(albums, groups);
    var best = 1 << 30;
    for (var i = 0; i < 10; i++) {
      final sw = Stopwatch()..start();
      final list = summarizeArtists(albums, groups);
      for (final s in list) {
        s.topSongs();
        s.ownSingles;
      }
      sw.stop();
      if (sw.elapsedMilliseconds < best) best = sw.elapsedMilliseconds;
    }
    // ignore: avoid_print
    print('아티스트 요약 1,000장 10회 최솟값 ${best}ms');
    // 단독 목표 50ms. 전체 병렬 실행 부하를 감안해 구조적 회귀만 잡는 상한을 둔다
    expect(best, lessThanOrEqualTo(100));
  });
}
