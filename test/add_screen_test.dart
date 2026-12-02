import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/add/album_name_search_sheet.dart';
import 'package:my_album_app/screens/add_screen.dart';
import 'package:my_album_app/services/discogs_service.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/services/musicbrainz_service.dart';
import 'package:my_album_app/services/spotify_service.dart';
import 'package:my_album_app/services/vocadb_service.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/album_form_viewmodel.dart';
import 'package:my_album_app/viewmodels/album_name_search_viewmodel.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AddScreen', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('autosaves a new album after title and artist are entered', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();

      await tester.pumpWidget(
        _buildAddScreenApp(repository: repository, child: const AddScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Unhappy Refrain',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'wowaka');
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(repository.addCalls, 1);
      expect(repository.lastAddedAlbum?.title, 'Unhappy Refrain');
      expect(repository.lastAddedAlbum?.artists, <String>['wowaka']);
    });

    testWidgets('필수 칸을 적었다 지우면 그 칸 아래에 알리고, 아티스트는 미리 채울 수 있다', (
      WidgetTester tester,
    ) async {
      // 시안 add-album--error: 문제 칸만 오류로 바뀐다 / 아티스트 페이지의 '앨범 추가'는 아티스트를 미리 채운다
      final repository = _FakeAlbumRepository();
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          child: const AddScreen(prefillArtist: 'YOASOBI'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('YOASOBI'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'THE BOOK');
      await tester.enterText(find.byType(TextFormField).at(0), '');
      await tester.pump();
      expect(find.text('앨범 제목을 적어 주세요'), findsOneWidget);
      expect(repository.addCalls, 0);
    });

    testWidgets('does not autosave while required artist is missing', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();

      await tester.pumpWidget(
        _buildAddScreenApp(repository: repository, child: const AddScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Only Title');
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(repository.addCalls, 0);
      expect(repository.updateCalls, 0);
    });

    testWidgets(
      'shows validation feedback and does not autosave separator-only artists',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();

        await tester.pumpWidget(
          _buildAddScreenApp(repository: repository, child: const AddScreen()),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Only Separators',
        );
        await tester.enterText(find.byType(TextFormField).at(2), ' , , ');
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.addCalls, 0);
        expect(repository.updateCalls, 0);
        expect(find.text('아티스트 이름을 입력해주세요.'), findsOneWidget);
      },
    );

    testWidgets('autosaves comma-separated artists as a trimmed list', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();

      await tester.pumpWidget(
        _buildAddScreenApp(repository: repository, child: const AddScreen()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Multi Artist');
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'wowaka, hachi, , DECO*27',
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(repository.addCalls, 1);
      expect(repository.lastAddedAlbum?.artists, <String>[
        'wowaka',
        'hachi',
        'DECO*27',
      ]);
    });

    testWidgets(
      'autosaves edits through repository.update for existing albums',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-1',
          title: 'Old Title',
          artists: const <String>['wowaka'],
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).at(0), 'New Title');
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.updateCalls, 1);
        expect(repository.lastUpdatedAlbumId, 'album-1');
        expect(repository.lastUpdatedAlbum?.title, 'New Title');
        expect(repository.addCalls, 0);
      },
    );

    testWidgets('back navigation saves pending valid input before popping', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();

      await tester.pumpWidget(
        _buildAddScreenLauncherApp(
          repository: repository,
          child: const AddScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open AddScreen'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'World 0123456789',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'sasakure.UK');

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(repository.addCalls, 1);
      expect(find.text('Open AddScreen'), findsOneWidget);
    });

    testWidgets('back navigation keeps input visible when save fails', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository(
        addFailure: Exception('disk full'),
      );

      await tester.pumpWidget(
        _buildAddScreenLauncherApp(
          repository: repository,
          child: const AddScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open AddScreen'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'No Pop Album');
      await tester.enterText(find.byType(TextFormField).at(2), 'wowaka');

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(repository.addCalls, 1);
      expect(find.text('앨범 추가'), findsOneWidget);
      expect(find.text('Open AddScreen'), findsNothing);
      expect(find.text('No Pop Album'), findsOneWidget);
      expect(find.textContaining('앨범 저장에 실패했습니다'), findsOneWidget);
    });

    testWidgets(
      'back navigation skips saving when required fields are missing',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();

        await tester.pumpWidget(
          _buildAddScreenLauncherApp(
            repository: repository,
            child: const AddScreen(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open AddScreen'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).at(0), 'Only Title');

        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(repository.addCalls, 0);
        expect(repository.updateCalls, 0);
        expect(find.text('Open AddScreen'), findsOneWidget);
      },
    );

    testWidgets(
      'back navigation keeps the form when artists are separator-only',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();

        await tester.pumpWidget(
          _buildAddScreenLauncherApp(
            repository: repository,
            child: const AddScreen(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open AddScreen'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).at(0), 'Keep Me');
        await tester.enterText(find.byType(TextFormField).at(2), ' , , ');

        await tester.pageBack();
        await tester.pumpAndSettle();

        // 저장 없이 종료하지 않고 폼에 머물러 입력 보존·수정을 유도한다
        expect(repository.addCalls, 0);
        expect(repository.updateCalls, 0);
        expect(find.text('앨범 추가'), findsOneWidget);
        expect(find.text('Keep Me'), findsOneWidget);
        expect(find.text('Open AddScreen'), findsNothing);
        expect(find.text('아티스트 이름을 입력해주세요.'), findsOneWidget);
      },
    );

    testWidgets('searches and autosaves when barcode scan returns a value', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        barcodeAlbumResult: Album(
          title: 'Barcode Album',
          artists: const <String>['Barcode Artist'],
        ),
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(barcodeScan: () async => '8801234567890'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.qrcode_viewfinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.barcodeSearchCalls, 1);
      expect(viewModel.lastBarcodeQuery, '8801234567890');
      expect(repository.addCalls, 1);
      expect(repository.lastAddedAlbum?.title, 'Barcode Album');
      expect(repository.lastAddedAlbum?.artists, const <String>[
        'Barcode Artist',
      ]);
    });

    testWidgets('does nothing when barcode scan is cancelled', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(repository: repository);

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(barcodeScan: () async => null),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.qrcode_viewfinder));
      await tester.pumpAndSettle();

      expect(viewModel.barcodeSearchCalls, 0);
      expect(repository.addCalls, 0);
      expect(repository.updateCalls, 0);
    });

    testWidgets('does not autosave when barcode lookup fails', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'Discogs 요청에 실패했습니다. 상태 코드: 429';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-barcode-error',
        title: 'Sand Planet',
        artists: const <String>['hachi'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        barcodeSearchError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: existingAlbum,
            barcodeScan: () async => '8801234567890',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.qrcode_viewfinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.barcodeSearchCalls, 1);
      expect(find.text(errorMessage), findsOneWidget);
      expect(repository.addCalls, 0);
      expect(repository.updateCalls, 0);
    });

    testWidgets('shows guidance when Spotify link search is not configured', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        spotifyConfigured: false,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: const AddScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final spotifyLinkSearch = find.byTooltip('Spotify에서 링크 검색');
      await tester.scrollUntilVisible(
        spotifyLinkSearch,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(spotifyLinkSearch.first);
      await tester.pumpAndSettle();

      expect(find.text('설정에서 Spotify 키를 입력해주세요.'), findsOneWidget);
      expect(viewModel.spotifySearchCalls, 0);
    });

    testWidgets('applies a Spotify link from search results and autosaves it', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-spotify',
        title: 'Unhappy Refrain',
        artists: const <String>['wowaka'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        spotifyConfigured: true,
        spotifyResults: <Map<String, String>>[
          <String, String>{
            'title': 'Unhappy Refrain',
            'artist': 'wowaka',
            'release_date': '2011-05-18',
            'external_url': 'https://open.spotify.com/album/unhappy-refrain',
            'image_url': '',
          },
        ],
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      final spotifyLinkSearch = find.byTooltip('Spotify에서 링크 검색');
      await tester.scrollUntilVisible(
        spotifyLinkSearch,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(spotifyLinkSearch.first);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
      await tester.pumpAndSettle();

      expect(viewModel.lastSpotifyQuery, 'Unhappy Refrain');
      expect(find.text('Spotify 링크 검색 결과'), findsOneWidget);

      final spotifyResultTitle = find.text('Unhappy Refrain').last;
      await tester.ensureVisible(spotifyResultTitle);
      await tester.tap(spotifyResultTitle);
      await tester.pump();

      expect(find.text('Spotify 링크가 적용되었습니다.'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(repository.updateCalls, 1);
      expect(
        repository.lastUpdatedAlbum?.linkUrl,
        'https://open.spotify.com/album/unhappy-refrain',
      );
    });

    testWidgets('shows Spotify link search errors before empty guidance', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-spotify-error',
        title: 'Unhappy Refrain',
        artists: const <String>['wowaka'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        spotifyConfigured: true,
        spotifySearchError: 'Spotify 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.',
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      final spotifyLinkSearch = find.byTooltip('Spotify에서 링크 검색');
      await tester.scrollUntilVisible(
        spotifyLinkSearch,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(spotifyLinkSearch.first);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
      await tester.pumpAndSettle();

      expect(viewModel.lastSpotifyQuery, 'Unhappy Refrain');
      expect(
        find.text('Spotify 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.'),
        findsOneWidget,
      );
      expect(find.text('검색 결과가 없습니다.'), findsNothing);
      expect(find.text('Spotify 링크 검색 결과'), findsNothing);
      expect(repository.updateCalls, 0);
    });

    testWidgets('shows Spotify image search errors before empty guidance', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-spotify-image-error',
        title: 'Unhappy Refrain',
        artists: const <String>['wowaka'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        spotifyConfigured: true,
        spotifySearchError: 'Spotify 요청 한도를 초과했습니다. 잠시 후 다시 시도해주세요.',
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.camera));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify에서 검색'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
      await tester.pumpAndSettle();

      expect(viewModel.lastSpotifyQuery, 'Unhappy Refrain');
      expect(
        find.text('Spotify 요청 한도를 초과했습니다. 잠시 후 다시 시도해주세요.'),
        findsOneWidget,
      );
      expect(find.text('검색 결과가 없습니다.'), findsNothing);
      expect(find.text('Spotify 검색 결과'), findsNothing);
      expect(repository.updateCalls, 0);
    });

    testWidgets('saves a picked gallery image for an existing album', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-image',
        title: 'Sandbox',
        artists: const <String>['DECO*27'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        pickedImagePath: r'C:\tmp\picked_cover.png',
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.camera));
      await tester.pumpAndSettle();
      await tester.tap(find.text('사진 보관함에서 선택'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.pickImageCalls, 1);
      expect(repository.updateCalls, 1);
      expect(
        repository.lastUpdatedAlbum?.imagePath,
        r'C:\tmp\picked_cover.png',
      );
    });

    testWidgets(
      'prefills the name search with trimmed artist and title and searches every source',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-discogs-prefill',
          title: '  Unhappy Refrain  ',
          artists: const <String>['  wowaka  '],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          discogsSearchResults: const <Map<String, dynamic>>[],
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester);

        // 검색칸 하나에 '아티스트 제목'을 다듬어 채우고, 열자마자 세 출처를 함께 찾는다
        final field = tester.widget<CupertinoSearchTextField>(
          find.byKey(const ValueKey('name-search-field')),
        );
        expect(field.controller?.text, 'wowaka Unhappy Refrain');
        expect(viewModel.discogsSearchCalls, 1);
        expect(viewModel.vocadbSearchCalls, 1);
        expect(viewModel.musicBrainzSearchCalls, 1);
        expect(viewModel.lastDiscogsQuery, 'wowaka Unhappy Refrain');
        expect(
          find.byKey(const ValueKey('search-empty-discogs')),
          findsOneWidget,
        );
      },
    );

    testWidgets('이름으로 찾기: 고른 정보로 덮어쓰고 바뀐 항목과 되돌리기를 보인다', (tester) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-fill-undo',
        title: 'Before Title',
        artists: const <String>['Before Artist'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'mb-1',
            'title': 'After Title',
            'artist': 'X',
          },
        ],
        loadedMusicBrainzAlbumResult: existingAlbum.copyWith(
          title: 'After Title',
          tracks: [
            Track(title: 'one'),
            Track(title: 'two'),
          ],
        ),
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);
      await tester.tap(
        find.byKey(const ValueKey('search-result-musicBrainz-mb-1')),
      );
      await tester.pumpAndSettle();

      // 시트가 닫히고 위쪽 알림에 바뀐 항목과 되돌리기가 보인다
      expect(find.byKey(const ValueKey('name-search-field')), findsNothing);
      expect(find.text('제목·수록곡 2곡을 바꿨어요'), findsOneWidget);
      expect(viewModel.currentAlbum?.title, 'After Title');

      await tester.tap(find.byKey(const ValueKey('fill-undo')));
      await tester.pumpAndSettle();
      expect(viewModel.currentAlbum?.title, 'Before Title');
      expect(viewModel.currentAlbum?.tracks, isEmpty);
      expect(find.byKey(const ValueKey('fill-undo')), findsNothing);

      // 되돌린 값이 자동 저장으로 저장소에도 반영된다
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repository.lastUpdatedAlbum?.title, 'Before Title');
      expect(repository.lastUpdatedAlbum?.tracks, isEmpty);
    });

    testWidgets('공연 곡 시트에서 고른 앨범으로 열면 바로 채우고 위시리스트로 저장한다', (tester) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(repository: repository);

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: const AddScreen(
            isWishlist: true,
            pickOnOpen: AlbumSearchPicked(
              AlbumSearchSource.musicBrainz,
              'mb-9',
              'THE BOOK',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(viewModel.lastMusicBrainzAlbumId, 'mb-9');
      expect(viewModel.currentAlbum?.title, 'Loaded MusicBrainz Album');
      // 채운 뒤 자동 저장: 새 기록이 위시리스트로 생긴다
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repository.lastAddedAlbum?.title, 'Loaded MusicBrainz Album');
      expect(repository.lastAddedAlbum?.isWishlist, isTrue);
    });

    testWidgets('새 앨범에서 채운 뒤 되돌리면 채우기로 저장된 기록을 버리고 빈 칸 오류도 띄우지 않는다', (
      tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'mb-1', 'title': 'Found', 'artist': 'X'},
        ],
      );
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: const AddScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester);
      await tester.enterText(
        find.byKey(const ValueKey('name-search-field')),
        'Found',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('search-result-musicBrainz-mb-1'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      // 채운 값은 자동 저장으로 새 기록이 된다
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repository.addCalls, 1);
      final createdId = repository.lastAddedAlbum!.id;

      final announcements = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
            message,
          ) async {
            final data = (message as Map)['data'] as Map;
            if (message['type'] == 'announce') {
              announcements.add(data['message'] as String);
            }
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<dynamic>(
              SystemChannels.accessibility,
              null,
            ),
      );

      await tester.tap(find.byKey(const ValueKey('fill-undo')));
      await tester.pumpAndSettle();
      expect(announcements, ['채우기 전으로 되돌렸어요']);

      // 되돌린 빈 양식은 저장할 수 없으니 채우기로 생긴 기록을 버린다
      expect(repository.deleted.map((d) => d.id), [createdId]);
      // 표지는 바뀌지 않았으니 양식이 쓰는 파일을 남긴다
      expect(repository.deleted.single.preserveFiles, isTrue);
      expect(viewModel.currentAlbum?.title, isEmpty);
      // 처음 연 빈 칸처럼 오류를 띄우지 않는다
      expect(find.text('앨범 제목을 적어 주세요'), findsNothing);
      expect(find.text('아티스트를 적어 주세요'), findsNothing);
      // 사라진 되돌리기 대신 '이름으로 검색'에 포커스를 둔다
      expect(FocusManager.instance.primaryFocus?.debugLabel, '이름으로 검색');

      // 나중에 다시 저장되거나 지운 기록을 고쳐 쓰지 않는다
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repository.addCalls, 1);
      expect(repository.updateCalls, 0);
    });

    testWidgets('이미 있던 앨범은 되돌려도 기록을 버리지 않는다', (tester) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-keep',
        title: 'Before',
        artists: const <String>['A'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 'mb-1', 'title': 'After', 'artist': 'X'},
        ],
      );
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);
      await tester.tap(
        find.byKey(const ValueKey('search-result-musicBrainz-mb-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('fill-undo')));
      await tester.pumpAndSettle();

      expect(repository.deleted, isEmpty);
      expect(viewModel.currentAlbum?.title, 'Before');
    });

    testWidgets('표지 사진 칸은 화면 읽기에 할 일을 이름으로 알린다', (tester) async {
      final repository = _FakeAlbumRepository();
      await tester.pumpWidget(
        _buildAddScreenApp(repository: repository, child: const AddScreen()),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.bySemanticsLabel('표지 사진 넣기')),
        isSemantics(label: '표지 사진 넣기', isButton: true, hasTapAction: true),
      );
    });

    testWidgets('이름으로 찾기: 다시 시도를 누르면 사라질 버튼 대신 출처 제목에 포커스를 둔다', (tester) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchError: 'MusicBrainz 응답이 지연되고 있습니다.',
        vocadbSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'title': 'V', 'artist': 'Y'},
        ],
      );
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: Album(
              id: 'album-retry',
              title: 'Q',
              artists: const <String>['Y'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openNameSearch(tester);

      // 결과가 온 출처 제목은 바뀌면 읽히는 영역(결과 도착을 알린다)
      expect(
        tester.getSemantics(find.text('VocaDB · 1건')),
        isSemantics(isHeader: true, isLiveRegion: true),
      );

      final retry = find.descendant(
        of: find.byKey(const ValueKey('search-failed-musicBrainz')),
        matching: find.text('다시 시도'),
      );
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(viewModel.musicBrainzSearchCalls, 2);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'MusicBrainz 결과');
    });

    testWidgets('이름으로 찾기: 전체에서는 앞 두 건만 보이고 더 보기로 그 출처만 본다', (tester) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchResults: [
          for (var i = 0; i < 5; i++)
            <String, dynamic>{'id': 'mb-$i', 'title': 'MB $i'},
        ],
      );
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: Album(id: 'x', title: 'T', artists: const ['A']),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester);
      expect(find.text('MB 1'), findsOneWidget);
      expect(find.text('MB 2'), findsNothing);
      expect(find.text('전체 5'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('search-more-musicBrainz')));
      await tester.pumpAndSettle();
      expect(find.text('MB 4'), findsOneWidget);
      expect(find.text('MusicBrainz 5'), findsOneWidget);
      // 범위만 바꾸고 다시 찾지 않는다
      expect(viewModel.musicBrainzSearchCalls, 1);
    });

    testWidgets('이름으로 찾기: Discogs 토큰이 없으면 토큰을 넣고 같은 검색어로 돌아와 다시 찾는다', (
      tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(repository: repository)
        ..hasDiscogsTokenValue = false;
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: Album(id: 'x', title: '狂言', artists: const ['Ado']),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.discogs);
      expect(viewModel.discogsSearchCalls, 0);
      expect(find.byKey(const ValueKey('search-needs-token')), findsOneWidget);

      await tester.tap(find.text('토큰 넣기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('name-search-field')), findsNothing);

      viewModel.hasDiscogsTokenValue = true;
      await tester.enterText(
        find.byKey(const ValueKey('discogs-token-field')),
        'new-token',
      );
      await tester.tap(find.text('저장하고 다시 찾기'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('discogs_api_token'), 'new-token');
      final field = tester.widget<CupertinoSearchTextField>(
        find.byKey(const ValueKey('name-search-field')),
      );
      expect(field.controller?.text, 'Ado 狂言');
      expect(viewModel.discogsSearchCalls, 1);
      // 양식 값 그대로 찾을 때 MusicBrainz에는 아티스트·제목을 나눠 보낸다
      expect(viewModel.lastMusicBrainzQuery, 'artist:"Ado" AND release:"狂言"');
    });

    testWidgets('이름으로 찾기: 검색어를 고친 뒤 토큰을 넣고 돌아오면 고친 검색어 그대로 찾는다', (
      tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(repository: repository)
        ..hasDiscogsTokenValue = false;
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: Album(id: 'x', title: '狂言', artists: const ['Ado']),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester);
      await tester.enterText(
        find.byKey(const ValueKey('name-search-field')),
        'Kyougen',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(viewModel.lastMusicBrainzQuery, 'Kyougen');

      await tester.tap(find.text('토큰 넣기'));
      await tester.pumpAndSettle();
      viewModel.hasDiscogsTokenValue = true;
      await tester.enterText(
        find.byKey(const ValueKey('discogs-token-field')),
        'new-token',
      );
      await tester.tap(find.text('저장하고 다시 찾기'));
      await tester.pumpAndSettle();

      expect(viewModel.lastMusicBrainzQuery, 'Kyougen');
      expect(viewModel.lastDiscogsQuery, 'Kyougen');
    });

    testWidgets('이름으로 찾기: 휴대폰 폭·글자 200%에서도 시트와 되돌리기 알림이 넘치지 않는다', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final repository = _FakeAlbumRepository();
      final existing = Album(
        id: 'big',
        title: 'Before',
        artists: const ['Ado'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchError: 'Discogs 응답이 지연되고 있습니다. 잠시 후 다시 시도해주세요.',
        musicBrainzSearchResults: [
          for (var i = 0; i < 4; i++)
            <String, dynamic>{
              'id': 'mb-$i',
              'title': '아주 긴 제목의 앨범 狂言 Deluxe Edition 초회한정반 $i',
              'artist': 'Ado',
              'year': '2022',
              'format': 'CD',
              'country': 'JP',
              'trackCount': 14,
              'catalogNumber': 'TYCT-6920$i',
            },
        ],
        loadedMusicBrainzAlbumResult: existing.copyWith(
          title: '狂言',
          imagePath: '/cover.jpg',
          formats: const ['CD'],
          labels: const ['Universal'],
          tracks: [for (var i = 0; i < 14; i++) Track(title: 't$i')],
        ),
      )..hasDiscogsTokenValue = true;

      await tester.pumpWidget(
        ChangeNotifierProvider<AlbumFormViewModel>.value(
          value: viewModel,
          child: MaterialApp(
            theme: AppDesign.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: AddScreen(albumToEdit: existing),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _openNameSearch(tester);
      expect(tester.takeException(), isNull, reason: '전체 보기(실패·결과·더 보기)');
      // 큰 글자에서는 칩 줄이 옆으로 넘어가므로 칩을 보이게 넘긴 뒤 누른다
      final mbChip = find.byKey(const ValueKey('search-scope-musicBrainz'));
      await tester.ensureVisible(mbChip);
      await tester.pumpAndSettle();
      await tester.tap(mbChip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '한 출처 보기');

      final firstRow = find.byKey(
        const ValueKey('search-result-musicBrainz-mb-0'),
      );
      await tester.ensureVisible(firstRow);
      await tester.pumpAndSettle();
      await tester.tap(firstRow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '채운 뒤 되돌리기 알림');
      expect(find.byKey(const ValueKey('fill-undo')), findsOneWidget);
    });

    testWidgets('이름으로 찾기: Discogs가 토큰을 거절하면 다시 시도 대신 토큰 고치기를 보인다', (
      tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchError: 'Discogs 인증에 실패했습니다. 설정의 토큰을 확인해주세요.',
      )..discogsTokenRejected = true;
      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(
            albumToEdit: Album(id: 'x', title: '狂言', artists: const ['Ado']),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.discogs);
      expect(find.text('Discogs 토큰이 맞지 않아요'), findsOneWidget);
      expect(find.text('토큰 고치기'), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);

      await tester.tap(find.text('토큰 고치기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('discogs-token-field')), findsOneWidget);
    });

    testWidgets('loads and autosaves the selected Discogs search result', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-discogs-load',
        title: 'Before Search',
        artists: const <String>['Before Artist'],
      );
      final loadedAlbum = existingAlbum.copyWith(
        title: 'Loaded Album',
        artists: const <String>['Loaded Artist'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 123,
            'title': 'Loaded Album',
            'artist': 'Loaded Artist',
            'year': '2024',
            'format': 'CD',
            'thumb': '',
          },
        ],
        loadedAlbumResult: loadedAlbum,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.discogs);

      expect(viewModel.discogsSearchCalls, 1);
      expect(find.text('Loaded Album'), findsWidgets);

      final loadedResultTitle = find.text('Loaded Album').last;
      await tester.ensureVisible(loadedResultTitle);
      await tester.tap(loadedResultTitle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.loadAlbumByIdCalls, 1);
      expect(viewModel.lastLoadedReleaseId, 123);
      expect(repository.updateCalls, 1);
      expect(repository.lastUpdatedAlbum?.title, 'Loaded Album');
      expect(repository.lastUpdatedAlbum?.artists, const <String>[
        'Loaded Artist',
      ]);
    });

    testWidgets('shows Discogs errors instead of empty result guidance', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'Discogs API 토큰이 설정되지 않았습니다. 설정에서 토큰을 입력해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-discogs-error',
        title: 'Unhappy Refrain',
        artists: const <String>['wowaka'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.discogs);

      expect(viewModel.discogsSearchCalls, 1);
      expect(find.text(errorMessage), findsOneWidget);
      expect(find.byKey(const ValueKey('search-empty-discogs')), findsNothing);
    });

    testWidgets('does not autosave when the selected Discogs load fails', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'Discogs 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-discogs-load-error',
        title: 'Sand Planet',
        artists: const <String>['hachi'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 88,
            'title': 'Failed Load Album',
            'artist': 'hachi',
            'year': '2017',
            'format': 'CD',
            'thumb': '',
          },
        ],
        discogsLoadError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.discogs);

      final failedResultTitle = find.text('Failed Load Album').last;
      await tester.ensureVisible(failedResultTitle);
      await tester.tap(failedResultTitle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.loadAlbumByIdCalls, 1);
      expect(viewModel.lastLoadedReleaseId, 88);
      expect(find.text(errorMessage), findsOneWidget);
      expect(repository.updateCalls, 0);
    });

    testWidgets('applies a Discogs image search result and autosaves it', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-discogs-image',
        title: 'Sand Planet',
        artists: const <String>['hachi'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 77,
            'title': 'Sand Planet',
            'artist': 'hachi',
            'year': '2017',
            'format': 'CD',
            'thumb': 'https://example.com/discogs-cover.jpg',
          },
        ],
        discogsCoverResultPath: r'C:\tmp\discogs_cover.png',
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.camera));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discogs에서 검색').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
      await tester.pump();

      expect(find.text('이미지 선택'), findsOneWidget);

      final imageChoice = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(InkWell),
      );
      await tester.tap(imageChoice.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.discogsSearchCalls, 1);
      expect(viewModel.lastDiscogsTitle, 'Sand Planet');
      expect(viewModel.updateCoverFromUrlCalls, 1);
      expect(viewModel.lastCoverUrl, 'https://example.com/discogs-cover.jpg');
      expect(repository.updateCalls, 1);
      expect(
        repository.lastUpdatedAlbum?.imagePath,
        r'C:\tmp\discogs_cover.png',
      );
    });

    testWidgets(
      'shows Discogs image search errors instead of empty result guidance',
      (WidgetTester tester) async {
        const errorMessage = 'Discogs API 토큰이 설정되지 않았습니다. 설정에서 토큰을 입력해주세요.';
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-discogs-image-error',
          title: 'Sand Planet',
          artists: const <String>['hachi'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          discogsSearchError: errorMessage,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(CupertinoIcons.camera));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discogs에서 검색').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
        await tester.pumpAndSettle();

        expect(viewModel.discogsSearchCalls, 1);
        expect(find.text(errorMessage), findsOneWidget);
        expect(find.text('검색 결과가 없습니다.'), findsNothing);
        expect(find.text('이미지 선택'), findsNothing);
        expect(repository.updateCalls, 0);
      },
    );

    testWidgets('does not autosave when the Discogs cover download fails', (
      WidgetTester tester,
    ) async {
      const errorMessage = '이미지를 저장할 수 없습니다.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-discogs-cover-error',
        title: 'Sand Planet',
        artists: const <String>['hachi'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        discogsSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 77,
            'title': 'Sand Planet',
            'artist': 'hachi',
            'year': '2017',
            'format': 'CD',
            'thumb': 'https://example.com/discogs-cover.jpg',
          },
        ],
        coverUpdateError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(CupertinoIcons.camera));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discogs에서 검색').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, '검색'));
      await tester.pump();

      expect(find.text('이미지 선택'), findsOneWidget);

      final imageChoice = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(InkWell),
      );
      await tester.tap(imageChoice.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.updateCoverFromUrlCalls, 1);
      expect(find.text(errorMessage), findsOneWidget);
      expect(repository.updateCalls, 0);
    });

    testWidgets('builds a trimmed VocaDB query from the dialog fields', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-vocadb-query',
        title: '  World End Umbrella  ',
        artists: const <String>['  wowaka  '],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        vocadbSearchResults: const <Map<String, dynamic>>[],
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

      expect(viewModel.vocadbSearchCalls, 1);
      expect(viewModel.lastVocadbQuery, 'wowaka World End Umbrella');
      expect(find.byKey(const ValueKey('search-empty-vocadb')), findsOneWidget);
    });

    testWidgets('loads and autosaves the selected VocaDB search result', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-vocadb-load',
        title: 'Miku Symphony',
        artists: const <String>['Tokyo Philharmonic Orchestra'],
      );
      final loadedAlbum = existingAlbum.copyWith(
        title: 'Miku Symphony 2024',
        artists: const <String>['Tokyo Philharmonic Orchestra'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        vocadbSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 501,
            'title': 'Miku Symphony 2024',
            'artist': 'Tokyo Philharmonic Orchestra',
            'year': '2024',
            'format': 'Album',
            'thumb': '',
          },
        ],
        loadedVocadbAlbumResult: loadedAlbum,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

      final vocadbResultTitle = find.text('Miku Symphony 2024').last;
      await tester.ensureVisible(vocadbResultTitle);
      await tester.tap(vocadbResultTitle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();

      expect(viewModel.vocadbSearchCalls, 1);
      expect(viewModel.loadVocadbAlbumByIdCalls, 1);
      expect(viewModel.lastVocadbAlbumId, 501);
      expect(repository.updateCalls, 1);
      expect(repository.lastUpdatedAlbum?.title, 'Miku Symphony 2024');
    });

    testWidgets(
      'shows a non-fatal VocaDB image warning and still autosaves the selected result',
      (WidgetTester tester) async {
        const warningMessage =
            'VocaDB 앨범 정보는 불러왔지만 커버 이미지를 저장하지 못했습니다. 필요하면 이미지를 직접 선택해주세요.';
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-vocadb-partial-image',
          title: 'Miku Symphony',
          artists: const <String>['Tokyo Philharmonic Orchestra'],
        );
        final loadedAlbum = existingAlbum.copyWith(
          title: 'Miku Symphony 2024',
          artists: const <String>['Tokyo Philharmonic Orchestra'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          vocadbSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 505,
              'title': 'Miku Symphony Partial Image',
              'artist': 'Tokyo Philharmonic Orchestra',
              'year': '2024',
              'format': 'Album',
              'thumb': '',
            },
          ],
          loadedVocadbAlbumResult: loadedAlbum,
          vocadbImageWarning: warningMessage,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

        final vocadbResultTitle = find.text('Miku Symphony Partial Image').last;
        await tester.ensureVisible(vocadbResultTitle);
        await tester.tap(vocadbResultTitle);
        await tester.pump();

        expect(viewModel.loadVocadbAlbumByIdCalls, 1);
        expect(viewModel.lastVocadbAlbumId, 505);
        expect(find.text(warningMessage), findsOneWidget);
        expect(find.textContaining('VocaDB 서버 오류'), findsNothing);

        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.updateCalls, 1);
        expect(repository.lastUpdatedAlbum?.title, 'Miku Symphony 2024');
      },
    );

    testWidgets('shows VocaDB errors instead of empty result guidance', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'VocaDB 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-vocadb-error',
        title: 'Unhappy Refrain',
        artists: const <String>['wowaka'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        vocadbSearchError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

      expect(viewModel.vocadbSearchCalls, 1);
      expect(find.text(errorMessage), findsOneWidget);
      expect(find.byKey(const ValueKey('search-empty-vocadb')), findsNothing);
    });

    testWidgets('does not autosave when selected VocaDB load fails', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'VocaDB 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-vocadb-load-error',
        title: 'Miku Symphony',
        artists: const <String>['Tokyo Philharmonic Orchestra'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        vocadbSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 502,
            'title': 'Miku Symphony Failed Load',
            'artist': 'Tokyo Philharmonic Orchestra',
            'year': '2024',
            'format': 'Album',
            'thumb': '',
          },
        ],
        vocadbLoadError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

      final vocadbResultTitle = find.text('Miku Symphony Failed Load').last;
      await tester.ensureVisible(vocadbResultTitle);
      await tester.tap(vocadbResultTitle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));

      expect(viewModel.loadVocadbAlbumByIdCalls, 1);
      expect(viewModel.lastVocadbAlbumId, 502);
      expect(find.text(errorMessage), findsOneWidget);
      expect(repository.updateCalls, 0);
      expect(repository.lastUpdatedAlbum, isNull);
    });

    testWidgets(
      'delayed selected VocaDB load failure still shows error after dialog closes',
      (WidgetTester tester) async {
        const errorMessage = 'VocaDB 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
        final repository = _FakeAlbumRepository();
        final loadCompleter = Completer<void>();
        final existingAlbum = Album(
          id: 'album-vocadb-delayed-failed-load',
          title: 'Miku Symphony',
          artists: const <String>['Tokyo Philharmonic Orchestra'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          vocadbSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 503,
              'title': 'Miku Symphony Delayed Failed Load',
              'artist': 'Tokyo Philharmonic Orchestra',
              'year': '2024',
              'format': 'Album',
              'thumb': '',
            },
          ],
          vocadbLoadError: errorMessage,
          vocadbLoadFuture: loadCompleter.future,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

        final vocadbResultTitle = find
            .text('Miku Symphony Delayed Failed Load')
            .last;
        await tester.ensureVisible(vocadbResultTitle);
        await tester.tap(vocadbResultTitle);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('VocaDB 검색 결과'), findsNothing);
        expect(viewModel.loadVocadbAlbumByIdCalls, 1);
        expect(viewModel.lastVocadbAlbumId, 503);

        loadCompleter.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text(errorMessage), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1100));
        expect(repository.updateCalls, 0);
        expect(repository.lastUpdatedAlbum, isNull);
      },
    );

    testWidgets(
      'delayed selected VocaDB load success still autosaves after dialog closes',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();
        final loadCompleter = Completer<void>();
        final existingAlbum = Album(
          id: 'album-vocadb-delayed-load',
          title: 'Miku Symphony Delayed Load',
          artists: const <String>['Tokyo Philharmonic Orchestra'],
        );
        final loadedAlbum = existingAlbum.copyWith(
          title: 'Miku Symphony Delayed Load',
          artists: const <String>['Tokyo Philharmonic Orchestra'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          vocadbSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 504,
              'title': 'Miku Symphony Delayed Load',
              'artist': 'Tokyo Philharmonic Orchestra',
              'year': '2024',
              'format': 'Album',
              'thumb': '',
            },
          ],
          loadedVocadbAlbumResult: loadedAlbum,
          vocadbLoadFuture: loadCompleter.future,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.vocadb);

        final vocadbResultTitle = find.text('Miku Symphony Delayed Load').last;
        await tester.ensureVisible(vocadbResultTitle);
        await tester.tap(vocadbResultTitle);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('VocaDB 검색 결과'), findsNothing);
        expect(viewModel.loadVocadbAlbumByIdCalls, 1);
        expect(viewModel.lastVocadbAlbumId, 504);
        expect(repository.updateCalls, 0);

        loadCompleter.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.updateCalls, 1);
        expect(repository.lastUpdatedAlbumId, 'album-vocadb-delayed-load');
        expect(
          repository.lastUpdatedAlbum?.title,
          'Miku Symphony Delayed Load',
        );
      },
    );

    testWidgets('shows MusicBrainz search errors instead of empty guidance', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'MusicBrainz 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-musicbrainz-search-error',
        title: 'Black Album',
        artists: const <String>['Metallica'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);

      expect(viewModel.musicBrainzSearchCalls, 1);
      expect(find.text(errorMessage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-empty-musicBrainz')),
        findsNothing,
      );
      expect(repository.updateCalls, 0);
    });

    testWidgets('does not autosave when selected MusicBrainz load fails', (
      WidgetTester tester,
    ) async {
      const errorMessage = 'MusicBrainz 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
      final repository = _FakeAlbumRepository();
      final existingAlbum = Album(
        id: 'album-musicbrainz-failed-load',
        title: 'Black Album',
        artists: const <String>['Metallica'],
      );
      final viewModel = _FakeAlbumFormViewModel(
        repository: repository,
        musicBrainzSearchResults: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'mbid-failed-load',
            'title': 'Metallica Failed Load',
            'artist': 'Metallica',
            'year': '1991',
            'format': 'CD',
          },
        ],
        musicBrainzLoadError: errorMessage,
      );

      await tester.pumpWidget(
        _buildAddScreenApp(
          repository: repository,
          viewModel: viewModel,
          child: AddScreen(albumToEdit: existingAlbum),
        ),
      );
      await tester.pumpAndSettle();

      await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);

      final musicBrainzResultTitle = find.text('Metallica Failed Load').last;
      await tester.ensureVisible(musicBrainzResultTitle);
      await tester.tap(musicBrainzResultTitle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));

      expect(viewModel.loadMusicBrainzAlbumByIdCalls, 1);
      expect(viewModel.lastMusicBrainzAlbumId, 'mbid-failed-load');
      expect(find.text(errorMessage), findsOneWidget);
      expect(repository.updateCalls, 0);
      expect(repository.lastUpdatedAlbum, isNull);
    });

    testWidgets(
      'delayed selected MusicBrainz load failure still shows error after dialog closes',
      (WidgetTester tester) async {
        const errorMessage = 'MusicBrainz 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
        final repository = _FakeAlbumRepository();
        final loadCompleter = Completer<void>();
        final existingAlbum = Album(
          id: 'album-musicbrainz-delayed-failed-load',
          title: 'Black Album',
          artists: const <String>['Metallica'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          musicBrainzSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'mbid-delayed-failed-load',
              'title': 'Metallica Delayed Failed Load',
              'artist': 'Metallica',
              'year': '1991',
              'format': 'CD',
            },
          ],
          musicBrainzLoadError: errorMessage,
          musicBrainzLoadFuture: loadCompleter.future,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);

        final musicBrainzResultTitle = find
            .text('Metallica Delayed Failed Load')
            .last;
        await tester.ensureVisible(musicBrainzResultTitle);
        await tester.tap(musicBrainzResultTitle);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('name-search-field')), findsNothing);
        expect(viewModel.loadMusicBrainzAlbumByIdCalls, 1);
        expect(viewModel.lastMusicBrainzAlbumId, 'mbid-delayed-failed-load');

        loadCompleter.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text(errorMessage), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1100));
        expect(repository.updateCalls, 0);
        expect(repository.lastUpdatedAlbum, isNull);
      },
    );

    testWidgets(
      'delayed selected MusicBrainz load success still autosaves after dialog closes',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();
        final loadCompleter = Completer<void>();
        final existingAlbum = Album(
          id: 'album-musicbrainz-delayed-load',
          title: 'Metallica Delayed Load',
          artists: const <String>['Metallica'],
        );
        final loadedAlbum = existingAlbum.copyWith(
          title: 'Metallica Delayed Load',
          artists: const <String>['Metallica'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          musicBrainzSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'mbid-delayed-load',
              'title': 'Metallica Delayed Load',
              'artist': 'Metallica',
              'year': '1991',
              'format': 'CD',
            },
          ],
          loadedMusicBrainzAlbumResult: loadedAlbum,
          musicBrainzLoadFuture: loadCompleter.future,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);

        final musicBrainzResultTitle = find.text('Metallica Delayed Load').last;
        await tester.ensureVisible(musicBrainzResultTitle);
        await tester.tap(musicBrainzResultTitle);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('name-search-field')), findsNothing);
        expect(viewModel.loadMusicBrainzAlbumByIdCalls, 1);
        expect(viewModel.lastMusicBrainzAlbumId, 'mbid-delayed-load');
        expect(repository.updateCalls, 0);

        loadCompleter.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.updateCalls, 1);
        expect(repository.lastUpdatedAlbumId, 'album-musicbrainz-delayed-load');
        expect(repository.lastUpdatedAlbum?.title, 'Metallica Delayed Load');
      },
    );

    testWidgets(
      'builds the MusicBrainz query and autosaves the selected result',
      (WidgetTester tester) async {
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-musicbrainz-load',
          title: '  Black Album  ',
          artists: const <String>['  Metallica  '],
        );
        final loadedAlbum = existingAlbum.copyWith(
          title: 'Metallica',
          artists: const <String>['Metallica'],
        );
        final viewModel = _FakeAlbumFormViewModel(
          repository: repository,
          musicBrainzSearchResults: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'mbid-123',
              'title': 'Metallica',
              'artist': 'Metallica',
              'year': '1991',
              'format': 'CD',
            },
          ],
          loadedMusicBrainzAlbumResult: loadedAlbum,
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.musicBrainz);

        expect(
          viewModel.lastMusicBrainzQuery,
          'artist:"Metallica" AND release:"Black Album"',
        );

        final musicBrainzResultTitle = find.text('Metallica').last;
        await tester.ensureVisible(musicBrainzResultTitle);
        await tester.tap(musicBrainzResultTitle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(viewModel.musicBrainzSearchCalls, 1);
        expect(viewModel.loadMusicBrainzAlbumByIdCalls, 1);
        expect(viewModel.lastMusicBrainzAlbumId, 'mbid-123');
        expect(repository.updateCalls, 1);
        expect(repository.lastUpdatedAlbum?.title, 'Metallica');
      },
    );

    testWidgets(
      'merges loaded Discogs fields and keeps the existing description when empty',
      (WidgetTester tester) async {
        // S04: 실제 서비스 경계(DiscogsService.forTesting)를 스텁해
        // 검색→로드→병합→자동 저장까지의 필드 매핑과 보존 규칙을 검증한다
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-discogs-merge',
          title: 'Typed Title',
          artists: const <String>['Typed Artist'],
          description: '직접 메모한 설명',
        );
        final discogs = DiscogsService.forTesting(
          tokenProvider: () async => 'test-token',
          get: (uri, {headers}) async {
            if (uri.path.endsWith('/releases/777')) {
              return http.Response(
                jsonEncode(<String, dynamic>{
                  'title': 'Official Title',
                  'artists': <Map<String, String>>[
                    <String, String>{'name': 'Official Artist'},
                  ],
                  'tracklist': <Map<String, String>>[
                    <String, String>{'title': 'Song A', 'type_': 'track'},
                    <String, String>{'title': 'Disc 2', 'type_': 'heading'},
                    <String, String>{'title': 'Song B', 'type_': 'track'},
                  ],
                  'released': '2024-03-05',
                  'formats': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'CD',
                      'descriptions': <String>['Album'],
                    },
                  ],
                  'labels': <Map<String, String>>[
                    <String, String>{
                      'name': 'Official Label',
                      'catno': 'ABC-1234',
                    },
                  ],
                  'genres': <String>['Rock'],
                  'styles': <String>['Alternative Rock'],
                  'notes': '',
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode(<String, dynamic>{
                'results': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 777,
                    'title': 'Official Title',
                    'artist': 'Official Artist',
                    'year': 2024,
                    'thumb': '',
                    'format': <String>['CD'],
                  },
                ],
              }),
              200,
            );
          },
        );
        final viewModel = AlbumFormViewModel(
          repository,
          discogs,
          SpotifyService(),
          VocadbService(),
          MusicBrainzService(),
        );

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await _openNameSearch(tester, scope: AlbumSearchSource.discogs);

        await tester.ensureVisible(find.text('Official Title').last);
        await tester.tap(find.text('Official Title').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        final saved = repository.lastUpdatedAlbum;
        expect(repository.updateCalls, 1);
        expect(saved?.id, 'album-discogs-merge');
        expect(saved?.title, 'Official Title');
        expect(saved?.artists, const <String>['Official Artist']);
        expect(saved?.releaseDate.date?.year, 2024);
        expect(saved?.releaseDate.date?.month, 3);
        expect(saved?.releaseDate.date?.day, 5);
        expect(saved?.genres, const <String>['Rock']);
        expect(saved?.styles, const <String>['Alternative Rock']);
        // 포맷 필드는 쉼표 구분 입력이라 'CD, Album'이 2개 항목으로 재분할되어 저장된다
        expect(saved?.formats, const <String>['CD', 'Album']);
        expect(saved?.labels, const <String>['Official Label - ABC-1234']);
        expect(
          saved?.tracks.map(
            (track) => (title: track.title, isHeader: track.isHeader),
          ),
          <({String title, bool isHeader})>[
            (title: 'Song A', isHeader: false),
            (title: 'Disc 2', isHeader: true),
            (title: 'Song B', isHeader: false),
          ],
        );
        // 외부 결과의 설명이 비어 있으면 기존 설명을 유지한다
        expect(saved?.description, '직접 메모한 설명');
      },
    );

    testWidgets(
      'persists the real image_picker platform result path for an existing album',
      (WidgetTester tester) async {
        // S05: 스텁이 아닌 실제 AlbumFormViewModel.pickImage()가
        // image_picker 플랫폼 경계에서 받은 경로를 그대로 저장한다
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-image-path',
          title: 'Sandbox',
          artists: const <String>['DECO*27'],
        );
        final viewModel = AlbumFormViewModel(
          repository,
          DiscogsService(),
          SpotifyService(),
          VocadbService(),
          MusicBrainzService(),
        );
        final originalPicker = ImagePickerPlatform.instance;
        ImagePickerPlatform.instance = FakeImagePickerPlatform(
          result: XFile(r'C:\gallery\picked_real.png'),
        );
        addTearDown(() {
          ImagePickerPlatform.instance = originalPicker;
        });

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(CupertinoIcons.camera));
        await tester.pumpAndSettle();
        await tester.tap(find.text('사진 보관함에서 선택'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        expect(repository.updateCalls, 1);
        expect(
          repository.lastUpdatedAlbum?.imagePath,
          r'C:\gallery\picked_real.png',
        );
      },
    );

    testWidgets(
      'track add, disc header, title edit and remove persist to the album',
      (WidgetTester tester) async {
        // S06: 트랙 편집 UI — 추가/헤더/제목 수정/삭제가 자동 저장된 앨범에 반영된다
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-tracks',
          title: 'Tracklist Edit',
          artists: const <String>['Editor'],
          tracks: <Track>[Track(title: 'Intro')],
        );
        final viewModel = _FakeAlbumFormViewModel(repository: repository);

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        // 트랙 섹션은 lazy sliver 안에 있어 스크롤로 빌드를 유도한다
        await tester.scrollUntilVisible(
          find.text('트랙 추가'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('트랙 추가'));
        await tester.pumpAndSettle();

        expect(viewModel.currentAlbum?.tracks.length, 2);

        final secondTrackField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == '트랙 2',
        );
        await tester.scrollUntilVisible(
          secondTrackField,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(secondTrackField, 'Second Song');
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('디스크 추가'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('디스크 추가'));
        await tester.pumpAndSettle();

        expect(find.text('Disc 1'), findsWidgets);

        // 'Intro' 트랙 카드의 삭제 버튼을 눌러 제거한다
        final firstTrackField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == '트랙 1',
        );
        await tester.scrollUntilVisible(
          firstTrackField,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        final deleteButton = find.descendant(
          of: find.ancestor(of: firstTrackField, matching: find.byType(Card)),
          matching: find.byIcon(CupertinoIcons.minus_circle),
        );
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        final saved = repository.lastUpdatedAlbum;
        expect(
          saved?.tracks.map(
            (track) => (title: track.title, isHeader: track.isHeader),
          ),
          <({String title, bool isHeader})>[
            (title: 'Second Song', isHeader: false),
            (title: 'Disc 1', isHeader: true),
          ],
        );
      },
    );

    testWidgets(
      'disc header title and Korean title edits persist to the album',
      (WidgetTester tester) async {
        // S06: 디스크 제목·한국어 제목 편집이 자동 저장된 앨범에 반영된다
        final repository = _FakeAlbumRepository();
        final existingAlbum = Album(
          id: 'album-tracks-2',
          title: 'Tracklist Edit 2',
          artists: const <String>['Editor'],
          tracks: <Track>[
            Track(title: 'Disc 1', isHeader: true),
            Track(title: 'Song A'),
          ],
        );
        final viewModel = _FakeAlbumFormViewModel(repository: repository);

        await tester.pumpWidget(
          _buildAddScreenApp(
            repository: repository,
            viewModel: viewModel,
            child: AddScreen(albumToEdit: existingAlbum),
          ),
        );
        await tester.pumpAndSettle();

        final headerField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.decoration?.labelText == '디스크 제목',
        );
        await tester.scrollUntilVisible(
          headerField,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(headerField, 'Disc 2');
        await tester.pumpAndSettle();

        final krField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == '트랙 1 (한국어)',
        );
        await tester.scrollUntilVisible(
          krField,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(krField, '노래 에이');
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 1100));
        await tester.pumpAndSettle();

        final saved = repository.lastUpdatedAlbum;
        expect(
          saved?.tracks.map(
            (track) => (
              title: track.title,
              titleKr: track.titleKr,
              isHeader: track.isHeader,
            ),
          ),
          <({String title, String? titleKr, bool isHeader})>[
            (title: 'Disc 2', titleKr: null, isHeader: true),
            (title: 'Song A', titleKr: '노래 에이', isHeader: false),
          ],
        );
      },
    );
  });
}

