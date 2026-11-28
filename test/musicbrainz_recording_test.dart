import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/services/musicbrainz_service.dart';

void main() {
  test('곡의 수록 발매반: 제목 중복을 하나로 줄이고 종류·날짜를 읽는다', () async {
    Uri? requested;
    final service = MusicBrainzService.forTesting(
      get: (uri, {headers}) async {
        requested = uri;
        final body = jsonEncode({
          'recordings': [
            {
              'releases': [
                {
                  'title': '夜に駆ける',
                  'date': '2019-12-15',
                  'release-group': {'primary-type': 'Single'},
                },
                {'title': 'THE BOOK', 'date': '2021-01-06'},
              ],
            },
            {
              'releases': [
                {'title': 'the book', 'date': '2021-01-06'},
              ],
            },
          ],
        });
        return http.Response.bytes(utf8.encode(body), 200);
      },
    );

    final releases = await service.searchRecordingReleases(
      '夜に駆ける',
      artist: 'YOASOBI',
    );

    expect(releases.map((r) => r.title), ['夜に駆ける', 'THE BOOK']);
    expect(releases.first.type, 'Single');
    expect(requested!.queryParameters['query'], contains('artist:"YOASOBI"'));
  });

  test('요청 한도 초과는 재시도 안내 예외로 바꾼다', () async {
    final service = MusicBrainzService.forTesting(
      get: (uri, {headers}) async => http.Response('', 429),
    );
    expect(
      () => service.searchRecordingReleases('곡'),
      throwsA(isA<MusicBrainzServiceException>()),
    );
  });

  test('빈 제목은 요청하지 않는다', () async {
    var called = false;
    final service = MusicBrainzService.forTesting(
      get: (uri, {headers}) async {
        called = true;
        return http.Response('{}', 200);
      },
    );
    expect(await service.searchRecordingReleases('  '), isEmpty);
    expect(called, isFalse);
  });
}
