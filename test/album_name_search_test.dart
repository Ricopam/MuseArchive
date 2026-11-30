import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:my_album_app/services/discogs_service.dart';
import 'package:my_album_app/domain/album_fill_summary.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/viewmodels/album_form_viewmodel.dart';
import 'package:my_album_app/viewmodels/album_name_search_viewmodel.dart';

typedef _Search = Future<List<Map<String, dynamic>>> Function(String);

List<Map<String, dynamic>> _rows(int n, String prefix) => [
  for (var i = 0; i < n; i++) {'id': '$prefix$i', 'title': '$prefix $i'},
];

AlbumNameSearchViewModel _vm({
  _Search? discogs,
  _Search? vocadb,
  _Search? musicBrainz,
  bool hasToken = true,
}) => AlbumNameSearchViewModel(
  isTokenError: (e) => e is _TokenRejected,
  searchers: {
    AlbumSearchSource.discogs: discogs ?? (q) async => _rows(2, 'd'),
    AlbumSearchSource.vocadb: vocadb ?? (q) async => _rows(1, 'v'),
    AlbumSearchSource.musicBrainz: musicBrainz ?? (q) async => _rows(12, 'm'),
  },
  hasDiscogsToken: () async => hasToken,
  describeError: (e) => '$e',
);

class _TokenRejected implements Exception {}