/// 앨범 찾기의 '이름으로 검색'으로 시트를 열고(열리면 세 출처를 바로 찾는다), [scope]가 있으면 그 출처만 본다
Future<void> _openNameSearch(
  WidgetTester tester, {
  AlbumSearchSource? scope,
}) async {
  await tester.tap(find.byKey(const ValueKey('find-by-name')));
  await tester.pumpAndSettle();
  if (scope != null) {
    await tester.tap(find.byKey(ValueKey('search-scope-${scope.name}')));
    await tester.pumpAndSettle();
  }
}

Widget _buildAddScreenApp({
  required _FakeAlbumRepository repository,
  AlbumFormViewModel? viewModel,
  required Widget child,
}) {
  final effectiveViewModel =
      viewModel ??
      AlbumFormViewModel(
        repository,
        DiscogsService(),
        SpotifyService(),
        VocadbService(),
        MusicBrainzService(),
      );

  return ChangeNotifierProvider<AlbumFormViewModel>.value(
    value: effectiveViewModel,
    child: MaterialApp(home: child),
  );
}

Widget _buildAddScreenLauncherApp({
  required _FakeAlbumRepository repository,
  AlbumFormViewModel? viewModel,
  required AddScreen child,
}) {
  final effectiveViewModel =
      viewModel ??
      AlbumFormViewModel(
        repository,
        DiscogsService(),
        SpotifyService(),
        VocadbService(),
        MusicBrainzService(),
      );

  return ChangeNotifierProvider<AlbumFormViewModel>.value(
    value: effectiveViewModel,
    child: MaterialApp(home: _AddScreenLauncher(child: child)),
  );
}

