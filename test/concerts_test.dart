import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/unlock.dart';
import 'package:my_album_app/domain/song_album_candidates.dart';
import 'package:my_album_app/services/discogs_service.dart';
import 'package:my_album_app/services/musicbrainz_service.dart';
import 'package:my_album_app/services/song_album_finder.dart';
import 'package:my_album_app/services/spotify_service.dart';
import 'package:my_album_app/services/vocadb_service.dart';
import 'package:my_album_app/viewmodels/album_form_viewmodel.dart';
import 'package:my_album_app/viewmodels/album_name_search_viewmodel.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/concerts/concert_detail_screen.dart';
import 'package:my_album_app/screens/concerts/concert_new_screen.dart';
import 'package:my_album_app/screens/concerts/concerts_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/utils/korean_search_utils.dart';
import 'package:my_album_app/viewmodels/concert_groups_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

Album album(String id, List<String> songs, {bool wish = false}) => Album(
  id: id,
  title: 'Album $id',
  artists: const ['YOASOBI'],
  isWishlist: wish,
  tracks: [for (final s in songs) Track(title: s)],
);

ConcertsViewModel concertsVm() => ConcertsViewModel(
  MemoryRecordStore<Concert>(
    fromMap: Concert.fromMap,
    toMap: (c) => c.toMap(),
    idOf: (c) => c.id,
  ),
  persistPhoto: (src) async => 'saved/$src',
);

