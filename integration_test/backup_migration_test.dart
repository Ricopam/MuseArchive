import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'package:my_album_app/domain/edition.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/favorite_song.dart';
import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/models/user_folder.dart';
import 'package:my_album_app/services/album_repository.dart';
import 'package:my_album_app/services/backup/backup_section.dart';
import 'package:my_album_app/services/record_store.dart';
import 'package:my_album_app/viewmodels/album_links_viewmodel.dart';
import 'package:my_album_app/viewmodels/concert_groups_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/favorite_songs_viewmodel.dart';
import 'package:my_album_app/viewmodels/folders_viewmodel.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';

// 기기 이전 시험(실기 2단계). 시스템 파일 선택 창 없이 앱과 같은 백업·복원 경로를 실제 저장소로 실행한다.
//   1) MIGRATION_PHASE=export : 모든 종류의 데이터를 만들어 백업 zip을 만들고, zip과 기대값을
//      로그(MIG_ZIP:·MIG_EXP: base64 줄)로 내보낸다. flutter test가 끝나면 앱을 지워 파일이 남지 않기 때문.
//   2) MIGRATION_PHASE=import : 새로 설치된 빈 앱이 app_flutter/migration/ready를 기다린다(최대 180초).
//      그동안 호스트가 로그에서 되살린 backup.zip·expected.json을 run-as로 그 폴더에 넣고 ready를 만든다.
//      그 뒤 zip을 복원해 기대값과 한 항목씩(사진은 파일 내용으로) 비교한다.
// 실행: flutter test integration_test/backup_migration_test.dart -d <기기> --dart-define=MIGRATION_PHASE=export
const _phase = String.fromEnvironment('MIGRATION_PHASE');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AlbumRepository repository;
  late List<RecordStore<Object>> stores;
  late RecordStore<Concert> concertStore;
  late Directory appDir;
  late Directory migrationDir;

  setUpAll(() async {
    repository = AlbumRepository();
    await repository.init();
    concertStore = createConcertStore();
    stores = [
      createFolderStore(),
      createAlbumLinkStore(),
      concertStore,
      createConcertGroupStore(),
      createSongDecisionStore(),
      createFavoriteSongStore(),
    ];
    for (final s in stores) {
      await s.open();
    }
    repository.attachBackupSections(stores);
    appDir = await getApplicationDocumentsDirectory();
    migrationDir = Directory('${appDir.path}/migration');
  });

  /// 사진 경로는 기기마다 달라도 되므로 파일 내용으로 바꿔 비교한다(없으면 MISSING)
  Object? imageOf(Object? path) {
    if (path is! String || path.isEmpty) return path;
    final file = File(path);
    return file.existsSync()
        ? base64Encode(file.readAsBytesSync())
        : 'MISSING:$path';
  }

  Map<String, dynamic> withImage(Map<String, dynamic> record, String? key) => {
    ...record,
    if (key != null && record.containsKey(key)) key: imageOf(record[key]),
  };

  List<Map<String, dynamic>> sorted(Iterable<Map<String, dynamic>> records) =>
      [...records]..sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));

  /// 기기에 저장된 모든 데이터(앨범·아티스트·추가 저장 정보 6종)
  Future<Map<String, dynamic>> snapshot() async => {
    'albums': sorted(
      (await repository.getAll()).map((a) => withImage(a.toMap(), 'imagePath')),
    ),
    'artists': sorted(
      repository.getAllArtists().map((a) => withImage(a.toMap(), 'imagePath')),
    ),
    for (final BackupSection s in stores)
      s.backupFileName: sorted(
        s.exportRecords().map((r) => withImage(r, s.backupImageKey)),
      ),
  };

  testWidgets('기기 이전 시험: $_phase', (tester) async {
    if (_phase == 'export') {
      expect((await repository.getAll()), isEmpty, reason: '빈 앱에서 시작해야 한다');
      final seedDir = Directory('${appDir.path}/seed')
        ..createSync(recursive: true);
      File seedFile(String name, List<int> bytes) =>
          File('${seedDir.path}/$name')..writeAsBytesSync(bytes);

      final header = Track(title: 'Disc 1', isHeader: true);
      final gunjou = Track(title: '群青', titleKr: '군청');
      final idol = Track(title: 'アイドル');
      final book = Album(
        title: 'THE BOOK',
        titleKr: '더 북',
        artists: const ['YOASOBI'],
        catalogNumber: 'XSCL-1',
        description: '이전 시험 앨범',
        labels: const ['Sony'],
        formats: const ['CD'],
        genres: const ['J-Pop'],
        styles: const ['Pop'],
        linkUrl: 'https://example.com/book',
        tracks: [header, gunjou, idol],
        editions: const [Edition.limited, Edition.signed],
        imagePath: seedFile('cover.jpg', List.generate(64, (i) => i)).path,
      );
      final wish = Album(
        title: 'THE BOOK 3',
        artists: const ['YOASOBI'],
        isWishlist: true,
        tracks: [Track(title: 'アイドル')],
      );
      await repository.add(book);
      await repository.add(wish);
      await repository.updateArtistImage(
        'YOASOBI',
        seedFile('artist.jpg', List.generate(48, (i) => 255 - i)).path,
      );
      await repository.updateArtistMetadata('YOASOBI', ['요아소비'], ['Sony']);

      final now = DateTime(2026, 12, 3);
      final ref = SongRef(albumId: book.id, trackId: gunjou.id);
      await stores[0].put(
        UserFolder(
          id: 'f1',
          name: '자주 듣는',
          albumIds: [book.id],
          createdAt: now,
        ),
      );
      await stores[1].put(
        AlbumLink(id: 'l1', albumIds: [book.id, wish.id], createdAt: now),
      );
      final concert = await ConcertsViewModel(concertStore).create(
        name: '도쿄 공연',
        artist: 'YOASOBI',
        date: '2026-04-05',
        venue: '도쿄돔',
        songs: [
          ConcertSong(
            id: 's1',
            title: '群青',
            link: SongLink(
              albumId: book.id,
              trackId: gunjou.id,
              trackTitle: '群青',
            ),
          ),
          const ConcertSong(id: 's2', title: 'UNDEAD'),
        ],
        source: ConcertSource.setlistFm,
        sourceUrl: 'https://www.setlist.fm/x',
        photoSourcePath: seedFile(
          'concert.jpg',
          List.generate(80, (i) => i * 3 % 256),
        ).path,
      );
      await stores[3].put(
        ConcertGroup(
          id: 'g1',
          name: '2026 투어',
          concertIds: [concert.id],
          createdAt: now,
        ),
      );
      await stores[4].put(
        SongDecision(
          id: 'd1',
          kind: SongDecisionKind.split,
          a: ref,
          b: SongRef(albumId: wish.id, trackId: wish.tracks.first.id),
          createdAt: now,
        ),
      );
      await stores[5].put(FavoriteSong(ref: ref, createdAt: now));

      final expected = await snapshot();
      // 모든 종류가 실제로 들어 있고 사진이 파일로 있다
      for (final entry in expected.entries) {
        expect(entry.value, isNotEmpty, reason: '${entry.key} 비어 있음');
      }
      expect(jsonEncode(expected), isNot(contains('MISSING')));

      final zipPath = await repository.exportBackupFromTempDirectory(
        await getTemporaryDirectory(),
      );
      expect(zipPath, isNotNull);
      migrationDir.createSync(recursive: true);
      File(zipPath!).copySync('${migrationDir.path}/backup.zip');
      File(
        '${migrationDir.path}/expected.json',
      ).writeAsStringSync(jsonEncode(expected));
      // flutter test는 끝나면 앱을 지우므로, 옮길 파일을 로그로 내보낸다(호스트가 받아 새 기기에 넣음)
      void emit(String tag, List<int> bytes) {
        final text = base64Encode(bytes);
        for (var i = 0; i < text.length; i += 800) {
          // ignore: avoid_print
          print(
            '$tag:${text.substring(i, i + 800 > text.length ? text.length : i + 800)}',
          );
        }
      }

      emit('MIG_ZIP', File(zipPath).readAsBytesSync());
      emit('MIG_EXP', utf8.encode(jsonEncode(expected)));
      // ignore: avoid_print
      print('MIGRATION_EXPORT_OK ${File(zipPath).lengthSync()} bytes');
    } else if (_phase == 'import') {
      // 새 기기: 데이터가 하나도 없어야 한다
      final empty = await snapshot();
      for (final entry in empty.entries) {
        expect(entry.value, isEmpty, reason: '새 기기인데 ${entry.key}가 있음');
      }
      final zip = File('${migrationDir.path}/backup.zip');
      final done = File('${migrationDir.path}/ready');
      // 호스트가 새 기기(이 앱)에 백업 파일을 넣을 때까지 기다린다
      // ignore: avoid_print
      print('MIGRATION_WAITING ${migrationDir.path}');
      for (var i = 0; i < 180 && !done.existsSync(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 1)),
        );
      }
      expect(done.existsSync(), isTrue, reason: '백업 파일이 들어오지 않음');
      final expected =
          jsonDecode(
                File('${migrationDir.path}/expected.json').readAsStringSync(),
              )
              as Map<String, dynamic>;

      final ok = await repository.importBackupFromZipPath(
        zip.path,
        tempDir: await getTemporaryDirectory(),
        appDir: appDir,
      );
      expect(ok, isTrue, reason: '복원 실패: ${repository.lastBackupRestoreError}');

      final actual = await snapshot();
      for (final key in expected.keys) {
        expect(
          jsonEncode(actual[key]),
          jsonEncode(expected[key]),
          reason: '$key 가 이전 전과 다름',
        );
      }
      // ignore: avoid_print
      print(
        'MIGRATION_IMPORT_OK ${[for (final e in actual.entries) '${e.key}=${(e.value as List).length}'].join(' ')}',
      );
    } else {
      markTestSkipped('MIGRATION_PHASE가 없어 건너뜀');
    }
  });
}