class _AddScreenLauncher extends StatelessWidget {
  const _AddScreenLauncher({required this.child});

  final AddScreen child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () {
            Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => child));
          },
          child: const Text('Open AddScreen'),
        ),
      ),
    );
  }
}

class _FakeAlbumRepository implements IAlbumRepository {
  @override
  String? get lastBackupRestoreError => null;

  @override
  int get lastBackupSkippedCount => 0;

  _FakeAlbumRepository({this.addFailure});

  final ValueNotifier<Object?> _listenable = ValueNotifier<Object?>(null);
  final Object? addFailure;

  int addCalls = 0;
  int updateCalls = 0;
  Album? lastAddedAlbum;
  String? lastUpdatedAlbumId;
  Album? lastUpdatedAlbum;

  @override
  ValueListenable get listenable => _listenable;

  @override
  Future<void> init() async {}

  @override
  Future<List<Album>> getAll() async => <Album>[];

  @override
  Future<void> add(Album album) async {
    addCalls += 1;
    lastAddedAlbum = album;
    final failure = addFailure;
    if (failure != null) {
      throw failure;
    }
  }

  @override
  Future<void> update(String albumId, Album album) async {
    updateCalls += 1;
    lastUpdatedAlbumId = albumId;
    lastUpdatedAlbum = album;
  }

