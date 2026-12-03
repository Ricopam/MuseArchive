import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/domain/song_album_candidates.dart';
import 'package:my_album_app/domain/unlock.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/services/musicbrainz_service.dart';
import 'package:my_album_app/services/song_album_finder.dart';
import 'package:my_album_app/services/vocadb_service.dart';
import 'package:my_album_app/viewmodels/album_name_search_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';

import 'memory_record_store.dart';

SongAlbumCandidate cand(
  String title, {
  String year = '',
  String kind = '',
  List<String> extra = const [],
  bool official = true,
}) => SongAlbumCandidate(
  source: AlbumSearchSource.musicBrainz,
  id: title,
  title: title,
  year: year,
  kind: kind,
  extraKinds: extra,
  isOfficial: official,
);

http.Response json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  group('후보 정렬', () {
    test('원래 앨범·싱글이 라이브·모음집·비정식보다 먼저, 같은 순위는 오래된 것 먼저', () {
      final ranked = rankSongAlbums([
        cand('Live at Budokan', year: '2022', kind: 'Album', extra: ['Live']),
        cand('Bootleg', year: '2019', kind: 'Album', official: false),
        cand('Best', year: '2023', kind: 'Compilation'),
        cand('Making of', year: '2005', kind: 'Other', extra: ['Interview']),
        cand('THE BOOK', year: '2021', kind: 'Album'),
        cand('群青', year: '2020', kind: 'Single'),
        cand('Unknown year', kind: 'Album'),
      ]);
      expect(ranked.map((c) => c.title), [
        'THE BOOK',
        'Unknown year',
        '群青',
        'Bootleg',
        'Live at Budokan',
        'Making of',
        'Best',
      ]);
    });

    test('같은 제목은 하나만, 내 앨범 제목은 빼고, 빈 제목도 뺀다', () {
      final ranked = rankSongAlbums(
        [
          cand('THE BOOK', year: '2021', kind: 'Album'),
          cand('the book ', year: '2022', kind: 'Album'),
          cand('群青', kind: 'Single'),
          cand('  '),
        ],
        ownedTitles: {'群青'},
      );
      expect(ranked.map((c) => c.title), ['THE BOOK']);
      expect(ranked.single.year, '2021');
    });

    test('부제는 종류를 화면 말로 바꾸고 아는 것만 잇는다', () {
      expect(
        const SongAlbumCandidate(
          source: AlbumSearchSource.musicBrainz,
          id: 'x',
          title: 'x',
          year: '2020',
          kind: 'Single',
          format: 'CD',
          country: 'JP',
        ).subtitle,
        '싱글 · 2020 · CD · JP',
      );
      expect(cand('x', kind: 'Album', extra: ['Live']).subtitle, '앨범 · 라이브');
      expect(cand('x').subtitle, '');
    });
  });

  test('MusicBrainz 발매반: ID·덧붙은 종류·정식 여부·매체·나라를 읽고 넉넉히 요청한다', () async {
    Uri? requested;
    final service = MusicBrainzService.forTesting(
      get: (uri, {headers}) async {
        requested = uri;
        return json({
          'recordings': [
            {
              'releases': [
                {
                  'id': 'rel-1',
                  'title': '群青',
                  'date': '2020-09-01',
                  'status': 'Bootleg',
                  'country': 'JP',
                  'release-group': {
                    'primary-type': 'Single',
                    'secondary-types': ['Live'],
                  },
                  'media': [
                    {'format': 'CD'},
                  ],
                },
              ],
            },
          ],
        });
      },
    );
    final r = (await service.searchRecordingReleases('群青')).single;
    expect(requested!.queryParameters['limit'], '50');
    expect(r.id, 'rel-1');
    expect(r.secondaryTypes, ['Live']);
    expect(r.isOfficial, isFalse);
    expect(r.format, 'CD');
    expect(r.country, 'JP');
  });

  test('MusicBrainz 같은 제목: 먼저 나온 비정식판을 뒤의 정식판으로 바꾼다', () async {
    final service = MusicBrainzService.forTesting(
      get: (uri, {headers}) async => json({
        'recordings': [
          {
            'releases': [
              {'id': 'boot', 'title': 'THE BOOK', 'status': 'Bootleg'},
              {'id': 'other', 'title': 'Other'},
              {'id': 'official', 'title': 'the book', 'status': 'Official'},
              {'id': 'later', 'title': 'THE BOOK', 'status': 'Official'},
              {'id': 'reissue', 'title': 'Other', 'date': '2005-01-01'},
              {'id': 'original', 'title': 'Other', 'date': '1975-11-21'},
            ],
          },
        ],
      }),
    );
    final releases = await service.searchRecordingReleases('群青');
    // 정식판 우선, 같은 정식판이면 가장 이른 발매일(날짜 모르는 판은 뒤로)
    expect(releases.map((r) => r.id), ['official', 'original']);
  });

  test('VocaDB 곡의 수록 앨범: 아티스트가 맞는 곡의 앨범만 읽는다', () async {
    Uri? requested;
    final service = VocadbService.forTesting(
      get: (uri, {headers}) async {
        requested = uri;
        return json({
          'items': [
            {
              'artistString': 'DECO*27 feat. 初音ミク',
              'albums': [
                {
                  'id': 11,
                  'name': 'GHOST',
                  'discType': 'Album',
                  'releaseDate': {'year': 2016},
                },
                {'id': 'bad', 'name': 'ID가 숫자가 아님'},
              ],
            },
            {
              'artistString': '다른 사람',
              'albums': [
                {'id': 99, 'name': '다른 사람 앨범'},
              ],
            },
          ],
        });
      },
    );
    final albums = await service.searchSongAlbums('ゴーストルール', artist: 'deco*27');
    expect(requested!.path, endsWith('/songs'));
    expect(requested!.queryParameters['fields'], 'Albums');
    expect(requested!.queryParameters['sort'], 'RatingScore');
    expect(albums.map((a) => (a.id, a.title, a.discType, a.year)), [
      (11, 'GHOST', 'Album', '2016'),
    ]);
    expect(await service.searchSongAlbums('  '), isEmpty);
  });

  group('표지 썸네일', () {
    test('찾기 결과: MusicBrainz는 묶음 표지, VocaDB는 표지가 등록된 앨범만 주소를 만든다', () async {
      final finder = SongAlbumFinder(
        musicBrainz: MusicBrainzService.forTesting(
          get: (uri, {headers}) async => json({
            'recordings': [
              {
                'releases': [
                  {
                    'id': 'rel-1',
                    'title': 'THE BOOK',
                    'release-group': {'id': 'rg-1'},
                  },
                  {'id': 'rel-2', 'title': '묶음 모름'},
                ],
              },
            ],
          }),
        ),
        vocadb: VocadbService.forTesting(
          get: (uri, {headers}) async => json({
            'items': [
              {
                'artistString': 'YOASOBI',
                'albums': [
                  {'id': 7, 'name': '표지 있음', 'coverPictureMime': 'image/png'},
                  {'id': 8, 'name': '표지 없음'},
                ],
              },
            ],
          }),
        ),
      );
      final found = await finder.find('群青', artist: 'YOASOBI');
      final thumbs = {for (final c in found) c.title: c.thumbUrl};
      expect(
        thumbs['THE BOOK'],
        'https://coverartarchive.org/release-group/rg-1/front-250',
      );
      expect(thumbs['묶음 모름'], '');
      expect(thumbs['표지 있음'], 'https://vocadb.net/Album/CoverPictureThumb/7');
      expect(thumbs['표지 없음'], '');
    });

    // 이름으로 찾기의 MusicBrainz 결과만 표지가 비어 판을 고르기 어렵던 문제
    test('이름으로 찾기: MusicBrainz 결과에도 묶음 표지 주소를 넣는다', () async {
      final service = MusicBrainzService.forTesting(
        get: (uri, {headers}) async => json({
          'releases': [
            {
              'id': 'rel-1',
              'title': 'THE BOOK',
              'release-group': {'id': 'rg-1'},
            },
            {'id': 'rel-2', 'title': '묶음 모름'},
          ],
        }),
      );
      final results = await service.searchAlbums('THE BOOK');
      expect(results.map((r) => r['thumb']), [
        'https://coverartarchive.org/release-group/rg-1/front-250',
        '',
      ]);
    });
  });

  group('찾기 담당', () {
    MusicBrainzService mb(Future<http.Response> Function() respond) =>
        MusicBrainzService.forTesting(get: (uri, {headers}) => respond());
    VocadbService vocadb(Future<http.Response> Function() respond) =>
        VocadbService.forTesting(get: (uri, {headers}) => respond());

    final mbBody = {
      'recordings': [
        {
          'releases': [
            {'id': 'rel-1', 'title': 'THE BOOK'},
            {'title': 'ID 없음'},
          ],
        },
      ],
    };

    test('한 곳이 실패해도 다른 곳 결과를 모으고, ID 없는 발매반은 뺀다', () async {
      var vocadbCalls = 0;
      final finder = SongAlbumFinder(
        musicBrainz: mb(() async => json(mbBody)),
        vocadb: vocadb(() async {
          vocadbCalls++;
          return http.Response('x', 500);
        }),
      );
      final found = await finder.find('群青');
      expect(found.map((c) => (c.source, c.id)), [
        (AlbumSearchSource.musicBrainz, 'rel-1'),
      ]);
      // 한 곳만 답한 결과는 기억하지 않아 다시 열면 실패한 곳도 다시 찾는다(회귀)
      final callsAfterFirst = vocadbCalls;
      await finder.find('群青');
      expect(vocadbCalls, greaterThan(callsAfterFirst));
    });

    test('한 곳이 실패하고 다른 곳은 0건이면 없다가 아니라 오류로 알린다(회귀)', () async {
      final finder = SongAlbumFinder(
        musicBrainz: mb(() async => http.Response('x', 500)),
        vocadb: vocadb(() async => json({'items': []})),
      );
      await expectLater(finder.find('群青'), throwsA(anything));
    });

    test('둘 다 실패하면 오류를 내고, 실패는 기억하지 않아 다시 찾는다', () async {
      var calls = 0;
      var fail = true;
      final finder = SongAlbumFinder(
        musicBrainz: mb(() async {
          calls++;
          return fail ? http.Response('x', 500) : json(mbBody);
        }),
        vocadb: vocadb(
          () async => fail ? http.Response('x', 500) : json({'items': []}),
        ),
      );
      await expectLater(finder.find('群青'), throwsA(anything));
      fail = false;
      expect(await finder.find('群青'), hasLength(1));
      final before = calls;
      // 성공한 찾기는 기억해 같은 곡·아티스트는 다시 요청하지 않는다
      expect(await finder.find(' 群青 '), hasLength(1));
      expect(calls, before);
    });
  });

  test('새 앨범으로 연결 안 된 곡만 연결하고 연결한 곡 수를 돌려준다', () async {
    final concerts = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
      persistPhoto: (src) async => src,
    );
    const kept = SongLink(albumId: 'old', trackId: 't', trackTitle: '群青');
    await concerts.update(
      Concert(
        id: 'c1',
        name: '공연',
        artist: 'YOASOBI',
        date: '',
        venue: '',
        songs: const [
          ConcertSong(id: 's1', title: '群青', link: kept),
          ConcertSong(id: 's2', title: 'アイドル'),
          ConcertSong(id: 's3', title: 'UNDEAD'),
        ],
        source: ConcertSource.manual,
        createdAt: DateTime(2026),
      ),
    );
    final added = Album(
      id: 'new',
      title: 'THE BOOK 3',
      artists: const ['YOASOBI'],
      isWishlist: true,
      tracks: [
        Track(title: '群青'),
        Track(title: 'アイドル'),
      ],
    );

    expect(await concerts.linkUnlinked('c1', SongIndex([added])), 1);
    final songs = concerts.byId('c1')!.songs;
    expect(songs[0].link?.albumId, 'old');
    expect(songs[1].link?.albumId, 'new');
    expect(songs[2].link, isNull);
    // 더 연결할 곡이 없으면 0, 없는 공연도 0
    expect(await concerts.linkUnlinked('c1', SongIndex([added])), 0);
    expect(await concerts.linkUnlinked('없음', SongIndex([added])), 0);
  });
}
