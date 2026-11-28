import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/screens/concerts/concert_new_screen.dart';
import 'package:my_album_app/screens/concerts/setlist_import_sheet.dart';
import 'package:my_album_app/services/setlist_fm_service.dart';
import 'package:my_album_app/utils/design_system.dart';

final _body = jsonEncode({
  'setlist': [
    {
      'eventDate': '05-04-2026',
      'url': 'https://www.setlist.fm/setlist/yoasobi/2026/x.html',
      'artist': {'name': 'YOASOBI'},
      'venue': {
        'name': 'MUFG Stadium',
        'city': {'name': 'Tokyo'},
      },
      'sets': {
        'set': [
          {
            'song': [
              {'name': 'Yoru ni Kakeru'},
              {'name': 'Intro', 'tape': true},
              {'name': 'Shukufuku'},
            ],
          },
          {
            'song': [
              {'name': 'Idol'},
            ],
          },
        ],
      },
    },
    {
      'eventDate': '01-01-2026',
      'sets': {'set': []},
    },
  ],
});

SetlistFmService service({
  int status = 200,
  String? key = 'k',
  void Function(Uri, Map<String, String>?)? onRequest,
  Future<http.Response> Function()? respond,
}) => SetlistFmService(
  keyProvider: () async => key,
  get: (uri, {headers}) {
    onRequest?.call(uri, headers);
    return respond?.call() ??
        Future.value(http.Response.bytes(utf8.encode(_body), status));
  },
);

void main() {
  group('SetlistFmService', () {
    test('날짜 형식을 바꿔 요청하고 곡(녹음 tape 제외)·장소·주소를 읽는다', () async {
      late Uri uri;
      late Map<String, String>? headers;
      final results = await service(
        onRequest: (u, h) {
          uri = u;
          headers = h;
        },
      ).search(artist: 'YOASOBI', date: '2026-04-05');

      expect(uri.queryParameters['date'], '05-04-2026');
      expect(headers!['x-api-key'], 'k');
      expect(results, hasLength(1)); // 곡 없는 셋리스트는 뺀다
      final s = results.single;
      expect(s.songs, ['Yoru ni Kakeru', 'Shukufuku', 'Idol']);
      expect(s.date, '2026-04-05');
      expect(s.venue, 'MUFG Stadium');
      expect(s.city, 'Tokyo');
      expect(s.url, contains('setlist.fm/setlist'));
    });

    test('결과 없음(404)은 빈 목록', () async {
      expect(await service(status: 404).search(artist: 'x'), isEmpty);
    });

    test('키 없음·키 오류·요청 한도는 종류별 예외', () async {
      Future<SetlistFmErrorKind> kindOf(SetlistFmService s) async {
        try {
          await s.search(artist: 'x');
        } on SetlistFmException catch (e) {
          return e.kind;
        }
        fail('예외가 나야 함');
      }

      expect(await kindOf(service(key: '')), SetlistFmErrorKind.missingKey);
      expect(await kindOf(service(status: 403)), SetlistFmErrorKind.auth);
      expect(await kindOf(service(status: 429)), SetlistFmErrorKind.rateLimit);
    });

    test('지연은 한 번 더 시도하고, 두 번째 응답의 키 오류는 그대로 알린다', () async {
      var calls = 0;
      final s = SetlistFmService(
        keyProvider: () async => 'k',
        timeout: const Duration(milliseconds: 10),
        get: (uri, {headers}) async {
          calls++;
          if (calls == 1) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          return http.Response('', 401);
        },
      );
      await expectLater(
        s.search(artist: 'x'),
        throwsA(
          isA<SetlistFmException>().having(
            (e) => e.kind,
            'kind',
            SetlistFmErrorKind.auth,
          ),
        ),
      );
      expect(calls, 2);
    });
  });

  testWidgets('불러오기 시트: 결과를 골라 곡·출처·공연 정보를 돌려준다', (tester) async {
    ImportedSongs? imported;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              imported = await setlistFmOption(
                service(),
              ).load(context, artist: 'YOASOBI', date: '2026-04-05');
            },
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    final importButton = find.byKey(const ValueKey('setlist-import'));
    expect(tester.widget<FilledButton>(importButton).onPressed, isNull);
    await tester.tap(find.text('YOASOBI · 2026-04-05'));
    await tester.pump();
    await tester.tap(importButton);
    await tester.pumpAndSettle();

    expect(imported!.titles, ['Yoru ni Kakeru', 'Shukufuku', 'Idol']);
    expect(imported!.source, ConcertSource.setlistFm);
    expect(imported!.sourceUrl, contains('setlist.fm'));
    expect(imported!.venue, 'MUFG Stadium, Tokyo');
  });

  testWidgets('불러오기 시트: 키가 없으면 설정 이동을 안내한다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Scaffold(
          body: SetlistImportSheet(
            service: service(key: null),
            initialArtist: 'YOASOBI',
            initialDate: '',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('설정에서 setlist.fm API 키를 넣어 주세요'), findsOneWidget);
    expect(find.text('설정으로 가기'), findsOneWidget);
  });

  testWidgets('불러오기 시트: 네트워크 오류면 결과 대신 이유와 다시 시도를 보이고, 다시 시도로 불러온다', (
    tester,
  ) async {
    // 시안 setlist-import--error: 연결 실패 → 다시 시도(키 오류와 구분)
    var calls = 0;
    final flaky = SetlistFmService(
      keyProvider: () async => 'k',
      get: (uri, {headers}) async {
        calls++;
        if (calls == 1) throw const SocketException('연결 끊김(테스트)');
        return http.Response.bytes(utf8.encode(_body), 200);
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Scaffold(
          body: SetlistImportSheet(
            service: flaky,
            initialArtist: 'YOASOBI',
            initialDate: '',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.text('설정으로 가기'), findsNothing);
    expect(find.text('YOASOBI · 2026-04-05'), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('YOASOBI · 2026-04-05'), findsOneWidget);
  });
}