  final deleted = <({String id, bool preserveFiles})>[];

  @override
  Future<void> delete(String albumId, {bool preserveFiles = false}) async {
    deleted.add((id: albumId, preserveFiles: preserveFiles));
  }

  @override
  Future<void> reorder(int oldIndex, int newIndex) async {}

  @override
  List<String> getAllFormats() => <String>[];

  @override
  List<String> getAllGenres() => <String>[];

  @override
  List<String> getAllStyles() => <String>[];

  @override
  List<String> getAllLabels() => <String>[];

  @override
  List<String> getSmartArtistSuggestions(String query) => <String>[];

  @override
  List<Artist> getAllArtists() => <Artist>[];

  @override
  List<Album> getAlbumsByArtist(String artistName) => <Album>[];

  @override
  Artist? getArtistByName(String artistName) => null;

  @override
  Future<void> updateArtistImage(String artistName, String? imagePath) async {}

  @override
  Future<void> updateArtistMetadata(
    String artistName,
    List<String> aliases,
    List<String> groups,
  ) async {}

  @override
  List<String> getArtistNamesMatching(String query) => <String>[];

  @override
  Future<String?> exportBackup() async => null;

  @override
  Future<bool> shareBackup() async => false;

  @override
  Future<bool> saveBackupToDevice() async => false;

