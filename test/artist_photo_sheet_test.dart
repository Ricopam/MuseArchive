import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/screens/artists/artist_detail_screen.dart';
import 'package:my_album_app/services/artist_photo_search.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/global_artist_settings.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'artist_photo_search_test.dart' show onePixelPng;
import 'fakes.dart';
import 'song_providers.dart';

http.Response json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

const vocadbHit = {
  'items': [
    {
      'name': 'YOASOBI',
      'artistType': 'Band',
      'mainPicture': {'urlOriginal': 'https://static.vocadb.net/y.jpg'},
    },
  ],
};
const deezerHit = {
  'data': [
    {
      'name': 'YOASOBI',
      'nb_fan': 16047,
      'picture_xl': 'https://cdn-images.dzcdn.net/images/artist/y/1000.jpg',
    },
  ],
};

// 아티스트 사진 찾기 시트(시안 artist-photo-find·--error·--empty)
void main() {
  late FakeAlbumRepository repository;
  late Directory temp;

  setUp(() {
    repository = FakeAlbumRepository(artists: [Artist(name: 'YOASOBI')]);
    temp = Directory.systemTemp.createTempSync('photo_sheet');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  /// 출처별 응답을 정해 둔 검색기. 사진 내려받기에는 1픽셀 PNG를 준다.
  ArtistPhotoSearch fakeSearch({
    required http.Response Function() vocadb,
    required http.Response Function() deezer,
  }) => ArtistPhotoSearch(
    get: (uri, {headers}) async {
      if (uri.host == 'vocadb.net') return vocadb();
      if (uri.host == 'api.deezer.com') return deezer();
      throw StateError('검색 외 요청 없음: $uri');
    },
    send: (request) async => http.StreamedResponse(
      Stream.value(onePixelPng),
      200,
      headers: {'content-type': 'image/png'},
    ),
    tempDir: () async => temp,
  );

  Future<void> openPhotoSheet(
    WidgetTester tester,
    ArtistPhotoSearch search,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repository),
          Provider<ArtistPhotoSearch>.value(value: search),
          ChangeNotifierProvider(create: (_) => GlobalArtistSettings()),
          ChangeNotifierProvider(create: (_) => HomeViewModel(repository)),
          ...songProviders(),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ArtistDetailScreen(artistName: 'YOASOBI'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('아티스트 메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('사진 바꾸기'));
    await tester.pumpAndSettle();
  }

  testWidgets('두 출처 후보를 보이고, 고른 사진을 내려받아 아티스트 사진으로 저장한다', (tester) async {
    await openPhotoSheet(
      tester,
      fakeSearch(vocadb: () => json(vocadbHit), deezer: () => json(deezerHit)),
    );
    expect(find.text('VocaDB · 1장'), findsOneWidget);
    expect(find.text('Deezer · 1장'), findsOneWidget);
    expect(find.text('팬 1.6만'), findsOneWidget);

    // 고르기 전에는 바꾸기 버튼이 꺼져 있다(자동 적용 없음)
    final apply = find.byKey(const ValueKey('photo-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    final deezerPick = find.byKey(
      const ValueKey(
        'photo-pick-deezer-https://cdn-images.dzcdn.net/images/artist/y/1000.jpg',
      ),
    );
    await tester.ensureVisible(deezerPick);
    await tester.pumpAndSettle();
    await tester.tap(deezerPick);
    await tester.pump();
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);

    // 내려받기·이미지 확인은 실제 비동기 작업이라 runAsync로 끝까지 기다린다
    await tester.runAsync(() async {
      await tester.tap(apply);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (repository.getArtistByName('YOASOBI')?.imagePath != null) break;
      }
    });
    await tester.pumpAndSettle();

    expect(repository.getArtistByName('YOASOBI')?.imagePath, endsWith('.png'));
    expect(find.byKey(const ValueKey('photo-apply')), findsNothing);
  });

  testWidgets('한 출처가 실패해도 다른 출처 후보는 보이고, 실패한 출처만 다시 찾는다', (tester) async {
    var deezerCalls = 0;
    await openPhotoSheet(
      tester,
      fakeSearch(
        vocadb: () => json(vocadbHit),
        deezer: () =>
            ++deezerCalls == 1 ? http.Response('busy', 503) : json(deezerHit),
      ),
    );
    expect(find.text('VocaDB · 1장'), findsOneWidget);
    expect(find.text('Deezer를 불러오지 못했어요'), findsOneWidget);

    final retry = find.byKey(const ValueKey('photo-retry-deezer'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Deezer · 1장'), findsOneWidget);
    expect(deezerCalls, 2);
  });

  testWidgets('두 출처 모두 결과가 없으면 다른 표기·갤러리로 안내한다', (tester) async {
    await openPhotoSheet(
      tester,
      fakeSearch(
        vocadb: () => json({'items': []}),
        deezer: () => json({'data': []}),
      ),
    );
    expect(find.text('사진을 찾지 못했어요'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-apply')), findsNothing);
    expect(find.widgetWithText(FilledButton, '갤러리에서 고르기'), findsOneWidget);
  });

  testWidgets('이름을 바꿔 다시 찾으면 그 이름으로 요청한다', (tester) async {
    final queries = <String>[];
    await openPhotoSheet(
      tester,
      ArtistPhotoSearch(
        get: (uri, {headers}) async {
          queries.add(
            uri.queryParameters['query'] ?? uri.queryParameters['q']!,
          );
          return json({'items': [], 'data': []});
        },
        tempDir: () async => temp,
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('photo-query')), '米津玄師');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries, ['YOASOBI', 'YOASOBI', '米津玄師', '米津玄師']);
  });
  testWidgets('휴대폰 화면·글자 2배에서도 시트가 넘치지 않고 버튼이 보인다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openPhotoSheet(
      tester,
      fakeSearch(vocadb: () => json(vocadbHit), deezer: () => json(deezerHit)),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('photo-apply')).hitTestable(),
      findsOneWidget,
    );
  });
}
