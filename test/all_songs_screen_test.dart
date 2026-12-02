import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/song_identity.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/songs/all_songs_screen.dart';
import 'package:my_album_app/screens/songs/song_detail_screen.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/screens/detail_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/viewmodels/favorite_songs_viewmodel.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';
import 'package:my_album_app/widgets/favorite_mark.dart';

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

    // 곡 즐겨찾기(시안 songs--favorites·songs--menu·song-detail)
    Finder row(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(InkWell));
    Finder markIn(String title) =>
        find.descendant(of: row(title), matching: find.byType(FavoriteMark));

    Future<void> openFavorites(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(ChoiceChip, '즐겨찾기'));
      await tester.pumpAndSettle();
    }

    Future<void> longPressMenu(WidgetTester tester, String title) async {
      await tester.longPress(row(title).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('song-menu-favorite')));
      await tester.pumpAndSettle();
    }

    testWidgets('길게 눌러 즐겨찾기에 넣으면 줄에 별이 붙고 화면 읽기에도 즐겨찾기로 읽힌다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['First Song', 'Second Song']),
        ],
      );
      await pumpSongs(tester);
      expect(markIn('First Song'), findsNothing);

      await tester.longPress(row('First Song').first);
      await tester.pumpAndSettle();
      expect(find.text('즐겨찾기에 넣기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('song-menu-favorite')));
      await tester.pumpAndSettle();

      expect(markIn('First Song'), findsOneWidget);
      expect(markIn('Second Song'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('^First Song, 즐겨찾기, ')),
        findsOneWidget,
      );
    });

    testWidgets('즐겨찾기 칩은 즐겨찾은 곡만 보이고, 빼면 줄이 사라지며 되돌릴 수 있다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['First Song', 'Second Song']),
        ],
      );
      await pumpSongs(tester);
      await longPressMenu(tester, 'First Song');

      await openFavorites(tester);
      expect(find.text('First Song'), findsOneWidget);
      expect(find.text('Second Song'), findsNothing);
      expect(find.text('즐겨찾기 1곡 · 곡 2개 중'), findsOneWidget);
      // 모든 줄이 즐겨찾기라 별 표시는 생략한다
      expect(find.byType(FavoriteMark), findsNothing);

      await tester.longPress(row('First Song').first);
      await tester.pumpAndSettle();
      expect(find.text('즐겨찾기에서 빼기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('song-menu-favorite')));
      await tester.pumpAndSettle();
      expect(find.text('First Song'), findsNothing);
      expect(find.text('First Song 곡을 즐겨찾기에서 뺐어요'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(find.text('First Song'), findsOneWidget);
    });

    testWidgets('즐겨찾기가 없으면 넣는 방법을, 검색만 안 맞으면 검색어 지우기를 따로 안내한다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['First Song', 'Second Song']),
        ],
      );
      await pumpSongs(tester);
      await openFavorites(tester);
      expect(find.textContaining('아직 즐겨찾기한 곡이 없어요'), findsOneWidget);
      await tester.tap(find.text('모든 곡 보기'));
      await tester.pumpAndSettle();
      expect(find.text('Second Song'), findsOneWidget);

      await longPressMenu(tester, 'First Song');
      await openFavorites(tester);
      await tester.enterText(find.byType(CupertinoSearchTextField), 'Second');
      await tester.pumpAndSettle();
      expect(find.text('‘Second’와 맞는 즐겨찾기 곡이 없어요'), findsOneWidget);
      expect(find.textContaining('아직 즐겨찾기한 곡이 없어요'), findsNothing);

      await tester.tap(find.text('모든 곡에서 찾기'));
      await tester.pumpAndSettle();
      expect(find.text('Second Song'), findsOneWidget);
    });

    testWidgets('곡 화면의 별로 즐겨찾기를 켜고 끈다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['First Song']),
        ],
      );
      await pumpSongs(tester);
      await tester.tap(find.text('First Song'));
      await tester.pumpAndSettle();

      final star = find.byKey(const ValueKey('song-favorite'));
      expect(tester.widget<IconButton>(star).isSelected, isFalse);
      await tester.tap(star);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(star).isSelected, isTrue);
      expect(find.byTooltip('즐겨찾기에서 빼기'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(markIn('First Song'), findsOneWidget);
    });

    testWidgets('따로 본 곡은 즐겨찾기를 따라가지 않고, 되돌리면 함께 돌아온다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('g1', ['Duplicate Song']),
          album('g2', ['Duplicate Song (Live)']),
        ],
      );
      await pumpSongs(tester);
      await longPressMenu(tester, 'Duplicate Song');
      await tester.tap(find.text('Duplicate Song'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('곡 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이 곡 따로 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('따로 보기'));
      await tester.pumpAndSettle();

      final favorites = tester
          .element(find.byType(SongDetailScreen))
          .read<FavoriteSongsViewModel>();
      const live = SongRef(albumId: 'g2', trackId: 'g2-0');
      const original = SongRef(albumId: 'g1', trackId: 'g1-0');
      bool has(SongRef r) => favorites.isFavorite(
        groupSongs(
          [
            album('g1', ['Duplicate Song']),
            album('g2', ['Duplicate Song (Live)']),
          ],
          decisions: tester
              .element(find.byType(SongDetailScreen))
              .read<SongDecisionsViewModel>()
              .decisions,
        ).firstWhere((g) => g.contains(r)),
      );
      expect(has(original), isTrue);
      expect(has(live), isFalse);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(has(live), isTrue);
    });

    testWidgets('화면 읽기의 동작 목록에서 바로 즐겨찾기에 넣는다', (tester) async {
      repository = FakeAlbumRepository(
        albums: [
          album('a', ['First Song']),
        ],
      );
      await pumpSongs(tester);
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^First Song, ')),
      );
      final actions =
          node.getSemanticsData().customSemanticsActionIds ?? const [];
      final labels = [
        for (final id in actions) CustomSemanticsAction.getAction(id)?.label,
      ];
      expect(labels, contains('즐겨찾기에 넣기'));
      handle.dispose();
    });

    testWidgets('앨범 상세 수록곡에도 즐겨찾은 곡에 별이 보인다', (tester) async {
      final a = album('a', ['First Song', 'Second Song']);
      repository = FakeAlbumRepository(albums: [a]);
      await pumpSongs(tester);
      await longPressMenu(tester, 'Second Song');

      final context = tester.element(find.byType(AllSongsScreen));
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Provider<IAlbumRepository>.value(
            value: repository,
            child: DetailScreen(album: a),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.ancestor(
        of: find.text('Second Song').last,
        matching: find.byType(ListTile),
      );
      await tester.scrollUntilVisible(tile, 200);
      expect(
        find.descendant(of: tile, matching: find.byType(FavoriteMark)),
        findsOneWidget,
      );
      expect(context.read<FavoriteSongsViewModel>().isEmpty, isFalse);
    });
  });
}
