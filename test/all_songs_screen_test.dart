import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/songs/all_songs_screen.dart';
import 'package:my_album_app/screens/songs/song_detail_screen.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';

import 'fakes.dart';
import 'song_providers.dart';

// S09: 모든 곡(시안 songs·song-detail·song-suggest·song-split, PRD 4.10)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('S09 AllSongsScreen', () {
    late FakeAlbumRepository repository;

    Future<void> pumpSongs(WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: songProviders(),
          child: MaterialApp(
            theme: AppDesign.light,
            home: AllSongsScreen(repository: repository),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Album album(
      String id,
      List<String> songs, {
      String artist = 'Same Artist',
      bool wish = false,
    }) => Album(
      id: id,
      title: 'Album $id',
      artists: [artist],
      isWishlist: wish,
      tracks: [
        for (var i = 0; i < songs.length; i++)
          Track(id: '$id-$i', title: songs[i]),
      ],
    );

    testWidgets('곡이 없으면 앨범 추가를 안내한다', (tester) async {
      repository = FakeAlbumRepository(albums: []);
      await pumpSongs(tester);
      expect(find.textContaining('아직 모인 곡이 없어요'), findsOneWidget);
      expect(find.text('앨범 추가'), findsOneWidget);
    });

    testWidgets('헤더 트랙은 제외하고 곡만 보인다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          Album(
            id: 'a1',
            title: 'Album One',
            artists: const ['Artist One'],
            tracks: [
              Track(id: 't1', title: 'First Song'),
              Track(id: 'h1', title: 'Disc 2', isHeader: true),
              Track(id: 't2', title: 'Second Song'),
            ],
          ),
        ],
      );
      await pumpSongs(tester);

      expect(find.text('First Song'), findsOneWidget);
      expect(find.text('Second Song'), findsOneWidget);
      expect(find.text('Disc 2'), findsNothing);
      expect(find.text('곡 2개 · 여러 앨범에 실린 곡 0개'), findsOneWidget);
    });

    testWidgets('위시리스트 곡도 보이고 위시리스트에만 칩으로 거른다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('w', ['Wish Song'], artist: 'Wish Artist', wish: true),
          album('o', ['Owned Song'], artist: 'Owned Artist'),
        ],
      );
      await pumpSongs(tester);
      expect(find.text('Wish Song'), findsOneWidget);
      expect(find.text('Owned Song'), findsOneWidget);
      expect(find.text('앨범 1장 · 위시 1'), findsOneWidget);

      await tester.tap(find.text('위시리스트에만'));
      await tester.pumpAndSettle();
      expect(find.text('Wish Song'), findsOneWidget);
      expect(find.text('Owned Song'), findsNothing);
    });

    testWidgets('검색어로 곡 제목과 아티스트를 거르고, 없으면 검색어 지우기를 안내한다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('s', [
            'Morning Light',
            'Evening Rain',
          ], artist: 'Search Artist'),
        ],
      );
      await pumpSongs(tester);

      await tester.enterText(find.byType(CupertinoSearchTextField), 'morning');
      await tester.pumpAndSettle();
      expect(find.text('Morning Light'), findsOneWidget);
      expect(find.text('Evening Rain'), findsNothing);

      await tester.enterText(
        find.byType(CupertinoSearchTextField),
        'search artist',
      );
      await tester.pumpAndSettle();
      expect(find.text('Evening Rain'), findsOneWidget);

      await tester.enterText(find.byType(CupertinoSearchTextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('‘zzz’ 검색 결과가 없어요'), findsOneWidget);
      await tester.tap(find.text('검색어 지우기'));
      await tester.pumpAndSettle();
      expect(find.text('Morning Light'), findsOneWidget);
    });

    testWidgets('같은 곡은 버전이 달라도 한 줄로 묶이고 앨범 수를 센다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('g1', ['Duplicate Song']),
          album('g2', ['Duplicate Song (Live)'], wish: true),
        ],
      );
      await pumpSongs(tester);

      expect(find.text('Duplicate Song'), findsOneWidget);
      expect(find.text('Same Artist · 버전 2'), findsOneWidget);
      expect(find.text('앨범 2장 · 보관함 1 · 위시 1'), findsOneWidget);
    });

    testWidgets('곡 상세는 버전별 수록 앨범을 보여 주고, 따로 보기 → 되돌리기가 동작한다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('g1', ['Duplicate Song']),
          album('g2', ['Duplicate Song (Live)']),
        ],
      );
      await pumpSongs(tester);
      await tester.tap(find.text('Duplicate Song'));
      await tester.pumpAndSettle();
      expect(find.byType(SongDetailScreen), findsOneWidget);
      expect(find.text('원곡 · 앨범 1장'), findsOneWidget);
      expect(find.text('Live · 앨범 1장'), findsOneWidget);

      await tester.tap(find.byTooltip('곡 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이 곡 따로 보기'));
      await tester.pumpAndSettle();
      expect(find.text('이 곡 따로 볼까요?'), findsOneWidget);
      await tester.tap(find.text('따로 보기'));
      await tester.pumpAndSettle();

      final decisions = tester
          .element(find.byType(SongDetailScreen))
          .read<SongDecisionsViewModel>();
      expect(decisions.decisions, hasLength(1));
      expect(find.text('Live · 앨범 1장'), findsNothing);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(decisions.decisions, isEmpty);
      expect(find.text('Live · 앨범 1장'), findsOneWidget);
    });

    testWidgets('비슷한 제목은 같은 곡 후보로 제안하고, 묶으면 한 줄이 된다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['Kaibutsu']),
          album('b', ['Kaibutsuu']),
        ],
      );
      await pumpSongs(tester);
      expect(find.text('같은 곡 후보 1쌍 확인하기'), findsOneWidget);

      await tester.tap(find.text('같은 곡 후보 1쌍 확인하기'));
      await tester.pumpAndSettle();
      expect(find.text('같은 곡일까요?'), findsOneWidget);
      await tester.tap(find.text('같은 곡으로 묶기'));
      await tester.pumpAndSettle();

      expect(find.text('같은 곡 후보 1쌍 확인하기'), findsNothing);
      expect(find.text('앨범 2장 · 보관함 2'), findsOneWidget);
    });

    testWidgets('곡 항목은 라벨 없는 중복 버튼 노드를 노출하지 않는다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a1', ['First Song'], artist: 'Artist One'),
          album('g1', ['Duplicate Song']),
          album('g2', ['Duplicate Song']),
        ],
      );
      await pumpSongs(tester);
      final handle = tester.ensureSemantics();
      await tester.pump();

      const labels = [
        'First Song, 앨범 1장 · 보관함 1',
        'Duplicate Song, 앨범 2장 · 보관함 2',
      ];
      var unlabeledButtons = 0;
      void walk(SemanticsNode node) {
        final data = node.getSemanticsData();
        if (data.flagsCollection.isButton && data.label.isEmpty) {
          unlabeledButtons++;
        }
        node.visitChildren((SemanticsNode child) {
          walk(child);
          return true;
        });
      }

      for (final label in labels) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
        walk(tester.getSemantics(find.bySemanticsLabel(label)));
      }
      expect(unlabeledButtons, 0);
      handle.dispose();
    });
  });
}
