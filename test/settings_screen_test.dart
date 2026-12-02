import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/screens/settings_screen.dart';
import 'package:my_album_app/services/discogs_service.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/services/setlist_fm_service.dart';
import 'package:my_album_app/services/spotify_service.dart';
import 'package:my_album_app/services/theme_manager.dart';
import 'package:my_album_app/services/update_service.dart';
import 'package:my_album_app/utils/design_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsScreen', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      themeNotifier.value = ThemeMode.light;
    });

    tearDown(() {
      themeNotifier.value = ThemeMode.light;
    });

    testWidgets('loads stored credentials and version on init', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'discogs_api_token': 'discogs-token',
        SpotifyService.clientIdPrefsKey: 'spotify-client-id',
        SpotifyService.clientSecretPrefsKey: 'spotify-client-secret',
      });

      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(currentVersion: '9.9.9');

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      List<String> fieldTexts() => tester
          .widgetList<TextField>(find.byType(TextField))
          .map((field) => field.controller?.text ?? '')
          .toList();

      // 키가 저장된 서비스는 줄에 '설정됨'으로, 요약 줄에 개수로 보인다
      expect(find.text('API 3곳 중 2곳 설정됨'), findsOneWidget);
      expect(find.text('설정됨'), findsNWidgets(2));
      expect(find.text('현재 버전 9.9.9'), findsOneWidget);
      expect(updateService.getCurrentVersionCalls, 1);

      // 줄을 누르면 시트에서 저장된 값을 이어서 고칠 수 있다
      await tester.tap(find.byKey(const ValueKey('api-discogs')));
      await tester.pumpAndSettle();
      expect(fieldTexts(), contains('discogs-token'));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('api-spotify')));
      await tester.pumpAndSettle();
      expect(fieldTexts(), contains('spotify-client-id'));
      expect(fieldTexts(), contains('spotify-client-secret'));
    });

    testWidgets('setlist.fm 시트에서 키를 저장하면 설정 상태가 바로 바뀐다', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(
          repository: _FakeAlbumRepository(),
          updateService: _FakeUpdateService(currentVersion: '1.0.0'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('설정된 API 없음'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('api-setlistfm')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('setlistfm-key')),
        'setlist-key',
      );
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();

      expect(find.text('setlist.fm 키를 저장했어요'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SetlistFmService.prefsKey), 'setlist-key');
      expect(find.text('API 3곳 중 1곳 설정됨'), findsOneWidget);
    });

    testWidgets('3버튼 내비게이션 바가 있어도 setlist.fm 시트 저장 버튼이 바 위에 있다', (
      tester,
    ) async {
      // 휴대폰 화면(393x852)에 아래 48dp 시스템 내비게이션 바
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _buildTestApp(
          repository: _FakeAlbumRepository(),
          updateService: _FakeUpdateService(currentVersion: '1.0.0'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('api-setlistfm')));
      await tester.pumpAndSettle();

      final save = tester.getRect(find.widgetWithText(FilledButton, '저장'));
      expect(save.bottom, lessThanOrEqualTo(852 - 48));
    });

    testWidgets('Discogs 시트에서 저장하면 시트가 닫히고 설정됨으로 바뀐다', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(
          repository: _FakeAlbumRepository(),
          updateService: _FakeUpdateService(currentVersion: '1.0.0'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('api-discogs')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'new-token');
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();

      // 시트는 닫히고(입력칸 없음) 설정 화면에 알림과 상태가 보인다
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Discogs 토큰이 저장되었습니다.'), findsOneWidget);
      expect(find.text('API 3곳 중 1곳 설정됨'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('discogs_api_token'), 'new-token');
    });

    testWidgets('setlist.fm 저장을 연달아 눌러도 설정 화면은 닫히지 않는다', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(
          repository: _FakeAlbumRepository(),
          updateService: _FakeUpdateService(currentVersion: '1.0.0'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('api-setlistfm')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('setlistfm-key')),
        'setlist-key',
      );
      final save = find.widgetWithText(FilledButton, '저장');
      await tester.tap(save);
      await tester.tap(save, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('setlistfm-key')), findsNothing);
      expect(find.text('API 3곳 중 1곳 설정됨'), findsOneWidget);
    });

    testWidgets('theme switch persists dark mode preference', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(currentVersion: '1.2.3');

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      expect(themeNotifier.value, ThemeMode.light);

      await _scrollUntilVisible(tester, find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(themeNotifier.value, ThemeMode.dark);
      expect(prefs.getBool('is_dark_mode'), isTrue);

      // 줄과 스위치를 하나로 읽고, 줄 글자를 눌러도 바뀐다
      final darkRow = tester.getSemantics(find.text('다크 모드'));
      expect(darkRow.label, contains('어두운 화면으로 바꿔요'));
      expect(darkRow, isSemantics(isToggled: true));
      await tester.tap(find.text('다크 모드'));
      await tester.pumpAndSettle();
      expect(themeNotifier.value, ThemeMode.light);
    });

    testWidgets('다크 설정 화면은 공통 회색 배경과 표면을 사용한다', (tester) async {
      themeNotifier.value = ThemeMode.dark;
      await tester.pumpWidget(
        _buildTestApp(
          repository: _FakeAlbumRepository(),
          updateService: _FakeUpdateService(currentVersion: '1.2.3'),
          theme: AppDesign.dark,
        ),
      );
      await tester.pumpAndSettle();

      // 배경은 화면이 따로 칠하지 않고 앱 테마(grouped 바탕)를 따른다
      final scaffoldBody = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(scaffoldBody.color, AppTokens.dark.bg);
      // grouped 칸은 그림자 없는 카드색 Material이다
      final group = tester.widget<Material>(
        find
            .ancestor(of: find.text('다크 모드'), matching: find.byType(Material))
            .first,
      );
      expect(group.color, AppDesign.dark.colorScheme.surface);
      expect(group.elevation, 0);
    });

    testWidgets('backup and restore actions use repository callbacks', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(currentVersion: '1.2.3');

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      await _openBackupSheet(tester);
      await tester.tap(find.text('백업 생성'));
      await tester.pumpAndSettle();

      expect(repository.saveBackupCalls, 1);

      await _openBackupSheet(tester);
      await tester.tap(find.text('백업 공유'));
      await tester.pumpAndSettle();

      expect(repository.shareBackupCalls, 1);

      await _openBackupSheet(tester);
      await tester.tap(find.text('백업 복원'));
      await tester.pumpAndSettle();

      final confirmButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      );

      expect(confirmButton, findsOneWidget);

      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(repository.importBackupCalls, 1);
    });

    testWidgets('restore cancel leaves repository untouched', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(currentVersion: '1.2.3');

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      await _openBackupSheet(tester);
      await tester.tap(find.text('백업 복원'));
      await tester.pumpAndSettle();

      final cancelButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextButton),
      );

      expect(cancelButton, findsOneWidget);

      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(repository.importBackupCalls, 0);
    });

    testWidgets('update button checks for updates and shows the dialog', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(
        currentVersion: '1.0.0',
        updateInfo: UpdateInfo(
          latestVersion: '1.1.0',
          releaseNotes: 'Bug fixes',
          downloadUrl: 'https://example.com/app.apk',
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      await _scrollUntilVisible(tester, find.text('업데이트 확인'));
      await tester.tap(find.text('업데이트 확인'));
      await tester.pumpAndSettle();

      expect(updateService.checkForUpdateCalls, 1);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('1.1.0'), findsOneWidget);
    });

    testWidgets('update button with no update shows feedback without dialog', (
      WidgetTester tester,
    ) async {
      final repository = _FakeAlbumRepository();
      final updateService = _FakeUpdateService(currentVersion: '1.0.0');

      await tester.pumpWidget(
        _buildTestApp(repository: repository, updateService: updateService),
      );
      await tester.pumpAndSettle();

      await _scrollUntilVisible(tester, find.text('업데이트 확인'));
      await tester.tap(find.text('업데이트 확인'));
      await tester.pumpAndSettle();

      expect(updateService.checkForUpdateCalls, 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}

/// 데이터 묶음의 '백업·복원' 줄을 눌러 백업 시트를 연다
Future<void> _openBackupSheet(WidgetTester tester) async {
  await _scrollUntilVisible(tester, find.text('백업·복원'));
  await tester.tap(find.text('백업·복원'));
  await tester.pumpAndSettle();
}

Future<void> _scrollUntilVisible(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Widget _buildTestApp({
  required _FakeAlbumRepository repository,
  required _FakeUpdateService updateService,
  ThemeData? theme,
}) {
  return MultiProvider(
    providers: [
      Provider<IAlbumRepository>.value(value: repository),
      Provider<SpotifyService>.value(value: SpotifyService()),
      Provider<DiscogsService>.value(value: DiscogsService()),
      Provider<UpdateService>.value(value: updateService),
    ],
    child: MaterialApp(
      theme: theme ?? AppDesign.light,
      home: const SettingsScreen(),
    ),
  );
}

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService({required this.currentVersion, this.updateInfo});

  final String currentVersion;
  final UpdateInfo? updateInfo;

  int getCurrentVersionCalls = 0;
  int checkForUpdateCalls = 0;

  @override
  Future<String> getCurrentVersion() async {
    getCurrentVersionCalls += 1;
    return currentVersion;
  }

  @override
  Future<UpdateInfo?> checkForUpdate() async {
    checkForUpdateCalls += 1;
    return updateInfo;
  }

  @override
  Future<void> downloadAndInstallApk(
    String url,
    void Function(double progress) onProgress,
  ) async {
    onProgress(1.0);
  }

  @override
  Future<void> saveInstalledVersion(String version) async {}
}

class _FakeAlbumRepository implements IAlbumRepository {
  @override
  String? get lastBackupRestoreError => null;

  @override
  int get lastBackupSkippedCount => 0;

  final ValueNotifier<Object?> _listenable = ValueNotifier<Object?>(null);

  int saveBackupCalls = 0;
  int shareBackupCalls = 0;
  int importBackupCalls = 0;

  @override
  ValueListenable get listenable => _listenable;

  @override
  Future<void> init() async {}

  @override
  Future<List<Album>> getAll() async => <Album>[];

  @override
  Future<void> add(Album album) async {}

  @override
  Future<void> update(String albumId, Album album) async {}

  @override
  Future<void> delete(String albumId, {bool preserveFiles = false}) async {}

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
  Future<bool> shareBackup() async {
    shareBackupCalls += 1;
    return true;
  }

  @override
  Future<bool> saveBackupToDevice() async {
    saveBackupCalls += 1;
    return true;
  }

  @override
  Future<bool> importBackup() async {
    importBackupCalls += 1;
    return true;
  }
}
