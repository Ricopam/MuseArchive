import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/screens/detail_screen.dart';
import 'package:my_album_app/screens/home_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'song_providers.dart';

Album album(String id, {bool wish = false}) =>
    Album(id: id, title: 'Album $id', artists: const ['A'], isWishlist: wish);

/// 생성자의 불러오기·설정 복원(비동기)이 끝날 때까지 기다린다
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

// 보관함 '최근에 본 앨범'(시안 home·wishlist): 마지막으로 연 앨범 기억
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('마지막으로 연 앨범은 보관함·위시리스트 따로 기억하고 다시 켜도 유지된다', () async {
    final repo = FakeAlbumRepository(
      albums: [album('c1'), album('c2'), album('w1', wish: true)],
    );
    final vm = HomeViewModel(repo);
    await settle();
    expect(vm.recentFor(AlbumView.collection), isNull);

    vm.markOpened(repo.albums[1]);
    vm.markOpened(repo.albums[2]);
    expect(vm.recentFor(AlbumView.collection)?.id, 'c2');
    expect(vm.recentFor(AlbumView.wishlist)?.id, 'w1');
    await settle();

    // 앱을 다시 켠 것처럼 새 뷰모델에서 복원
    final restarted = HomeViewModel(repo);
    await settle();
    expect(restarted.recentFor(AlbumView.collection)?.id, 'c2');
    expect(restarted.recentFor(AlbumView.wishlist)?.id, 'w1');
  });

  test('지워졌거나 다른 목록으로 옮겨진 앨범은 최근에 본 앨범이 아니다', () async {
    final repo = FakeAlbumRepository(albums: [album('c1'), album('c2')]);
    final vm = HomeViewModel(repo);
    await settle();
    vm.markOpened(repo.albums[1]);

    await repo.update('c2', album('c2', wish: true));
    await vm.loadAlbums();
    expect(vm.recentFor(AlbumView.collection), isNull, reason: '위시리스트로 옮김');

    vm.markOpened(repo.albums[0]);
    await repo.delete('c1');
    await vm.loadAlbums();
    expect(vm.recentFor(AlbumView.collection), isNull, reason: '지워짐');
  });

  testWidgets('격자 보기에서도 맨 위에 최근에 본 앨범 줄이 보인다', (tester) async {
    final repo = FakeAlbumRepository(albums: [album('c1'), album('c2')]);
    final vm = HomeViewModel(repo);
    await tester.runAsync(settle);
    vm.setViewMode(ViewMode.grid2);
    vm.markOpened(repo.albums[1]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: vm),
          ...songProviders(),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('최근에 본 앨범'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-recent-c2')), findsOneWidget);
  });

  testWidgets('목록 줄의 빈 곳(제목 오른쪽)을 눌러도 상세가 열린다(회귀)', (tester) async {
    // 휴대폰에서 줄의 글자가 없는 곳을 누르면 반응이 없던 결함
    final repo = FakeAlbumRepository(albums: [album('c1'), album('c2')]);
    final vm = HomeViewModel(repo);
    await tester.runAsync(settle);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: vm),
          ...songProviders(),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final row = tester.getRect(find.byKey(const ValueKey('album-row-c2')));
    // 제목(짧음)과 오른쪽 화살표 사이의 빈 곳
    await tester.tapAt(Offset(row.left + row.width * 0.7, row.center.dy));
    await tester.pumpAndSettle();
    expect(find.byType(DetailScreen), findsOneWidget);
  });
}