  @override
  Future<bool> importBackup() async => false;
}

class _FakeAlbumFormViewModel extends AlbumFormViewModel {
  _FakeAlbumFormViewModel({
    required this.repository,
    this.spotifyConfigured = true,
    this.spotifyResults = const <Map<String, String>>[],
    this.spotifySearchError,
    this.pickedImagePath,
    this.discogsSearchResults = const <Map<String, dynamic>>[],
    this.discogsSearchError,
    this.loadedAlbumResult,
    this.discogsLoadError,
    this.discogsCoverResultPath,
    this.coverUpdateError,
    this.vocadbSearchResults = const <Map<String, dynamic>>[],
    this.vocadbSearchError,
    this.loadedVocadbAlbumResult,
    this.vocadbLoadError,
    this.vocadbLoadFuture,
    this.vocadbImageWarning,
    this.musicBrainzSearchResults = const <Map<String, dynamic>>[],
    this.musicBrainzSearchError,
    this.loadedMusicBrainzAlbumResult,
    this.musicBrainzLoadError,
    this.musicBrainzLoadFuture,
    this.barcodeAlbumResult,
    this.barcodeSearchError,
  }) : super(
         repository,
         DiscogsService(),
         SpotifyService(),
         VocadbService(),
         MusicBrainzService(),
       );

