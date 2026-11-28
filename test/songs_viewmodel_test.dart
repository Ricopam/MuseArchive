import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/viewmodels/album_links_viewmodel.dart';
import 'package:my_album_app/viewmodels/artists_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';
import 'package:my_album_app/viewmodels/songs_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

Album album(String id, List<String> artists, List<String> songs) => Album(
  id: id,
  title: 'Album $id',
  artists: artists,
  tracks: [
    for (var i = 0; i < songs.length; i++) Track(id: '$id-$i', title: songs[i]),
  ],
);

SongDecisionsViewModel decisionsVm() => SongDecisionsViewModel(
  MemoryRecordStore<SongDecision>(
    fromMap: SongDecision.fromMap,
    toMap: (d) => d.toMap(),
    idOf: (d) => d.id,
  ),
);

AlbumLinksViewModel linksVm() => AlbumLinksViewModel(
  MemoryRecordStore<AlbumLink>(
    fromMap: AlbumLink.fromMap,
    toMap: (l) => l.toMap(),
    idOf: (l) => l.id,
  ),
);

// 격리 리뷰(2026-11-29)에서 확인한 결함의 회귀 테스트
void main() {
  test('대표 곡의 앨범을 지워도 곡 상세는 남은 곡으로 같은 묶음을 따라간다', () async {
    final repo = FakeAlbumRepository(
      albums: [
        album('lead', ['YOASOBI'], ['群青']),
        album('rest', ['YOASOBI'], ['群青']),
      ],
    );
    final vm = SongsViewModel(repo, decisionsVm(), linksVm());
    await vm.load();
    final refs = [for (final e in vm.groups.single.entries) e.ref];

    await repo.delete('lead');
    await vm.load();
    final group = vm.groupContainingAny(refs);
    expect(group, isNotNull);
    expect(group!.albumCount, 1);
    vm.dispose();
  });

  test('아티스트별 내 곡도 전체 묶음 기준이라 아티스트 상세와 앨범 수가 같다', () async {
    // X[A], Y[A,B], Z[B]에 같은 곡: A의 곡은 Z까지 3장으로 센다(상세와 같은 기준)
    final repo = FakeAlbumRepository(
      albums: [
        album('x', ['A'], ['Song']),
        album('y', ['A', 'B'], ['Song']),
        album('z', ['B'], ['Song']),
        album('other', ['C'], ['Other']),
      ],
    );
    final vm = SongsViewModel(repo, decisionsVm(), linksVm(), artistName: 'A');
    await vm.load();
    expect(vm.groups, hasLength(1));
    expect(vm.groups.single.albumCount, 3);
    vm.dispose();
  });

  test('불러오는 도중 화면이 닫혀도 정리된 뒤에 알리지 않는다', () async {
    final repo = FakeAlbumRepository(
      albums: [
        album('a', ['A'], ['Song']),
      ],
    );
    final vm = SongsViewModel(repo, decisionsVm(), linksVm());
    final loading = vm.load();
    vm.dispose();
    await expectLater(loading, completes);
  });

  test('홈의 검색어처럼 앨범과 무관한 변화에는 아티스트 요약을 다시 만들지 않는다', () async {
    final repo = FakeAlbumRepository(
      albums: [
        album('a', ['A'], ['Song']),
      ],
    );
    final home = HomeViewModel(repo);
    await home.loadAlbums();
    final artists = ArtistsViewModel(repo, home, decisionsVm(), linksVm());
    final before = artists.all;

    home.setSearchQuery('zzz');
    expect(identical(artists.all, before), isTrue);

    await repo.add(album('b', ['B'], ['Other']));
    await home.loadAlbums();
    expect(identical(artists.all, before), isFalse);
    expect(artists.all, hasLength(2));
    artists.dispose();
  });
}
