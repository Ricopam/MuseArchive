import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/services/spotify_playlist_service.dart';
import 'package:my_album_app/screens/concerts/spotify_import_sheet.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/utils/sha256.dart';

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

/// 메모리 토큰 저장 + 요청 기록을 갖춘 테스트용 서비스
class _Harness {
  _Harness({
    this.clientId = 'cid',
    SpotifyUserToken? token,
    required this.onGet,
    this.now,
  }) : token = token;

  final String? clientId;
  SpotifyUserToken? token;
  final http.Response Function(Uri uri, String? auth) onGet;
  final DateTime? now;
  final posts = <Map<String, String>>[];

  late final service = SpotifyPlaylistService(
    clientIdProvider: () async => clientId,
    loadToken: () async => token,
    saveToken: (t) async => token = t,
    now: () => now ?? DateTime(2026, 11, 28, 12),
    get: (uri, {headers}) async => onGet(uri, headers?['Authorization']),
    post: (uri, {headers, body}) async {
      posts.add(Map<String, String>.from(body as Map));
      return json({
        'access_token': 'new-access',
        'refresh_token': 'new-refresh',
        'expires_in': 3600,
      });
    },
    authorizer: (authorizeUrl, redirect) async {
      final state = authorizeUrl.queryParameters['state'];
      return redirect.replace(
        queryParameters: {'code': 'auth-code', 'state': state},
      );
    },
  );
}

SpotifyUserToken validToken() => SpotifyUserToken(
  accessToken: 'old-access',
  refreshToken: 'old-refresh',
  expiresAt: DateTime(2026, 11, 28, 13),
);

void main() {
  group('SHA-256', () {
    test('표준 시험 값', () {
      expect(
        hex(sha256(const [])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        hex(sha256(ascii.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      // 64바이트를 넘는 입력(블록 두 개)
      expect(
        hex(sha256(ascii.encode('a' * 100))),
        '2816597888e4a0d3a36b82b83316ab32680eb8f00f8cd3b904d681246d285a0e',
      );
    });

    // 기준값: Python hashlib.sha256 + base64url(패딩 제거)로 계산한 값
    test('PKCE code_challenge는 표준 SHA-256 + base64url과 같다', () {
      final challenge = base64Url
          .encode(
            sha256(ascii.encode('dBjftJeZ4CVP-mJ92K27uhbUJU1p1r_wW1gFWFOEjXk')),
          )
          .replaceAll('=', '');
      expect(challenge, 'ngF5GsXcbwljx6u133FFr3Xht9xooA_DuaX_3QwODtc');
    });
  });

  group('SpotifyPlaylistService', () {
    test('링크·URI에서 플레이리스트 id를 꺼낸다', () {
      expect(
        SpotifyPlaylistService.playlistIdFrom(
          'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=abc',
        ),
        '37i9dQZF1DXcBWIGoYBM5M',
      );
      expect(
        SpotifyPlaylistService.playlistIdFrom(
          'spotify:playlist:37i9dQZF1DXcBWIGoYBM5M',
        ),
        '37i9dQZF1DXcBWIGoYBM5M',
      );
      expect(SpotifyPlaylistService.playlistIdFrom('아무 글'), isNull);
    });

    test('로그인: 인증 코드와 code_verifier로 토큰을 받아 저장한다', () async {
      final h = _Harness(onGet: (_, _) => json({}));
      await h.service.login();
      final form = h.posts.single;
      expect(form['grant_type'], 'authorization_code');
      expect(form['code'], 'auth-code');
      expect(form['code_verifier'], hasLength(64));
      expect(form['client_id'], 'cid');
      expect(h.token!.accessToken, 'new-access');
    });

    test('곡 목록: 여러 쪽을 이어 읽고 팟캐스트 회차는 뺀다', () async {
      final h = _Harness(
        token: validToken(),
        onGet: (uri, auth) {
          expect(auth, 'Bearer old-access');
          if (!uri.path.endsWith('/items')) return json({'name': '도쿄 공연 셋리스트'});
          if (uri.queryParameters['offset'] == '50') {
            return json({
              'items': [
                {
                  'item': {'name': 'Idol', 'type': 'track'},
                },
              ],
              'next': null,
            });
          }
          return json({
            'items': [
              {
                'item': {'name': '夜に駆ける', 'type': 'track'},
              },
              {
                'item': {'name': '라디오', 'type': 'episode'},
              },
            ],
            'next':
                'https://api.spotify.com/v1/playlists/abcdefghij12/items?offset=50',
          });
        },
      );
      final playlist = await h.service.fetch(
        'https://open.spotify.com/playlist/abcdefghij12',
      );
      expect(playlist.name, '도쿄 공연 셋리스트');
      expect(playlist.titles, ['夜に駆ける', 'Idol']);
    });

    test('남의 플레이리스트(403)는 복사 방법을 안내한다', () async {
      final h = _Harness(
        token: validToken(),
        onGet: (uri, _) => uri.path.endsWith('/items')
            ? http.Response('', 403)
            : json({'name': 'x'}),
      );
      await expectLater(
        h.service.fetch('spotify:playlist:abcdefghij12'),
        throwsA(
          isA<SpotifyImportException>()
              .having((e) => e.kind, 'kind', SpotifyImportErrorKind.notOwner)
              .having((e) => e.message, 'message', contains('다른 플레이리스트에 추가')),
        ),
      );
    });

    test('만료(401)면 한 번 갱신해 다시 요청한다', () async {
      final h = _Harness(
        token: validToken(),
        onGet: (uri, auth) {
          if (auth == 'Bearer old-access') return http.Response('', 401);
          return uri.path.endsWith('/items')
              ? json({'items': [], 'next': null})
              : json({'name': 'ok'});
        },
      );
      final playlist = await h.service.fetch('spotify:playlist:abcdefghij12');
      expect(playlist.name, 'ok');
      expect(h.posts.single['grant_type'], 'refresh_token');
      expect(h.token!.accessToken, 'new-access');
    });

    test('Client ID가 없으면 로그인하지 않고 설정을 안내한다', () async {
      final h = _Harness(clientId: '', onGet: (_, _) => json({}));
      await expectLater(
        h.service.login(),
        throwsA(
          isA<SpotifyImportException>().having(
            (e) => e.kind,
            'kind',
            SpotifyImportErrorKind.missingClientId,
          ),
        ),
      );
    });
  });

  testWidgets('불러오기 시트: 로그인 필요 → 로그인 → 불러오기', (tester) async {
    final h = _Harness(
      onGet: (uri, _) => uri.path.endsWith('/items')
          ? json({
              'items': [
                {
                  'item': {'name': '群青', 'type': 'track'},
                },
              ],
              'next': null,
            })
          : json({'name': '내 공연 목록'}),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Scaffold(body: SpotifyImportSheet(service: h.service)),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('spotify-link')),
      'https://open.spotify.com/playlist/abcdefghij12',
    );
    await tester.tap(find.byKey(const ValueKey('spotify-import')));
    await tester.pumpAndSettle();
    expect(find.text('Spotify에 로그인해 주세요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('spotify-login')));
    await tester.pumpAndSettle();
    expect(h.token, isNotNull);
    expect(find.byKey(const ValueKey('spotify-error')), findsNothing);
  });
}
