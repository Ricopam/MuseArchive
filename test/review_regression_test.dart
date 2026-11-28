import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/domain/disc_layout.dart';
import 'package:my_album_app/domain/edition.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/services/spotify_playlist_service.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/selection_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

/// 격리 리뷰(2026-11-28)에서 찾은 결함의 재현 테스트
void main() {
  test('면만 적힌 2LP(Side A~D)는 두 장으로 나뉜다', () {
    final layout = layoutDiscs(
      [
        Track(title: 'Side A', isHeader: true),
        Track(title: '1'),
        Track(title: 'Side B', isHeader: true),
        Track(title: '2'),
        Track(title: 'Side C', isHeader: true),
        Track(title: '3'),
        Track(title: 'Disc 2 Side D', isHeader: true),
        Track(title: '4'),
      ],
      ['LP'],
    );
    expect(layout.sections.map((s) => s.discNumber), [1, 1, 2, 2]);
    expect(layout.composition, 'LP 2장');
    expect(layout.sections.expand((s) => s.tracks).map((t) => t.number), [
      'A1',
      'B1',
      'C1',
      'D1',
    ]);
  });

  test('모르는 판 종류 값만 있으면 구버전 두 스위치로 되돌아간다', () {
    final album = Album.fromMap({
      'title': 'x',
      'artists': ['a'],
      'editions': ['futureEdition'],
      'isLimited': true,
    });
    expect(album.editions, [Edition.limited]);
  });

  test('옮기기 되돌리기는 위치만 되돌리고 그 사이의 편집은 지킨다', () async {
    final repo = FakeAlbumRepository(
      albums: [
        Album(id: 'a', title: '원래 제목', artists: const ['x']),
      ],
    );
    final vm = SelectionViewModel(repo)..begin(initialId: 'a');
    await vm.moveSelected(repo.albums, toWishlist: true);
    // 알림이 떠 있는 동안 제목을 고쳤다
    await repo.update('a', repo.albums.single.copyWith(title: '고친 제목'));

    await vm.undoMove();
    expect(repo.albums.single.isWishlist, isFalse);
    expect(repo.albums.single.title, '고친 제목');
  });

  test('선택 상태가 정리된 뒤 되돌리기를 눌러도 오류가 나지 않는다', () async {
    final repo = FakeAlbumRepository(
      albums: [
        Album(id: 'a', title: 't', artists: const ['x']),
      ],
    );
    final vm = SelectionViewModel(repo)..begin(initialId: 'a');
    await vm.moveSelected(repo.albums, toWishlist: true);
    vm.dispose();
    await vm.undoMove();
    expect(repo.albums.single.isWishlist, isFalse);
  });

  test('사진을 바꾸거나 공연을 지우면 예전 사진 파일을 지운다', () async {
    final removed = <String>[];
    var n = 0;
    final vm = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
      persistPhoto: (src) async => 'concert_images/${n++}.jpg',
      removePhoto: (path) async => removed.add(path),
    );
    final c = await vm.create(
      name: '공연',
      artist: '',
      date: '',
      venue: '',
      songs: const [],
      photoSourcePath: 'a.jpg',
    );
    await vm.changePhoto(c.id, 'b.jpg');
    await vm.delete(c.id);
    expect(removed, ['concert_images/0.jpg', 'concert_images/1.jpg']);
  });

  test('Spotify 토큰 응답 형식이 깨지면 다시 로그인 안내로 바뀐다', () async {
    final service = SpotifyPlaylistService(
      clientIdProvider: () async => 'cid',
      loadToken: () async => null,
      saveToken: (_) async {},
      post: (uri, {headers, body}) async => http.Response('{"oops":1}', 200),
      authorizer: (url, redirect) async => redirect.replace(
        queryParameters: {'code': 'c', 'state': url.queryParameters['state']},
      ),
    );
    await expectLater(
      service.login(),
      throwsA(
        isA<SpotifyImportException>().having(
          (e) => e.kind,
          'kind',
          SpotifyImportErrorKind.needsLogin,
        ),
      ),
    );
  });
}