void main() {
  group('AlbumNameSearchViewModel', () {
    test('세 출처를 함께 찾고 출처별 개수와 전체 개수를 낸다', () async {
      final vm = _vm();
      await vm.search('  Ado 狂言  ');

      expect(vm.query, 'Ado 狂言');
      expect(vm.stateOf(AlbumSearchSource.discogs).results, hasLength(2));
      expect(vm.countOf(AlbumSearchSource.musicBrainz), 12);
      expect(vm.totalCount, 15);
      expect(vm.isSearching, isFalse);
    });

    test('빈 검색어는 찾지 않는다', () async {
      var calls = 0;
      final vm = _vm(
        vocadb: (q) async {
          calls++;
          return [];
        },
      );
      await vm.search('   ');
      expect(calls, 0);
      expect(vm.stateOf(AlbumSearchSource.vocadb).status, SourceStatus.idle);
    });

    test('한 출처가 실패해도 다른 출처 결과는 남고, 실패한 출처만 다시 찾는다', () async {
      var mbCalls = 0;
      final vm = _vm(
        musicBrainz: (q) async {
          mbCalls++;
          if (mbCalls == 1) throw StateError('끊김');
          return _rows(3, 'm');
        },
      );
      await vm.search('狂言');

      final failed = vm.stateOf(AlbumSearchSource.musicBrainz);
      expect(failed.status, SourceStatus.failed);
      expect(failed.message, contains('끊김'));
      expect(vm.countOf(AlbumSearchSource.musicBrainz), isNull);
      expect(vm.countOf(AlbumSearchSource.vocadb), 1);

      await vm.retry(AlbumSearchSource.musicBrainz);
      expect(mbCalls, 2);
      expect(vm.countOf(AlbumSearchSource.musicBrainz), 3);
    });

    test('Discogs 토큰이 없으면 찾지 않고 토큰 필요 상태가 된다', () async {
      var discogsCalls = 0;
      final vm = _vm(
        hasToken: false,
        discogs: (q) async {
          discogsCalls++;
          return [];
        },
      );
      await vm.search('狂言');

      expect(discogsCalls, 0);
      expect(
        vm.stateOf(AlbumSearchSource.discogs).status,
        SourceStatus.needsToken,
      );
      expect(vm.totalCount, 13, reason: '끝난 출처만 더한다');
    });

    test('Discogs가 토큰을 거절하면 다시 시도 대신 토큰 고치기 상태가 된다', () async {
      final vm = _vm(discogs: (q) async => throw _TokenRejected());
      await vm.search('狂言');

      final state = vm.stateOf(AlbumSearchSource.discogs);
      expect(state.status, SourceStatus.needsToken);
      expect(state.isTokenRejected, isTrue);
    });

    test('늦게 온 이전 검색 결과가 새 검색 결과를 덮지 않는다', () async {
      final slow = Completer<List<Map<String, dynamic>>>();
      var call = 0;
      final vm = _vm(
        vocadb: (q) {
          call++;
          return call == 1 ? slow.future : Future.value(_rows(4, 'new'));
        },
      );
      final first = vm.search('이전');
      await vm.search('새 검색');
      slow.complete(_rows(9, 'old'));
      await first;

      expect(vm.query, '새 검색');
      expect(vm.countOf(AlbumSearchSource.vocadb), 4);
    });

    test('찾는 동안은 찾는 중, 범위를 바꿔도 결과는 다시 찾지 않는다', () async {
      final gate = Completer<List<Map<String, dynamic>>>();
      var calls = 0;
      final vm = _vm(
        vocadb: (q) {
          calls++;
          return gate.future;
        },
      );
      final run = vm.search('狂言');
      expect(vm.stateOf(AlbumSearchSource.vocadb).status, SourceStatus.loading);
      expect(vm.isSearching, isTrue);

      vm.selectScope(AlbumSearchSource.vocadb);
      expect(vm.scope, AlbumSearchSource.vocadb);
      expect(vm.visibleSources, [AlbumSearchSource.vocadb]);
      gate.complete(_rows(2, 'v'));
      await run;
      vm.selectScope(null);
      expect(vm.visibleSources, AlbumSearchSource.values);
      expect(calls, 1);
    });
  });

  group('Discogs 토큰 판정', () {
    Future<Object?> errorFor(int status) async {
      final service = DiscogsService.forTesting(
        tokenProvider: () async => 'token',
        get: (Uri uri, {Map<String, String>? headers}) async =>
            http.Response('{}', status),
      );
      try {
        await service.searchAlbumsByTitleArtist(title: '狂言');
      } catch (e) {
        return e;
      }
      return null;
    }

    test('401·403은 토큰을 고쳐야 하는 실패, 그 밖의 오류는 다시 시도할 실패다', () async {
      expect(
        AlbumFormViewModel.isSearchTokenError((await errorFor(401))!),
        isTrue,
      );
      expect(
        AlbumFormViewModel.isSearchTokenError((await errorFor(403))!),
        isTrue,
      );
      expect(
        AlbumFormViewModel.isSearchTokenError((await errorFor(500))!),
        isFalse,
      );
      expect(AlbumFormViewModel.isSearchTokenError(StateError('x')), isFalse);
    });
  });

  group('albumFillSummary', () {
    final before = Album(id: 'a', title: '', artists: const ['Ado']);

    test('바뀐 항목을 이름으로 묶고 수록곡은 곡 수를 붙인다', () {
      final after = before.copyWith(
        title: '狂言',
        imagePath: '/x.jpg',
        tracks: [for (var i = 0; i < 12; i++) Track(title: 't$i')],
      );
      expect(albumFillSummary(before, after), '제목·수록곡 12곡·커버를 바꿨어요');
    });

    test('세 항목이 넘으면 앞 세 개와 개수로 줄인다', () {
      final after = before.copyWith(
        title: '狂言',
        artists: const ['Ado', 'X'],
        imagePath: '/x.jpg',
        formats: const ['CD'],
        labels: const ['Universal'],
      );
      expect(albumFillSummary(before, after), '제목·아티스트·커버 외 2개를 바꿨어요');
    });

    test('마지막 낱말 받침에 맞춰 을/를을 붙인다', () {
      final onlyTitle = before.copyWith(title: '狂言');
      expect(albumFillSummary(before, onlyTitle), '제목을 바꿨어요');
      final withTracks = before.copyWith(tracks: [Track(title: 'a')]);
      expect(albumFillSummary(before, withTracks), '수록곡 1곡을 바꿨어요');
      final cover = before.copyWith(imagePath: '/c.jpg');
      expect(albumFillSummary(before, cover), '커버를 바꿨어요');
    });

    test('되돌리기는 채운 칸만 원래대로 돌리고, 채운 뒤 직접 고친 칸은 남긴다', () {
      final start = Album(
        id: 'a',
        title: '내가 적은 제목',
        artists: const ['Ado'],
        description: '메모',
      );
      final filled = start.copyWith(
        title: '狂言',
        imagePath: '/cover.jpg',
        catalogNumber: 'UPCH-20604',
        tracks: [Track(title: 'one')],
      );
      // 채운 뒤 제목만 다시 고쳤다
      final edited = filled.copyWith(title: '狂言 (초회반)');

      final reverted = revertFill(
        before: start,
        after: filled,
        current: edited,
      );

      expect(reverted.title, '狂言 (초회반)', reason: '직접 고친 칸은 남긴다');
      expect(reverted.imagePath, isNull, reason: '없던 커버는 없던 상태로 돌린다');
      expect(reverted.catalogNumber, isNull);
      expect(reverted.tracks, isEmpty);
      expect(reverted.description, '메모');
      expect(reverted.id, 'a');
    });

    test('MusicBrainz 나눈 검색어는 아티스트·제목이 있을 때만 만든다', () {
      expect(
        AlbumFormViewModel.musicBrainzFieldQuery(artist: ' Ado ', title: '狂言'),
        'artist:"Ado" AND release:"狂言"',
      );
      expect(
        AlbumFormViewModel.musicBrainzFieldQuery(title: '狂言'),
        'release:"狂言"',
      );
      expect(AlbumFormViewModel.musicBrainzFieldQuery(), isNull);
    });

    test('바뀐 것이 없으면 그대로라고 알린다', () {
      expect(albumFillSummary(before, before), '이미 같은 정보예요');
    });
  });
}
