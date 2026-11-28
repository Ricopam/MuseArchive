import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/artists/artists_screen.dart';
import 'package:my_album_app/screens/songs/all_songs_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'song_providers.dart';

Album album(
  String id,
  List<String> artists, {
  List<String> songs = const [],
  bool wish = false,
}) => Album(
  id: id,
  title: 'Album $id',
  artists: artists,
  isWishlist: wish,
  tracks: [
    for (var i = 0; i < songs.length; i++) Track(id: '$id-$i', title: songs[i]),
  ],
);

// 시안 artists·artist-songs·categories 아티스트 묶음(PRD 4.11)
void main() {
  late FakeAlbumRepository repo;

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<Concert> concerts = const [],
  }) async {
    final vm = HomeViewModel(repo);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: vm),
          ...songProviders(concerts: concerts),
        ],
        child: MaterialApp(theme: AppDesign.light, home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('아티스트가 없으면 앨범 추가를 안내한다', (tester) async {
    repo = FakeAlbumRepository(albums: []);
    await pump(tester, const ArtistsScreen());
    expect(find.textContaining('아직 아티스트가 없어요'), findsOneWidget);
  });

  testWidgets('앨범 많은 순으로 보이고, 별명으로 찾고, 위시리스트에만 있으면 알려 준다', (tester) async {
    repo = FakeAlbumRepository(
      albums: [
        album('a', ['YOASOBI'], songs: ['夜に駆ける']),
        album('b', ['YOASOBI'], wish: true),
        album('c', ['Aimer'], wish: true),
      ],
      artists: [
        Artist(name: 'YOASOBI', aliases: ['요아소비']),
      ],
    );
    await pump(tester, const ArtistsScreen());

    expect(find.text('2명 · 앨범 3장 · 앨범 많은 순'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('YOASOBI')).dy,
      lessThan(tester.getTopLeft(find.text('Aimer')).dy),
    );
    expect(find.text('앨범 2장 · 보관함 1 · 위시 1'), findsOneWidget);
    expect(find.text('위시리스트에만 있어요'), findsOneWidget);

    await tester.enterText(find.byType(CupertinoSearchTextField), '요아');
    await tester.pumpAndSettle();
    expect(find.text('YOASOBI'), findsOneWidget);
    expect(find.text('Aimer'), findsNothing);

    await tester.enterText(find.byType(CupertinoSearchTextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('‘zzz’ 아티스트가 없어요'), findsOneWidget);
  });

  testWidgets('아티스트별 내 곡은 참여한 앨범 곡도 넣고, 공연 켜짐 칩으로 거른다', (tester) async {
    repo = FakeAlbumRepository(
      albums: [
        album('own', ['YOASOBI'], songs: ['群青', 'ハルジオン']),
        album('va', ['Various Artists', 'YOASOBI'], songs: ['アイドル']),
        album('other', ['Aimer'], songs: ['残響散歌']),
      ],
    );
    final concert = Concert(
      id: 'c1',
      name: '도쿄 공연',
      artist: 'YOASOBI',
      date: '2026-04-05',
      venue: '',
      source: ConcertSource.manual,
      createdAt: DateTime(2026),
      songs: const [
        ConcertSong(
          id: 's1',
          title: 'Gunjou',
          link: SongLink(albumId: 'own', trackId: 'own-0', trackTitle: '群青'),
        ),
      ],
    );
    await pump(
      tester,
      AllSongsScreen(repository: repo, artistName: 'YOASOBI'),
      concerts: [concert],
    );

    expect(find.text('YOASOBI의 내 곡'), findsWidgets);
    expect(find.text('アイドル'), findsOneWidget);
    expect(find.text('残響散歌'), findsNothing);
    expect(find.text('보관함'), findsOneWidget, reason: '아티스트 칩');

    await tester.tap(find.text('공연 켜짐'));
    await tester.pumpAndSettle();
    expect(find.text('群青'), findsOneWidget);
    expect(find.text('ハルジオン'), findsNothing);
  });
}