void main() {
  group('해금 판정', () {
    test('곡 키는 괄호 표기·feat.·기호·대소문자를 무시한다', () {
      expect(songKey('夜に駆ける (Live)'), songKey('夜に駆ける'));
      expect(songKey('Idol feat. Someone'), songKey('IDOL'));
      expect(songKey('Hand in Hand (otetsu cover)'), songKey('hand-in-hand'));
    });

    test('연결된 곡이 보관함에 있으면 켜짐, 위시리스트에만 있으면 반쯤, 없으면 꺼짐', () {
      final index = SongIndex([
        album('book', ['夜に駆ける']),
        album('book3', ['アイドル'], wish: true),
        album('single', ['夜に駆ける'], wish: true),
      ]);
      expect(index.stateFor('夜に駆ける'), UnlockState.on);
      expect(index.stateFor('アイドル'), UnlockState.half);
      expect(index.stateFor('UNDEAD'), UnlockState.off);
      expect(index.stateFor(null), UnlockState.off);
      expect(index.albumsFor('夜に駆ける').first.id, 'book');
    });

    test('진행도 요약', () {
      final s = UnlockSummary.of([
        UnlockState.on,
        UnlockState.half,
        UnlockState.off,
        UnlockState.on,
      ]);
      expect([s.on, s.half, s.off, s.total], [2, 1, 1, 4]);
    });
  });

  test('앨범 1,000장(곡 12,000개) 색인 + 공연 50곳 × 20곡 판정이 50ms 안에 끝난다', () {
    final albums = [
      for (var i = 0; i < 1000; i++)
        album('$i', [for (var t = 0; t < 12; t++) 'Song $i-$t'], wish: i.isOdd),
    ];
    final links = [
      for (var c = 0; c < 50; c++)
        [for (var t = 0; t < 20; t++) 'Song ${(c * 20 + t) % 1000}-${t % 12}'],
    ];
    // 병렬 테스트 부하로 한 번 측정은 흔들리므로 5번 중 가장 짧은 값으로 판정한다
    var best = 1 << 30;
    for (var run = 0; run < 5; run++) {
      final watch = Stopwatch()..start();
      final index = SongIndex(albums);
      for (final concert in links) {
        UnlockSummary.of(concert.map(index.stateFor));
      }
      watch.stop();
      if (watch.elapsedMilliseconds < best) best = watch.elapsedMilliseconds;
    }
    debugPrint('해금 색인+판정(5회 중 최솟값): ${best}ms');
    expect(best, lessThan(50));
  });

  group('ConcertsViewModel', () {
    test('한 줄에 한 곡: 빈 줄과 앞 번호를 버린다', () {
      final songs = ConcertsViewModel.songsFromLines(
        '1. 夜に駆ける\n\n2) 群青\n  アンコール  ',
      );
      expect(songs.map((s) => s.title), ['夜に駆ける', '群青', 'アンコール']);
    });

    test('제목 키가 같은 내 곡을 미리 연결하고 로마자 제목은 비워 둔다', () {
      final index = SongIndex([
        album('book', ['群青']),
      ]);
      final songs = ConcertsViewModel.suggestLinks(
        ConcertsViewModel.songsFromLines('群青\nYoru ni Kakeru'),
        index,
      );
      expect(songs[0].link?.albumId, 'book');
      expect(songs[1].link, isNull);
    });

    test('저장·사진 복사·삭제와 저장 형식 왕복', () async {
      final vm = concertsVm();
      final concert = await vm.create(
        name: ' YOASOBI 도쿄 공연 ',
        artist: 'YOASOBI',
        date: '2026-04-05',
        venue: 'MUFG Stadium',
        songs: ConcertsViewModel.songsFromLines('群青'),
        photoSourcePath: 'pick.jpg',
      );
      expect(concert.name, 'YOASOBI 도쿄 공연');
      expect(concert.photoPath, 'saved/pick.jpg');
      final roundTrip = Concert.fromMap(concert.toMap());
      expect(roundTrip.songs.single.title, '群青');
      expect(roundTrip.source, ConcertSource.manual);

      await vm.delete(concert.id);
      expect(vm.concerts, isEmpty);
    });

    test('필수 값이 없는 공연 기록은 경계에서 거른다', () {
      expect(() => Concert.fromMap({'name': 'x'}), throwsFormatException);
    });
  });

  test('목적격 조사: 받침 있으면 을, 없으면 를, 한글이 아니면 을(를)', () {
    expect(withObjectParticle('도쿄 공연'), '도쿄 공연을');
    expect(withObjectParticle('매지컬미라이'), '매지컬미라이를');
    expect(withObjectParticle('Tour 2026'), 'Tour 2026을(를)');
  });

  testWidgets('새 공연 → 직접 입력 → 곡 맞추기 → 저장 → 결과 화면', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeAlbumRepository(
      albums: [
        album('book', ['群青', 'アンコール']),
        album('book3', ['アイドル'], wish: true),
      ],
    );
    final home = HomeViewModel(repo);
    final concerts = concertsVm();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: home),
          ChangeNotifierProvider.value(value: concerts),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('다녀온 공연의 곡을 내 음반과 이어 보세요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('concert-add')));
    await tester.pumpAndSettle();
    // 이름 없이 진행하면 같은 칸에서 알린다
    await tester.tap(find.byKey(const ValueKey('concert-manual')));
    await tester.pumpAndSettle();
    expect(find.text('공연 이름을 적어 주세요'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('concert-name')), '도쿄 공연');
    await tester.tap(find.byKey(const ValueKey('concert-manual')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('manual-songs')),
      '群青\nアイドル\nUNDEAD',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('manual-songs-done')));
    await tester.pumpAndSettle();

    expect(find.text('곡 맞추기 · 3곡'), findsOneWidget);
    expect(find.text('2곡 연결하고 저장'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-save')));
    await tester.pumpAndSettle();

    expect(find.text('도쿄 공연을 저장했어요'), findsOneWidget);
    expect(find.text('3곡 중 1곡에 불이 켜졌어요'), findsOneWidget);
    expect(find.text('켜짐 1 · 반쯤 1 · 꺼짐 1'), findsOneWidget);

    await tester.tap(find.text('확인하기'));
    await tester.pumpAndSettle();
    // 공연 탭은 요약 줄 없이 공연 카드의 진행도가 바로 보인다(시안 concerts)
    expect(find.text('1/3곡'), findsOneWidget);
  });

  testWidgets('그룹 화면에서 연 새 공연은 저장하면 그 그룹에 들어간다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeAlbumRepository(
      albums: [
        album('book', ['群青']),
      ],
    );
    final concerts = concertsVm();
    final groups = ConcertGroupsViewModel(
      MemoryRecordStore<ConcertGroup>(
        fromMap: ConcertGroup.fromMap,
        toMap: (g) => g.toMap(),
        idOf: (g) => g.id,
      ),
    );
    final g = await groups.create('원정', const []);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
          ChangeNotifierProvider.value(value: groups),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: ConcertNewScreen(groupId: g.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('concert-name')),
      '오사카 공연',
    );
    await tester.tap(find.byKey(const ValueKey('concert-manual')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('manual-songs')), '群青');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('manual-songs-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-save')));
    await tester.pumpAndSettle();

    final saved = concerts.concerts.single;
    expect(groups.byId(g.id)!.concertIds, [saved.id]);
  });

  testWidgets('공연 사진을 고른 공연은 상세 화면 맨 위에 사진이 크게 보인다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('concert_photo_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/photo.jpg')..writeAsBytesSync([0, 1, 2]);

    final repo = FakeAlbumRepository(albums: const []);
    final concerts = concertsVm();
    await concerts.update(
      Concert(
        id: 'c1',
        name: '도쿄 공연',
        artist: 'YOASOBI',
        date: '2026-04-05',
        venue: '',
        songs: const [],
        source: ConcertSource.manual,
        createdAt: DateTime(2026),
        photoPath: photo.path,
      ),
    );
    await concerts.update(
      Concert(
        id: 'c2',
        name: '사진 없는 공연',
        artist: 'YOASOBI',
        date: '',
        venue: '',
        songs: const [],
        source: ConcertSource.manual,
        createdAt: DateTime(2026),
      ),
    );
    Future<void> open(String id) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repo),
            ChangeNotifierProvider.value(value: HomeViewModel(repo)),
            ChangeNotifierProvider.value(value: concerts),
          ],
          child: MaterialApp(
            theme: AppDesign.light,
            home: ConcertDetailScreen(concertId: id),
          ),
        ),
      );
      await tester.pump();
    }

    await open('c1');
    expect(find.byKey(const ValueKey('concert-detail-photo')), findsOneWidget);
    expect(find.bySemanticsLabel('도쿄 공연 공연 사진, 바꾸거나 빼기'), findsOneWidget);
    // 사진 아래 '공연 사진' 설명 줄은 없다
    expect(find.text('공연 사진'), findsNothing);
    expect(find.byKey(const ValueKey('concert-photo-add')), findsNothing);

    await open('c2');
    expect(find.byKey(const ValueKey('concert-detail-photo')), findsNothing);
    expect(find.byKey(const ValueKey('concert-photo-add')), findsOneWidget);
  });

  testWidgets('사진을 누르면 바꾸기·빼기 메뉴가 뜨고, 빼면 되돌릴 수 있고 되돌리지 않으면 파일을 지운다', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('concert_photo_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/photo.jpg')..writeAsBytesSync([0, 1, 2]);

    final removed = <String>[];
    final concerts = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
      persistPhoto: (src) async => src,
      removePhoto: (path) async => removed.add(path),
    );
    await concerts.update(
      Concert(
        id: 'c1',
        name: '도쿄 공연',
        artist: '',
        date: '',
        venue: '',
        songs: const [],
        source: ConcertSource.manual,
        createdAt: DateTime(2026),
        photoPath: photo.path,
      ),
    );
    final repo = FakeAlbumRepository(albums: const []);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertDetailScreen(concertId: 'c1'),
        ),
      ),
    );
    await tester.pump();

    Future<void> removeViaMenu() async {
      await tester.tap(find.byKey(const ValueKey('concert-photo-menu')));
      await tester.pumpAndSettle();
      expect(find.text('다른 사진 고르기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('concert-photo-remove')));
      await tester.pumpAndSettle();
    }

    await removeViaMenu();
    expect(concerts.byId('c1')!.photoPath, isNull);
    expect(find.text('공연 사진을 뺐어요'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(concerts.byId('c1')!.photoPath, photo.path);
    expect(removed, isEmpty);

    // 되돌리지 않고 알림이 닫히면 파일을 지운다
    await removeViaMenu();
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(removed, [photo.path]);
  });

  testWidgets('공연이 없으면 첫 공연 추가를 안내한다', (tester) async {
    // 시안 concerts--empty: 다음 행동 하나(새 공연)
    final repo = FakeAlbumRepository(
      albums: [
        album('book', ['群青']),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concertsVm()),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('다녀온 공연의 곡을 내 음반과 이어 보세요'), findsOneWidget);
    expect(find.textContaining('아직 기록한 공연이 없어요'), findsOneWidget);
    expect(find.byTooltip('새 공연'), findsOneWidget);
  });

  testWidgets('곡 시트의 다른 앨범을 누르면 위시리스트에 넣고 연결 안 된 곡을 연결한다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeAlbumRepository(
      albums: [
        album('book', ['夜に駆ける']),
      ],
    );
    final concerts = concertsVm();
    await concerts.update(
      Concert(
        id: 'c1',
        name: '도쿄 공연',
        artist: 'YOASOBI',
        date: '',
        venue: '',
        songs: const [
          ConcertSong(id: 's1', title: '群青'),
          ConcertSong(id: 's2', title: 'アイドル'),
        ],
        source: ConcertSource.manual,
        createdAt: DateTime(2026),
      ),
    );
    final form = _PickingFormViewModel(repo);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          Provider<SongAlbumFinder>.value(value: _FakeFinder()),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
          ChangeNotifierProvider<AlbumFormViewModel>.value(value: form),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertDetailScreen(concertId: 'c1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('群青'));
    await tester.pumpAndSettle();
    // 원래 싱글이 라이브보다 먼저, 이미 가진 앨범 제목은 빠진다
    expect(find.text('Album book'), findsNothing);
    final single = find.byKey(const ValueKey('song-album-musicBrainz-rel-1'));
    final live = find.byKey(const ValueKey('song-album-vocadb-7'));
    expect(tester.getTopLeft(single).dy, lessThan(tester.getTopLeft(live).dy));
    expect(find.text('싱글 · 2020 · MusicBrainz'), findsOneWidget);

    await _pickRow(tester, single);
    expect(form.lastMusicBrainzId, 'rel-1');
    // 채운 뒤 자동 저장되고, 뒤로 가면 공연으로 돌아와 곡이 연결된다
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('위시리스트에 넣어 2곡이 연결됐어요'), findsOneWidget);
    final songs = concerts.byId('c1')!.songs;
    expect(songs.every((s) => s.link != null), isTrue);
    expect(repo.albums.last.isWishlist, isTrue);

    // 잘못 넣었으면 되돌리기로 앨범과 연결을 함께 거둔다
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.albums.map((a) => a.id), ['book']);
    expect(concerts.byId('c1')!.songs.every((s) => s.link == null), isTrue);
  });

  group('곡 시트 직접 찾기', () {
    /// 群青 곡 시트를 연다. [musicBrainz]는 이름 찾기 검색을 흉내 낸다
    Future<(FakeAlbumRepository, _PickingFormViewModel)> openSheet(
      WidgetTester tester,
      MusicBrainzService musicBrainz,
    ) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeAlbumRepository(
        albums: [
          album('book', ['夜に駆ける']),
        ],
      );
      final concerts = concertsVm();
      await concerts.update(
        Concert(
          id: 'c1',
          name: '도쿄 공연',
          artist: 'YOASOBI',
          date: '',
          venue: '',
          songs: const [ConcertSong(id: 's1', title: '群青')],
          source: ConcertSource.manual,
          createdAt: DateTime(2026),
        ),
      );
      final form = _PickingFormViewModel(repo);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repo),
            Provider<SongAlbumFinder>.value(value: _FakeFinder()),
            Provider<MusicBrainzService>.value(value: musicBrainz),
            ChangeNotifierProvider.value(value: HomeViewModel(repo)),
            ChangeNotifierProvider.value(value: concerts),
            ChangeNotifierProvider<AlbumFormViewModel>.value(value: form),
          ],
          child: MaterialApp(
            theme: AppDesign.light,
            home: const ConcertDetailScreen(concertId: 'c1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('群青'));
      await tester.pumpAndSettle();
      return (repo, form);
    }

    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(
        find.byKey(const ValueKey('song-album-search-field')),
        query,
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    final autoRow = find.byKey(const ValueKey('song-album-musicBrainz-rel-1'));

    testWidgets('앨범 이름으로 찾은 결과를 담고, 가진 앨범은 있음으로 막고, 지우면 자동 결과로 돌아간다', (
      tester,
    ) async {
      final (_, form) = await openSheet(
        tester,
        _searchingMusicBrainz(
          () async => [('own', 'Album book'), ('rel-9', 'THE BOOK 3')],
        ),
      );
      expect(find.text("'群青' 수록 앨범 · 2건"), findsOneWidget);

      await search(tester, 'book');
      expect(autoRow, findsNothing);
      expect(find.text('MusicBrainz · 2건'), findsOneWidget);
      expect(find.textContaining('보관함에 있음'), findsOneWidget);

      // 이미 가진 앨범은 눌러도 앨범 추가 화면을 열지 않는다
      final own = find.byKey(
        const ValueKey('song-album-search-musicBrainz-own'),
      );
      await tester.ensureVisible(own);
      await tester.pumpAndSettle();
      await tester.tap(own);
      await tester.pumpAndSettle();
      expect(form.lastMusicBrainzId, isNull);

      await _pickRow(
        tester,
        find.byKey(const ValueKey('song-album-search-musicBrainz-rel-9')),
      );
      expect(form.lastMusicBrainzId, 'rel-9');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('위시리스트에 넣어 1곡이 연결됐어요'), findsOneWidget);
    });

    testWidgets('같은 이름의 다른 가수 앨범보다 공연 아티스트(YOASOBI) 앨범을 먼저 보인다', (
      tester,
    ) async {
      await openSheet(
        tester,
        _searchingMusicBrainz(
          () async => [('other', 'THE BOOK'), ('mine', 'THE BOOK')],
          artistOf: const {'other': 'Someone Else'},
        ),
      );
      await search(tester, 'THE BOOK');
      final mine = find.byKey(
        const ValueKey('song-album-search-musicBrainz-mine'),
      );
      final other = find.byKey(
        const ValueKey('song-album-search-musicBrainz-other'),
      );
      expect(tester.getTopLeft(mine).dy, lessThan(tester.getTopLeft(other).dy));
    });

    testWidgets('결과를 출처별 구역으로 나누고, 더 보기·찾을 곳 칩으로 한 곳만 본다', (tester) async {
      await openSheet(
        tester,
        _searchingMusicBrainz(
          () async => [for (var i = 1; i <= 5; i++) ('r$i', 'BOOK $i')],
        ),
      );
      await search(tester, 'BOOK');
      // 출처마다 구역 머리가 있고, Discogs는 토큰이 없어 안내만 보인다
      expect(find.text('MusicBrainz · 5건'), findsOneWidget);
      expect(find.text('VocaDB · 0건'), findsOneWidget);
      expect(find.textContaining('Discogs는 설정에서 토큰을'), findsOneWidget);
      expect(find.text('전체 5'), findsOneWidget);
      expect(find.text('BOOK 4'), findsNothing);

      final more = find.byKey(
        const ValueKey('song-album-search-more-musicBrainz'),
      );
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      expect(find.text('MusicBrainz 결과 2건 더 보기'), findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      // 그 출처만 모두 보이고 다른 구역은 숨는다
      expect(find.text('BOOK 5'), findsOneWidget);
      expect(find.text('VocaDB · 0건'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('search-scope-all')));
      await tester.pumpAndSettle();
      expect(find.text('VocaDB · 0건'), findsOneWidget);
    });

    testWidgets('검색어를 지우면 자동 결과로 돌아간다', (tester) async {
      await openSheet(tester, _searchingMusicBrainz(() async => const []));
      await search(tester, 'book');
      expect(autoRow, findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('song-album-search-field')),
        '',
      );
      await tester.pumpAndSettle();
      expect(autoRow, findsOneWidget);
    });

    testWidgets('0건이면 다른 표기를 권하고, 실패하면 다시 시도할 수 있다', (tester) async {
      var fail = false;
      await openSheet(
        tester,
        _searchingMusicBrainz(() async => fail ? null : const []),
      );
      await search(tester, 'zzz');
      expect(find.textContaining('MusicBrainz에는 맞는 앨범이 없어요'), findsOneWidget);

      fail = true;
      await search(tester, 'yyy');
      // 한 곳만 실패하면 전체 오류 대신 그 출처만 다시 시도하게 한다
      final failedLine = find.byKey(
        const ValueKey('song-album-search-failed-musicBrainz'),
      );
      expect(failedLine, findsOneWidget);
      expect(find.textContaining('MusicBrainz는 불러오지 못했어요'), findsOneWidget);
      fail = false;
      final retry = find.descendant(
        of: failedLine,
        matching: find.text('다시 시도'),
      );
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.textContaining('MusicBrainz에는 맞는 앨범이 없어요'), findsOneWidget);
    });

    testWidgets('키보드가 올라와도 검색칸이 키보드 위에 보인다', (tester) async {
      await openSheet(tester, _searchingMusicBrainz(() async => const []));
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('song-album-search-field'));
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(field).dy, lessThanOrEqualTo(852 - 340));
      expect(tester.getTopLeft(field).dy, greaterThanOrEqualTo(0));
    });
  });
}

