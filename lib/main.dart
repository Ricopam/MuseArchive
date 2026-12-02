import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/album_repository.dart';
import 'services/artist_photo_search.dart';
import 'services/discogs_service.dart';
import 'services/i_album_repository.dart';
import 'screens/root_shell.dart';
import 'services/theme_manager.dart';
import 'services/setlist_fm_service.dart';
import 'services/spotify_playlist_service.dart';
import 'services/spotify_service.dart';
import 'services/vocadb_service.dart';
import 'services/musicbrainz_service.dart';
import 'services/song_album_finder.dart';
import 'services/update_service.dart';
import 'utils/design_system.dart';
import 'viewmodels/album_form_viewmodel.dart';
import 'viewmodels/album_links_viewmodel.dart';
import 'viewmodels/artists_viewmodel.dart';
import 'viewmodels/concert_groups_viewmodel.dart';
import 'viewmodels/concerts_viewmodel.dart';
import 'viewmodels/folders_viewmodel.dart';
import 'viewmodels/home_viewmodel.dart';
import 'viewmodels/favorite_songs_viewmodel.dart';
import 'viewmodels/song_decisions_viewmodel.dart';
import 'viewmodels/global_artist_settings.dart';

// region 앱 초기화
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 서비스 인스턴스화
  final albumRepository = AlbumRepository();
  // 사용자 폴더(별도 Hive 박스, 백업 folders.json)
  final folderStore = createFolderStore();
  // 같은 앨범 묶음(별도 Hive 박스, 백업 album_links.json)
  final albumLinkStore = createAlbumLinkStore();
  // 공연 플레이리스트(별도 Hive 박스, 백업 concerts.json + concert_images/)
  final concertStore = createConcertStore();
  // 공연 그룹(별도 Hive 박스, 백업 concert_groups.json)
  final concertGroupStore = createConcertGroupStore();
  // 같은 곡 결정(별도 Hive 박스, 백업 song_decisions.json)
  final songDecisionStore = createSongDecisionStore();
  // 곡 즐겨찾기(별도 Hive 박스, 백업 favorite_songs.json)
  final favoriteSongStore = createFavoriteSongStore();
  final DiscogsService discogsService = DiscogsService();
  final VocadbService vocadbService = VocadbService();
  final MusicBrainzService musicBrainzService = MusicBrainzService();
  final SpotifyService spotifyService = SpotifyService();
  final UpdateService updateService = UpdateService();

  // 서비스 초기화
  await albumRepository.init();
  await folderStore.open();
  await albumLinkStore.open();
  await concertStore.open();
  await concertGroupStore.open();
  await songDecisionStore.open();
  await favoriteSongStore.open();
  albumRepository.attachBackupSections([
    folderStore,
    albumLinkStore,
    concertStore,
    concertGroupStore,
    songDecisionStore,
    favoriteSongStore,
  ]);
  await loadTheme();

  runApp(
    MultiProvider(
      providers: [
        // 서비스 프로바이더
        Provider<IAlbumRepository>.value(value: albumRepository),
        Provider<DiscogsService>.value(value: discogsService),
        Provider<VocadbService>.value(value: vocadbService),
        Provider<MusicBrainzService>.value(value: musicBrainzService),
        Provider<SongAlbumFinder>.value(
          value: SongAlbumFinder(
            musicBrainz: musicBrainzService,
            vocadb: vocadbService,
          ),
        ),
        Provider<SpotifyService>.value(value: spotifyService),
        Provider<UpdateService>.value(value: updateService),
        Provider<SetlistFmService>.value(value: SetlistFmService()),
        Provider<SpotifyPlaylistService>.value(value: SpotifyPlaylistService()),
        Provider<ArtistPhotoSearch>.value(value: ArtistPhotoSearch()),

        // 뷰모델 프로바이더
        ChangeNotifierProvider(
          create: (context) => HomeViewModel(albumRepository),
        ),
        ChangeNotifierProvider(create: (context) => GlobalArtistSettings()),
        ChangeNotifierProvider(
          create: (context) => FoldersViewModel(folderStore),
        ),
        ChangeNotifierProvider(
          create: (context) => AlbumLinksViewModel(albumLinkStore),
        ),
        ChangeNotifierProvider(
          create: (context) => ConcertsViewModel(concertStore),
        ),
        ChangeNotifierProvider(
          create: (context) => ConcertGroupsViewModel(concertGroupStore),
        ),
        ChangeNotifierProvider(
          create: (context) => SongDecisionsViewModel(songDecisionStore),
        ),
        ChangeNotifierProvider(
          create: (context) => FavoriteSongsViewModel(favoriteSongStore),
        ),
        // 아티스트 요약: 앨범·같은 곡 결정·같은 앨범 묶음을 읽어 함께 쓴다
        ChangeNotifierProvider(
          create: (context) => ArtistsViewModel(
            albumRepository,
            context.read<HomeViewModel>(),
            context.read<SongDecisionsViewModel>(),
            context.read<AlbumLinksViewModel>(),
          ),
        ),
        ChangeNotifierProxyProvider5<
          IAlbumRepository,
          DiscogsService,
          SpotifyService,
          VocadbService,
          MusicBrainzService,
          AlbumFormViewModel
        >(
          create: (context) => AlbumFormViewModel(
            albumRepository,
            discogsService,
            spotifyService,
            vocadbService,
            musicBrainzService,
          ),
          update:
              (
                context,
                repo,
                discogs,
                spotify,
                vocadb,
                musicBrainz,
                previous,
              ) =>
                  previous ??
                  AlbumFormViewModel(
                    repo,
                    discogs,
                    spotify,
                    vocadb,
                    musicBrainz,
                  ),
        ),
      ],
      child: const MyApp(),
    ),
  );
}
// endregion

// region 메인 앱 위젯
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentMode, child) {
        return MaterialApp(
          title: 'MuseArchive',
          debugShowCheckedModeBanner: false,

          // 테마 설정
          theme: AppDesign.light,
          darkTheme: AppDesign.dark,
          scrollBehavior: const AppScrollBehavior(),
          themeMode: currentMode,

          // 로컬라이제이션 설정
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('ko', 'KR'), Locale('en', 'US')],
          localeResolutionCallback: (locale, supportedLocales) {
            if (locale == null) return supportedLocales.first;

            // 완전 일치 확인
            for (var supportedLocale in supportedLocales) {
              if (supportedLocale.languageCode == locale.languageCode &&
                  supportedLocale.countryCode == locale.countryCode) {
                return supportedLocale;
              }
            }

            // 언어 일치 확인
            for (var supportedLocale in supportedLocales) {
              if (supportedLocale.languageCode == locale.languageCode) {
                return supportedLocale;
              }
            }

            return supportedLocales.first;
          },

          home: const RootShell(),
        );
      },
    );
  }
}

// endregion
