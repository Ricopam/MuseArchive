import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/concerts/concert_detail_screen.dart';
import 'package:my_album_app/screens/concerts/concert_group_screen.dart';
import 'package:my_album_app/screens/concerts/concert_new_screen.dart';
import 'package:my_album_app/screens/concerts/concerts_screen.dart';
import 'package:my_album_app/screens/concerts/song_match_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/concert_groups_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

/// 폰 너비(393)와 글자 확대(1·2배)에서 공연 화면들이 넘치지 않는지(회귀 방지)
void main() {
  final album = Album(
    id: 'a',
    title: 'マジカルミライ 2024 OFFICIAL ALBUM 아주 긴 이름의 앨범 제목',
    artists: const ['初音ミク'],
    tracks: [
      Track(title: 'ブリキノダンス'),
      Track(title: 'Hand in Hand'),
    ],
  );
  final concert = Concert(
    id: 'c1',
    name: '매지컬미라이 2025 도쿄 공연 아주 긴 공연 이름',
    artist: '初音ミク',
    date: '2025-08-01',
    venue: '幕張メッセ 国際展示場 아주 긴 장소 이름',
    songs: [
      const ConcertSong(
        id: 's1',
        title: 'Buriki no Dance (otetsu cover) 아주 긴 곡 이름',
        link: SongLink(albumId: 'a', trackId: 't', trackTitle: 'ブリキノダンス'),
      ),
      const ConcertSong(id: 's2', title: 'Hiasobi'),
    ],
    source: ConcertSource.setlistFm,
    sourceUrl: 'https://www.setlist.fm/setlist/x.html',
    createdAt: DateTime(2026),
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('공연 화면들이 글자 $scale배에서 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final repo = FakeAlbumRepository(albums: [album]);
      final concerts = ConcertsViewModel(
        MemoryRecordStore<Concert>(
          fromMap: Concert.fromMap,
          toMap: (c) => c.toMap(),
          idOf: (c) => c.id,
        ),
      );
      await concerts.update(concert);
      final groups = ConcertGroupsViewModel(
        MemoryRecordStore<ConcertGroup>(
          fromMap: ConcertGroup.fromMap,
          toMap: (g) => g.toMap(),
          idOf: (g) => g.id,
        ),
      );
      final group = await groups.create('매지컬미라이 전체 아주 긴 그룹 이름', ['c1']);

      Future<void> render(Widget screen) async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<IAlbumRepository>.value(value: repo),
              ChangeNotifierProvider.value(value: HomeViewModel(repo)),
              ChangeNotifierProvider.value(value: concerts),
              ChangeNotifierProvider.value(value: groups),
            ],
            child: MaterialApp(theme: AppDesign.light, home: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$screen');
      }

      await render(const ConcertsScreen());
      await render(const ConcertDetailScreen(concertId: 'c1', justSaved: true));
      await render(ConcertGroupScreen(groupId: group.id));
      await render(SongMatchScreen(songs: concert.songs));
      await render(const ConcertNewScreen());
    });
  }
}