/// 이름 찾기 MusicBrainz 검색을 정해 둔 발매반(ID·제목)으로 답한다(외부 요청 없음).
/// 아티스트는 [artistOf]에 ID가 있으면 그것, 없으면 YOASOBI.
/// [respond]가 null을 돌려주면 서버 오류(500)로 답한다
/// 결과 줄을 눌러 뜨는 선택에서 [action](기본: 위시리스트에 담기)을 고른다
Future<void> _pickRow(
  WidgetTester tester,
  Finder row, {
  String action = 'song-pick-wishlist',
}) async {
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(action)));
  await tester.pumpAndSettle();
}

MusicBrainzService _searchingMusicBrainz(
  Future<List<(String, String)>?> Function() respond, {
  Map<String, String> artistOf = const {},
}) => MusicBrainzService.forTesting(
  get: (uri, {headers}) async {
    final releases = await respond();
    if (releases == null) return http.Response('x', 500);
    final body = jsonEncode({
      'releases': [
        for (final (id, title) in releases)
          {
            'id': id,
            'title': title,
            'artist-credit': [
              {'name': artistOf[id] ?? 'YOASOBI'},
            ],
          },
      ],
    });
    return http.Response.bytes(utf8.encode(body), 200);
  },
);

/// 정해 둔 후보를 바로 돌려주는 찾기(외부 요청 없음)
class _FakeFinder extends SongAlbumFinder {
  _FakeFinder()
    : super(musicBrainz: MusicBrainzService(), vocadb: VocadbService());