  final _FakeAlbumRepository repository;
  final bool spotifyConfigured;
  final List<Map<String, String>> spotifyResults;
  final String? spotifySearchError;
  final String? pickedImagePath;
  final List<Map<String, dynamic>> discogsSearchResults;
  final String? discogsSearchError;
  final Album? loadedAlbumResult;
  final String? discogsLoadError;
  final String? discogsCoverResultPath;
  final String? coverUpdateError;
  final List<Map<String, dynamic>> vocadbSearchResults;
  final String? vocadbSearchError;
  final Album? loadedVocadbAlbumResult;
  final String? vocadbLoadError;
  final Future<void>? vocadbLoadFuture;
  final String? vocadbImageWarning;
  final List<Map<String, dynamic>> musicBrainzSearchResults;
  final String? musicBrainzSearchError;
  final Album? loadedMusicBrainzAlbumResult;
  final String? musicBrainzLoadError;
  final Future<void>? musicBrainzLoadFuture;
  final Album? barcodeAlbumResult;
  final String? barcodeSearchError;

  int spotifySearchCalls = 0;
  String? lastSpotifyQuery;
  int pickImageCalls = 0;
  int discogsSearchCalls = 0;
  String? lastDiscogsArtist;
  String? lastDiscogsTitle;
  String? lastDiscogsQuery;
  bool hasDiscogsTokenValue = true;
  bool discogsTokenRejected = false;
  int loadAlbumByIdCalls = 0;
  int? lastLoadedReleaseId;
  int updateCoverFromUrlCalls = 0;
  String? lastCoverUrl;
  int vocadbSearchCalls = 0;
  String? lastVocadbQuery;
  int loadVocadbAlbumByIdCalls = 0;
  int? lastVocadbAlbumId;
  int musicBrainzSearchCalls = 0;
  String? lastMusicBrainzQuery;
  int loadMusicBrainzAlbumByIdCalls = 0;
  String? lastMusicBrainzAlbumId;
  int barcodeSearchCalls = 0;
  String? lastBarcodeQuery;
  String? _fakeErrorMessage;
  String? _fakeVocadbImageWarningMessage;

