import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/models/value_objects/release_date.dart';
import 'package:my_album_app/screens/artists/artist_detail_screen.dart';
import 'package:my_album_app/screens/detail_screen.dart';
import 'package:my_album_app/screens/songs/all_songs_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/artist_viewmodel.dart';
import 'package:my_album_app/viewmodels/global_artist_settings.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'song_providers.dart';

void main() {
  // S08 아티스트 상세(시안 artist-detail, PRD 4.11):
  // 사진 겹침 머리, 많이 가진 곡, 디스코그래피 정렬, 정보 편집, 사진 바꾸기·실패, 출처 앨범
  group('S08 ArtistDetailScreen', () {
    late FakeAlbumRepository repository;
    late GlobalArtistSettings settings;
    ImagePickerPlatform? originalImagePicker;

    setUp(() {
      settings = GlobalArtistSettings();
      originalImagePicker = ImagePickerPlatform.instance;
    });

    tearDown(() {
      if (originalImagePicker != null) {
        ImagePickerPlatform.instance = originalImagePicker!;
      }
    });

    Future<void> openArtist(
      WidgetTester tester, {
      required String artistName,
      String? sourceAlbumId,
    }) async {
      final home = HomeViewModel(repository);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repository),
            ChangeNotifierProvider<GlobalArtistSettings>.value(value: settings),
            ChangeNotifierProvider.value(value: home),
            ...songProviders(),
          ],
          child: MaterialApp(
            theme: AppDesign.light,
            home: ArtistDetailScreen(
              artistName: artistName,
              sourceAlbumId: sourceAlbumId,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openMenu(WidgetTester tester, String item) async {
      await tester.tap(find.byTooltip('아티스트 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) =>
        tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find.byType(Scrollable).first,
        );

    testWidgets('사진 위 이름·요약 줄과 많이 가진 곡이 보이고, 모두 보기로 내 곡을 연다', (tester) async {
      repository = FakeAlbumRepository(
        artists: [Artist(name: 'YOASOBI')],
        albums: [
          Album(
            id: 'cd',
            title: 'THE BOOK',
            artists: const ['YOASOBI'],
            tracks: [Track(id: 't1', title: '夜に駆ける')],
          ),
          Album(
            id: 'single',
            title: '夜に駆ける',
            artists: const ['YOASOBI'],
            tracks: [Track(id: 't2', title: '夜に駆ける')],
          ),
        ],
      );
      await openArtist(tester, artistName: 'YOASOBI');

      expect(find.text('YOASOBI'), findsWidgets);
      expect(find.text('앨범 2장 · 내 곡 1곡'), findsOneWidget);
      expect(find.text('많이 가진 곡'), findsOneWidget);
      expect(find.text('앨범 2장'), findsOneWidget);

      await tester.tap(find.text('1곡 모두'));
      await tester.pumpAndSettle();
      expect(find.byType(AllSongsScreen), findsOneWidget);
    });

    testWidgets('아티스트 사진이 없으면 대신 쓰는 앨범 커버를 흐리게 깔고, 고른 사진은 또렷하게 둔다', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('artist_cover');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cover = File('${dir.path}/cover.png')
        ..writeAsBytesSync(base64Decode(_onePixelPng));
      repository = FakeAlbumRepository(
        albums: [
          Album(
            id: 'c1',
            title: 'Cover Album',
            artists: const ['Cover Artist'],
            imagePath: cover.path,
          ),
        ],
      );

      await openArtist(tester, artistName: 'Cover Artist');
      expect(find.byType(ImageFiltered), findsOneWidget);

      // 아티스트 사진을 직접 고른 경우(화면을 새로 만들어 저장소를 다시 읽는다)
      await tester.pumpWidget(const SizedBox());
      repository = FakeAlbumRepository(
        albums: repository.albums,
        artists: [
          Artist(
            id: 'p',
            name: 'Cover Artist',
            imagePath: cover.path,
            albumIds: const ['c1'],
          ),
        ],
      );
      await openArtist(tester, artistName: 'Cover Artist');
      expect(find.byType(ImageFiltered), findsNothing);
      expect(find.bySemanticsLabel('Cover Artist 아티스트 사진'), findsOneWidget);
    });

    testWidgets('앨범이 없는 아티스트는 안내하고 빈 묶음을 숨긴다', (tester) async {
      repository = FakeAlbumRepository(artists: [Artist(name: 'Empty')]);
      await openArtist(tester, artistName: 'Empty');
      expect(find.text('이 아티스트의 앨범이 아직 없어요'), findsOneWidget);
      expect(find.text('많이 가진 곡'), findsNothing);
      expect(find.text('디스코그래피'), findsNothing);
    });

    testWidgets('정보 편집에서 별명과 소속 그룹을 저장하면 정보 묶음에 보인다', (tester) async {
      repository = FakeAlbumRepository(
        artists: [Artist(name: 'Yorushika')],
        albums: [
          Album(id: 'a1', title: 'That Sound', artists: const ['Yorushika']),
        ],
      );
      await openArtist(tester, artistName: 'Yorushika');

      await openMenu(tester, '정보 편집');
      expect(find.text('아티스트 정보 편집'), findsOneWidget);
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == '별명',
        ),
        'ヨルシカ, Yorushika JP',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == '그룹 추가',
        ),
        'Suis',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();

      final saved = repository.getArtistByName('Yorushika');
      expect(saved?.aliases, <String>['ヨルシカ', 'Yorushika JP']);
      expect(saved?.groups, <String>['Suis']);
      await scrollTo(tester, find.text('소속 · Suis'));
      expect(find.text('별명 ヨルシカ · Yorushika JP'), findsOneWidget);
    });

    testWidgets('디스코그래피 정렬 버튼이 발매일 순서를 뒤집는다', (tester) async {
      repository = FakeAlbumRepository(
        artists: [Artist(name: 'Artist A')],
        albums: [
          Album(
            id: 'old',
            title: 'Old Album',
            artists: const ['Artist A'],
            releaseDate: ReleaseDate(DateTime(2015, 3, 1)),
          ),
          Album(
            id: 'new',
            title: 'New Album',
            artists: const ['Artist A'],
            releaseDate: ReleaseDate(DateTime(2023, 7, 15)),
          ),
        ],
      );
      await openArtist(tester, artistName: 'Artist A');
      await scrollTo(tester, find.text('Old Album'));

      // 기본값은 최신순: New가 Old보다 왼쪽
      expect(settings.sortOrder, SortOrder.desc);
      expect(
        tester.getTopLeft(find.text('New Album')).dx,
        lessThan(tester.getTopLeft(find.text('Old Album')).dx),
      );
      await tester.tap(find.text('최신순'));
      await tester.pumpAndSettle();
      expect(settings.sortOrder, SortOrder.asc);
      expect(
        tester.getTopLeft(find.text('Old Album')).dx,
        lessThan(tester.getTopLeft(find.text('New Album')).dx),
      );
    });

    testWidgets('이 페이지를 연 앨범은 표시만 하고 눌러도 이동하지 않는다', (tester) async {
      repository = FakeAlbumRepository(
        artists: [Artist(name: 'Artist B')],
        albums: [
          Album(id: 'src', title: 'Source Album', artists: const ['Artist B']),
          Album(id: 'other', title: 'Other Album', artists: const ['Artist B']),
        ],
      );
      await openArtist(tester, artistName: 'Artist B', sourceAlbumId: 'src');
      await scrollTo(tester, find.text('Source Album'));
      expect(find.text('현재 보고 있는 앨범'), findsOneWidget);

      await tester.tap(find.text('Source Album'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
    });

    testWidgets('사진 바꾸기: 갤러리에서 고른 사진이 저장되고, 지우면 경로가 지워진다', (tester) async {
      const pickedPath = 'C:/tmp/artist_pick.png';
      ImagePickerPlatform.instance = FakeImagePickerPlatform(
        result: XFile(pickedPath),
      );
      repository = FakeAlbumRepository(artists: [Artist(name: 'Artist C')]);
      await openArtist(tester, artistName: 'Artist C');

      await openMenu(tester, '사진 바꾸기');
      await tester.tap(find.text('갤러리에서 고르기'));
      await tester.pumpAndSettle();
      expect(repository.getArtistByName('Artist C')?.imagePath, pickedPath);

      await openMenu(tester, '사진 바꾸기');
      await tester.tap(find.text('사진 지우기'));
      await tester.pumpAndSettle();
      expect(repository.getArtistByName('Artist C')?.imagePath, isNull);
    });

    testWidgets('사진 저장이 실패하면 이유와 다시 시도를 보여 주고, 다시 시도로 저장한다', (tester) async {
      const pickedPath = 'C:/tmp/artist_retry.png';
      ImagePickerPlatform.instance = FakeImagePickerPlatform(
        result: XFile(pickedPath),
      );
      repository = FakeAlbumRepository(artists: [Artist(name: 'Artist E')])
        ..failArtistImageTimes = 1;
      await openArtist(tester, artistName: 'Artist E');

      await openMenu(tester, '사진 바꾸기');
      await tester.tap(find.text('갤러리에서 고르기'));
      await tester.pumpAndSettle();
      expect(find.text('새 사진을 저장하지 못했어요. 이전 사진이 그대로 보여요'), findsOneWidget);
      expect(repository.getArtistByName('Artist E')?.imagePath, isNull);

      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(repository.getArtistByName('Artist E')?.imagePath, pickedPath);
      expect(find.text('다시 시도'), findsNothing);
    });
  });
}

/// 1×1 투명 PNG(커버 파일이 실제로 있어야 머리 사진을 그린다)
const String _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