  @override
  Future<List<SongAlbumCandidate>> find(String title, {String artist = ''}) =>
      Future.value(const [
        SongAlbumCandidate(
          source: AlbumSearchSource.vocadb,
          id: 7,
          title: 'Live 2024',
          kind: 'Album',
          extraKinds: ['Live'],
        ),
        SongAlbumCandidate(
          source: AlbumSearchSource.musicBrainz,
          id: 'rel-1',
          title: '群青',
          year: '2020',
          kind: 'Single',
        ),
        SongAlbumCandidate(
          source: AlbumSearchSource.musicBrainz,
          id: 'rel-2',
          title: 'Album book',
        ),
      ]);
}

/// MusicBrainz에서 고른 앨범을 불러온 것처럼 두 곡이 실린 앨범으로 채운다
class _PickingFormViewModel extends AlbumFormViewModel {
  _PickingFormViewModel(IAlbumRepository repo)
    : super(
        repo,
        DiscogsService(),
        SpotifyService(),
        VocadbService(),
        MusicBrainzService(),
      );

  String? lastMusicBrainzId;

  @override
  Future<void> loadMusicBrainzAlbumById(String mbid) async {
    lastMusicBrainzId = mbid;
    updateCurrentAlbum(
      currentAlbum!.copyWith(
        title: 'THE BOOK 3',
        artists: const ['YOASOBI'],
        tracks: [
          Track(title: '群青'),
          Track(title: 'アイドル'),
        ],
      ),
    );
  }
}
