import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/song_album_candidates.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/screens/concerts/concert_detail_screen.dart';
import 'package:my_album_app/services/discogs_service.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/services/musicbrainz_service.dart';
import 'package:my_album_app/services/song_album_finder.dart';
import 'package:my_album_app/services/vocadb_service.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/album_name_search_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

const _remote = SongInfo(
  album: 'THE BOOK 2',
  artist: 'YOASOBI',
  year: '2021',
  cover: 'https://img.example/book2.jpg',
  from: 'MusicBrainz',
);

/// 群青 하나만 있는 공연을 열고 곡 시트를 띄운다
Future<ConcertsViewModel> _openSheet(
  WidgetTester tester, {
  SongInfo? info,
  DiscogsService? discogs,
  List<String>? removed,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeAlbumRepository();
  final concerts = ConcertsViewModel(
    MemoryRecordStore<Concert>(
      fromMap: Concert.fromMap,
      toMap: (c) => c.toMap(),
      idOf: (c) => c.id,
    ),
    persistSongCover: (path) async => 'saved/$path',
    removePhoto: (path) async => removed?.add(path),
  );
  await concerts.update(
    Concert(
      id: 'c1',
      name: '도쿄 공연',
      artist: 'YOASOBI',
      date: '',
      venue: '',
      songs: [ConcertSong(id: 's1', title: '群青', info: info)],
      source: ConcertSource.manual,
      createdAt: DateTime(2026),
    ),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IAlbumRepository>.value(value: repo),
        Provider<SongAlbumFinder>.value(value: _OneAlbumFinder()),
        if (discogs != null) Provider<DiscogsService>.value(value: discogs),
        ChangeNotifierProvider.value(value: HomeViewModel(repo)),
        ChangeNotifierProvider.value(value: concerts),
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
  return concerts;
}

SongInfo? _infoOf(ConcertsViewModel concerts) =>
    concerts.byId('c1')!.songs.single.info;

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('결과를 곡 정보로만 붙이면 곡은 꺼진 채 표지·앨범 이름만 보이고 되돌릴 수 있다', (tester) async {
    final concerts = await _openSheet(tester);
    expect(find.text('붙인 곡 정보 없음'), findsOneWidget);

    await _tap(
      tester,
      find.byKey(const ValueKey('song-album-musicBrainz-rel-1')),
    );
    expect(find.text('위시리스트에 담기'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('song-pick-info')));

    final info = _infoOf(concerts)!;
    expect(info.album, '群青');
    expect(info.artist, 'YOASOBI');
    expect(info.from, 'MusicBrainz');
    expect(concerts.byId('c1')!.songs.single.link, isNull);
    expect(find.text('群青에 곡 정보를 붙였어요'), findsOneWidget);
    expect(find.text('群青 · 곡 정보만'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_infoOf(concerts), isNull);
    expect(find.text('연결된 앨범 없음'), findsOneWidget);
  });

  testWidgets('직접 입력: 아티스트는 공연 아티스트로 채워지고 앨범 이름이 있어야 저장된다', (tester) async {
    final concerts = await _openSheet(tester);
    await _tap(tester, find.byKey(const ValueKey('song-info-manual')));

    final save = find.byKey(const ValueKey('song-info-form-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text('YOASOBI'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('song-info-form-album')),
      '내 앨범',
    );
    await tester.enterText(
      find.byKey(const ValueKey('song-info-form-year')),
      '20a24x',
    );
    await tester.pump();
    await _tap(tester, save);

    expect(
      _infoOf(concerts),
      const SongInfo(album: '내 앨범', artist: 'YOASOBI', year: '2024'),
    );
    expect(find.text('群青에 곡 정보를 붙였어요'), findsOneWidget);
  });

  testWidgets('붙인 곡 정보는 맨 위에 보이고, 고치기는 그 자리에서, 빼기는 되돌리기 알림으로 한다', (
    tester,
  ) async {
    final concerts = await _openSheet(tester, info: _remote);
    expect(find.text('THE BOOK 2'), findsWidgets);
    expect(find.text('YOASOBI · 2021 · MusicBrainz에서 붙임'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('song-info-edit')));
    await tester.enterText(
      find.byKey(const ValueKey('song-info-form-album')),
      'THE BOOK 3',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const ValueKey('song-info-form-save')));
    // 시트는 열린 채 바뀐 이름이 보인다(표지·출처는 그대로)
    expect(_infoOf(concerts)!.album, 'THE BOOK 3');
    expect(_infoOf(concerts)!.cover, _remote.cover);
    expect(find.byKey(const ValueKey('song-info-attached')), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('song-info-remove')));
    expect(_infoOf(concerts), isNull);
    expect(find.text('群青의 곡 정보를 뺐어요'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(_infoOf(concerts)!.album, 'THE BOOK 3');
  });

  testWidgets('표지 메뉴: Spotify 키가 없으면 설정 안내를, 표지 빼기는 표지만 지운다', (tester) async {
    final concerts = await _openSheet(tester, info: _remote);
    await _tap(tester, find.byKey(const ValueKey('song-info-cover')));
    await _tap(tester, find.byKey(const ValueKey('song-cover-spotify')));
    expect(find.text('설정에서 Spotify 키를 입력해 주세요'), findsOneWidget);
    await _tap(tester, find.text('확인'));
    expect(_infoOf(concerts)!.cover, _remote.cover);

    await _tap(tester, find.byKey(const ValueKey('song-info-cover')));
    await _tap(tester, find.byKey(const ValueKey('song-cover-remove')));
    expect(_infoOf(concerts)!.cover, isEmpty);
    expect(_infoOf(concerts)!.album, 'THE BOOK 2');
  });

  testWidgets('Discogs에서 표지 찾기: 검색어를 미리 채우고 고른 표지 주소로 바꾼다', (tester) async {
    Uri? asked;
    final discogs = DiscogsService.forTesting(
      tokenProvider: () async => 'token',
      get: (uri, {headers}) async {
        asked = uri;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'results': [
                {
                  'id': 1,
                  'title': 'YOASOBI - THE BOOK 2',
                  'year': '2021',
                  'thumb': 'https://img.example/small.jpg',
                  'cover_image': 'https://img.example/large.jpg',
                },
              ],
            }),
          ),
          200,
        );
      },
    );
    final concerts = await _openSheet(tester, info: _remote, discogs: discogs);
    await _tap(tester, find.byKey(const ValueKey('song-info-cover')));
    await _tap(tester, find.byKey(const ValueKey('song-cover-discogs')));

    expect(asked?.queryParameters['q'], 'YOASOBI THE BOOK 2');
    expect(find.text('Discogs · 1장'), findsOneWidget);
    final apply = find.byKey(const ValueKey('cover-search-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    await _tap(tester, find.byKey(const ValueKey('cover-option-0')));
    await _tap(tester, apply);
    expect(_infoOf(concerts)!.cover, 'https://img.example/large.jpg');
  });

  group('되돌리기와 표지 파일 정리', () {
    const local = SongInfo(album: 'MY', cover: 'concert_song_covers/a.jpg');

    testWidgets('뺀 표지 파일은 알림이 닫힌 뒤에만 지우고, 되돌리면 남긴다', (tester) async {
      final removed = <String>[];
      final concerts = await _openSheet(tester, info: local, removed: removed);
      await _tap(tester, find.byKey(const ValueKey('song-info-remove')));
      expect(removed, isEmpty);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_infoOf(concerts), local);
      expect(removed, isEmpty);

      await _tap(tester, find.text('群青'));
      await _tap(tester, find.byKey(const ValueKey('song-info-remove')));
      // 되돌리지 않고 알림 시간이 지나면 그때 지운다
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(_infoOf(concerts), isNull);
      expect(removed, [local.cover]);
    });

    testWidgets('빼기를 연달아 눌러도 공연 화면은 닫히지 않는다', (tester) async {
      await _openSheet(tester, info: local);
      final remove = find.byKey(const ValueKey('song-info-remove'));
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.tap(remove, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('群青'), findsOneWidget);
      expect(find.text('群青의 곡 정보를 뺐어요'), findsOneWidget);
    });

    testWidgets('그 뒤에 다시 붙였으면 앞 알림의 되돌리기는 지금 값을 덮지 않는다', (tester) async {
      final concerts = await _openSheet(tester, info: local);
      await _tap(tester, find.byKey(const ValueKey('song-info-remove')));
      // 알림이 떠 있는 사이 다른 곡 정보를 붙인다
      await concerts.setSongInfo('c1', 's1', _remote);
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(_infoOf(concerts), _remote);
    });
  });

  testWidgets('정보 고치기에서 앨범 이름을 바꾸면 출처 표시를 직접 입력으로 바꾼다', (tester) async {
    final concerts = await _openSheet(tester, info: _remote);
    await _tap(tester, find.byKey(const ValueKey('song-info-edit')));
    await tester.enterText(
      find.byKey(const ValueKey('song-info-form-year')),
      '2022',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const ValueKey('song-info-form-save')));
    expect(_infoOf(concerts)!.from, 'MusicBrainz');

    await _tap(tester, find.byKey(const ValueKey('song-info-edit')));
    await tester.enterText(
      find.byKey(const ValueKey('song-info-form-album')),
      '다른 앨범',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const ValueKey('song-info-form-save')));
    expect(_infoOf(concerts)!.from, isEmpty);
    expect(find.text('YOASOBI · 2022 · 직접 입력'), findsOneWidget);
  });
}

/// 群青 싱글 하나를 바로 돌려주는 찾기(외부 요청 없음)
class _OneAlbumFinder extends SongAlbumFinder {
  _OneAlbumFinder()
    : super(musicBrainz: MusicBrainzService(), vocadb: VocadbService());

  @override
  Future<List<SongAlbumCandidate>> find(String title, {String artist = ''}) =>
      Future.value(const [
        SongAlbumCandidate(
          source: AlbumSearchSource.musicBrainz,
          id: 'rel-1',
          title: '群青',
          year: '2020',
          kind: 'Single',
        ),
      ]);
}
