import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:my_album_app/services/artist_photo_search.dart';

/// 1x1 투명 PNG(이미지로 열리는 가장 작은 파일)
final Uint8List onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  // 아티스트 사진 찾기(시안 artist-photo-find): VocaDB·Deezer 후보 검색과 내려받기
  test('VocaDB: 사진 있는 아티스트만 종류 이름과 함께 후보가 된다', () async {
    Uri? requested;
    final search = ArtistPhotoSearch(
      get: (uri, {headers}) async {
        requested = uri;
        return json({
          'items': [
            {
              'name': 'YOASOBI',
              'artistType': 'Band',
              'mainPicture': {'urlOriginal': 'https://static.vocadb.net/a.jpg'},
            },
            {'name': '사진 없음', 'artistType': 'Producer'},
          ],
        });
      },
    );
    final found = await search.search(ArtistPhotoSource.vocadb, ' YOASOBI ');
    expect(found.map((c) => c.name), ['YOASOBI']);
    expect(found.single.detail, '밴드');
    expect(requested!.host, 'vocadb.net');
    expect(requested!.queryParameters['query'], 'YOASOBI');
  });

  test('Deezer: 기본 그림(사진 없음)은 빼고 팬 수를 보인다', () async {
    final search = ArtistPhotoSearch(
      get: (uri, {headers}) async => json({
        'data': [
          {
            'name': 'YOASOBI',
            'nb_fan': 131549,
            'picture_xl':
                'https://cdn-images.dzcdn.net/images/artist/abc/1000x1000.jpg',
          },
          {
            'name': '사진 없음',
            'nb_fan': 3,
            'picture_xl':
                'https://cdn-images.dzcdn.net/images/artist//1000x1000.jpg',
          },
        ],
      }),
    );
    final found = await search.search(ArtistPhotoSource.deezer, 'YOASOBI');
    expect(found.map((c) => c.name), ['YOASOBI']);
    expect(found.single.detail, '팬 13만');
  });

  test('빈 이름은 요청하지 않는다', () async {
    var called = false;
    final search = ArtistPhotoSearch(
      get: (uri, {headers}) async {
        called = true;
        return json({});
      },
    );
    expect(await search.search(ArtistPhotoSource.deezer, '  '), isEmpty);
    expect(called, isFalse);
  });

  test('서버 오류·네트워크 오류는 출처 이름이 든 예외가 된다', () async {
    final failing = ArtistPhotoSearch(
      get: (uri, {headers}) async => http.Response('busy', 503),
    );
    await expectLater(
      failing.search(ArtistPhotoSource.deezer, 'x'),
      throwsA(
        isA<ArtistPhotoSearchException>().having(
          (e) => e.message,
          'message',
          'Deezer를 불러오지 못했어요',
        ),
      ),
    );
    final offline = ArtistPhotoSearch(
      get: (uri, {headers}) async => throw const SocketException('down'),
    );
    await expectLater(
      offline.search(ArtistPhotoSource.vocadb, 'x'),
      throwsA(isA<ArtistPhotoSearchException>()),
    );
  });

  group('내려받기', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('photo_test'));
    tearDown(() => temp.deleteSync(recursive: true));

    /// 사진 요청에 정해 둔 응답을 스트림으로 준다(요청은 sent에 남긴다)
    final sent = <http.BaseRequest>[];
    ArtistPhotoSearch withImage(http.Response response) => ArtistPhotoSearch(
      send: (request) async {
        sent.add(request);
        return http.StreamedResponse(
          Stream.value(response.bodyBytes),
          response.statusCode,
          contentLength: response.bodyBytes.length,
          headers: response.headers,
        );
      },
      tempDir: () async => temp,
    );

    const candidate = ArtistPhotoCandidate(
      source: ArtistPhotoSource.deezer,
      name: 'YOASOBI',
      detail: '',
      imageUrl: 'https://cdn.example/a.png',
    );

    test('이미지면 임시 파일로 저장한다', () async {
      final file = await withImage(
        http.Response.bytes(
          onePixelPng,
          200,
          headers: {'content-type': 'image/png'},
        ),
      ).download(candidate);
      expect(file.existsSync(), isTrue);
      expect(file.path, endsWith('.png'));
      expect(file.readAsBytesSync(), onePixelPng);
      // 리다이렉트로 http 주소에 넘어가지 않도록 따라가지 않는다
      expect(sent.last.followRedirects, isFalse);
    });

    test('10MB를 넘는 응답은 받는 도중에 끊고 실패한다', () async {
      var chunksRead = 0;
      Stream<List<int>> huge() async* {
        for (var i = 0; i < 100; i++) {
          chunksRead++;
          yield Uint8List(1024 * 1024);
        }
      }

      final search = ArtistPhotoSearch(
        send: (request) async => http.StreamedResponse(
          huge(),
          200,
          headers: {'content-type': 'image/jpeg'},
        ),
        tempDir: () async => temp,
      );
      await expectLater(
        search.download(candidate),
        throwsA(isA<ArtistPhotoSearchException>()),
      );
      expect(chunksRead, lessThan(20));
      expect(temp.listSync(), isEmpty);
    });

    test('임시 폴더에 쓰지 못해도 같은 안내 예외로 바꾼다', () async {
      final search = ArtistPhotoSearch(
        send: (request) async => http.StreamedResponse(
          Stream.value(onePixelPng),
          200,
          headers: {'content-type': 'image/png'},
        ),
        tempDir: () async => Directory('${temp.path}/없는/폴더'),
      );
      await expectLater(
        search.download(candidate),
        throwsA(isA<ArtistPhotoSearchException>()),
      );
    });

    test('이미지가 아니거나 열리지 않으면 저장하지 않고 실패한다', () async {
      for (final response in [
        http.Response('<html>', 200, headers: {'content-type': 'text/html'}),
        http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'image/jpeg'},
        ),
        http.Response.bytes(
          onePixelPng,
          404,
          headers: {'content-type': 'image/png'},
        ),
      ]) {
        await expectLater(
          withImage(response).download(candidate),
          throwsA(isA<ArtistPhotoSearchException>()),
        );
      }
      expect(temp.listSync(), isEmpty);
    });

    test('https가 아닌 주소는 요청하지 않는다', () async {
      var called = false;
      final search = ArtistPhotoSearch(
        send: (request) async {
          called = true;
          return http.StreamedResponse(const Stream.empty(), 200);
        },
        tempDir: () async => temp,
      );
      await expectLater(
        search.download(
          const ArtistPhotoCandidate(
            source: ArtistPhotoSource.vocadb,
            name: 'x',
            detail: '',
            imageUrl: 'http://insecure.example/a.jpg',
          ),
        ),
        throwsA(isA<ArtistPhotoSearchException>()),
      );
      expect(called, isFalse);
    });
  });
}