  @override
  String? get errorMessage => _fakeErrorMessage ?? super.errorMessage;

  @override
  String? get vocadbImageWarningMessage =>
      _fakeVocadbImageWarningMessage ?? super.vocadbImageWarningMessage;

  @override
  void clearError() {
    _fakeErrorMessage = null;
    super.clearError();
  }

  @override
  void clearVocadbImageWarning() {
    _fakeVocadbImageWarningMessage = null;
    super.clearVocadbImageWarning();
  }

  @override
  Future<bool> isSpotifyConfigured() async => spotifyConfigured;

  @override
  Future<List<Map<String, String>>> searchSpotifyForConnect(
    String query,
  ) async {
    spotifySearchCalls += 1;
    lastSpotifyQuery = query;
    final error = spotifySearchError;
    if (error != null) {
      _fakeErrorMessage = error;
      return const <Map<String, String>>[];
    }
    return spotifyResults;
  }

  @override
  Future<String?> pickImage() async {
    pickImageCalls += 1;
    return pickedImagePath;
  }

  @override
  Future<List<Map<String, dynamic>>> searchByTitleArtist({
    String? artist,
    String? title,
  }) async {
    discogsSearchCalls += 1;
    lastDiscogsArtist = artist;
    lastDiscogsTitle = title;
    final error = discogsSearchError;
    if (error != null) {
      _fakeErrorMessage = error;
      return const <Map<String, dynamic>>[];
    }
    return discogsSearchResults;
  }

  // 이름으로 찾기 시트는 화면 공용 오류 상태 대신 예외로 실패를 받는다
  @override
  Future<List<Map<String, dynamic>>> findOnDiscogs(String query) async {
    discogsSearchCalls += 1;
    lastDiscogsQuery = query;
    final error = discogsSearchError;
    if (error != null) {
      throw DiscogsServiceException(
        error,
        isTokenProblem: discogsTokenRejected,
      );
    }
    return discogsSearchResults;
  }

  @override
  Future<List<Map<String, dynamic>>> findOnVocadb(String query) async {
    vocadbSearchCalls += 1;
    lastVocadbQuery = query;
    final error = vocadbSearchError;
    if (error != null) throw VocadbServiceException(error);
    return vocadbSearchResults;
  }

  @override
  Future<List<Map<String, dynamic>>> findOnMusicBrainz(String query) async {
    musicBrainzSearchCalls += 1;
    lastMusicBrainzQuery = query;
    final error = musicBrainzSearchError;
    if (error != null) throw MusicBrainzServiceException(error);
    return musicBrainzSearchResults;
  }

  @override
  Future<bool> hasDiscogsToken() async => hasDiscogsTokenValue;

  @override
  Future<void> loadAlbumById(int releaseId) async {
    loadAlbumByIdCalls += 1;
    lastLoadedReleaseId = releaseId;
    final error = discogsLoadError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return;
    }
    final albumToApply =
        loadedAlbumResult ??
        currentAlbum?.copyWith(
          title: 'Loaded Album',
          artists: const <String>['Loaded Artist'],
        );
    if (albumToApply != null) {
      updateCurrentAlbum(albumToApply);
    }
  }

  @override
  Future<void> updateCoverFromUrl(String imageUrl) async {
    updateCoverFromUrlCalls += 1;
    lastCoverUrl = imageUrl;

    final error = coverUpdateError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return;
    }

    if (currentAlbum == null) {
      return;
    }

    updateCurrentAlbum(
      currentAlbum!.copyWith(
        imagePath: discogsCoverResultPath ?? r'C:\tmp\discogs_cover.png',
      ),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> searchVocadb(String query) async {
    vocadbSearchCalls += 1;
    lastVocadbQuery = query;
    final error = vocadbSearchError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return const <Map<String, dynamic>>[];
    }
    return vocadbSearchResults;
  }

  @override
  Future<void> loadVocadbAlbumById(int id) async {
    loadVocadbAlbumByIdCalls += 1;
    lastVocadbAlbumId = id;
    final loadFuture = vocadbLoadFuture;
    if (loadFuture != null) {
      await loadFuture;
    }
    final error = vocadbLoadError;
    if (error != null) {
      _fakeErrorMessage = error;
      _fakeVocadbImageWarningMessage = null;
      notifyListeners();
      return;
    }
    _fakeVocadbImageWarningMessage = vocadbImageWarning;
    final albumToApply =
        loadedVocadbAlbumResult ??
        currentAlbum?.copyWith(
          title: 'Loaded VocaDB Album',
          artists: const <String>['Loaded VocaDB Artist'],
        );
    if (albumToApply != null) {
      updateCurrentAlbum(albumToApply);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> searchMusicBrainz(String query) async {
    musicBrainzSearchCalls += 1;
    lastMusicBrainzQuery = query;
    final error = musicBrainzSearchError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return const <Map<String, dynamic>>[];
    }
    return musicBrainzSearchResults;
  }

  @override
  Future<void> loadMusicBrainzAlbumById(String mbid) async {
    loadMusicBrainzAlbumByIdCalls += 1;
    lastMusicBrainzAlbumId = mbid;
    final loadFuture = musicBrainzLoadFuture;
    if (loadFuture != null) {
      await loadFuture;
    }
    final error = musicBrainzLoadError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return;
    }
    final albumToApply =
        loadedMusicBrainzAlbumResult ??
        currentAlbum?.copyWith(
          title: 'Loaded MusicBrainz Album',
          artists: const <String>['Loaded MusicBrainz Artist'],
        );
    if (albumToApply != null) {
      updateCurrentAlbum(albumToApply);
    }
  }

  @override
  Future<void> searchByBarcode(String barcode) async {
    barcodeSearchCalls += 1;
    lastBarcodeQuery = barcode;
    final error = barcodeSearchError;
    if (error != null) {
      _fakeErrorMessage = error;
      notifyListeners();
      return;
    }
    if (barcodeAlbumResult != null) {
      updateCurrentAlbum(barcodeAlbumResult!);
    }
  }
}
