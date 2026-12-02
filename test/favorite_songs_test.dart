import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as path;

import 'package:my_album_app/domain/song_identity.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/favorite_song.dart';
import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/services/backup/backup_service.dart';
import 'package:my_album_app/services/record_store.dart';
import 'package:my_album_app/viewmodels/favorite_songs_viewmodel.dart';

import 'memory_record_store.dart';

Album _album(String id, List<String> songs) => Album(
  id: id,
  title: 'Album $id',
  artists: const ['YOASOBI'],
  tracks: [
    for (var i = 0; i < songs.length; i++) Track(id: '$id-$i', title: songs[i]),
  ],
);

SongGroup _groupOf(List<Album> albums, String title) =>
    groupSongs(albums).firstWhere((g) => g.title == title);

FavoriteSongsViewModel _vm() => FavoriteSongsViewModel(
  MemoryRecordStore<FavoriteSong>(
    fromMap: FavoriteSong.fromMap,
    toMap: (f) => f.toMap(),
    idOf: (f) => f.id,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FavoriteSongsViewModel', () {
    final cd = _album('cd', ['夜に駆ける', '群青']);
    final single = _album('single', ['夜に駆ける']);

    test('묶음 단위로 즐겨찾고, 같은 곡의 다른 앨범도 즐겨찾기가 된다', () async {
      final vm = _vm();
      await vm.add(_groupOf([cd, single], '夜に駆ける'));

      expect(vm.isFavorite(_groupOf([cd, single], '夜に駆ける')), isTrue);
      expect(vm.isFavorite(_groupOf([cd, single], '群青')), isFalse);
    });

    test('즐겨찾을 때 있던 앨범 하나를 지워도 남은 앨범의 같은 곡은 즐겨찾기로 남는다', () async {
      final vm = _vm();
      await vm.add(_groupOf([cd, single], '夜に駆ける'));

      // CD를 지운 뒤 다시 묶어도 싱글의 곡이 기록돼 있다
      expect(vm.isFavorite(_groupOf([single], '夜に駆ける')), isTrue);
    });

    test('나중에 추가한 앨범의 같은 곡도 묶음에 들어오면 즐겨찾기로 보인다', () async {
      final vm = _vm();
      await vm.add(_groupOf([cd], '夜に駆ける'));

      final later = _album('live', ['夜に駆ける (Live)']);
      expect(vm.isFavorite(_groupOf([cd, later], '夜に駆ける')), isTrue);
    });

    test('빼면 묶음의 기록이 모두 지워지고, 되돌리면 그대로 돌아온다', () async {
      final vm = _vm();
      final group = _groupOf([cd, single], '夜に駆ける');
      await vm.add(group);

      final removed = await vm.remove(group);
      expect(removed.map((f) => f.ref), {
        const SongRef(albumId: 'cd', trackId: 'cd-0'),
        const SongRef(albumId: 'single', trackId: 'single-0'),
      });
      expect(vm.isFavorite(group), isFalse);

      await vm.restore(removed);
      expect(vm.isFavorite(group), isTrue);
    });

    test('따로 본 곡 하나만 기록에서 지운다(forget)', () async {
      final vm = _vm();
      final group = _groupOf([cd, single], '夜に駆ける');
      await vm.add(group);

      const singleRef = SongRef(albumId: 'single', trackId: 'single-0');
      final dropped = await vm.forget(singleRef);
      expect(dropped.map((f) => f.ref), [singleRef]);
      expect(vm.isFavorite(_groupOf([single], '夜に駆ける')), isFalse);
      expect(vm.isFavorite(_groupOf([cd], '夜に駆ける')), isTrue);
    });

    test('곡 위치가 없는 기록은 읽을 때 버린다', () {
      expect(() => FavoriteSong.fromMap(const {}), throwsFormatException);
    });
  });

  group('백업 섹션 favorite_songs.json', () {
    late Directory sandbox;
    late BackupService backup;
    late RecordStore<FavoriteSong> store;

    Directory dir(String name) =>
        Directory(path.join(sandbox.path, name))..createSync(recursive: true);

    setUp(() async {
      await Hive.close();
      sandbox = await Directory.systemTemp.createTemp('musearchive_fav_');
      Hive.init(dir('hive').path);
      await Hive.openBox('albumBox');
      await Hive.openBox('artistBox');
      store = createFavoriteSongStore();
      await store.open();
      backup = BackupService(
        albumBox: () => Hive.box('albumBox'),
        artistBox: () => Hive.box('artistBox'),
      )..sections = [store];
    });

    tearDown(() async {
      await Hive.close();
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
    });

    test('백업 왕복에서 즐겨찾기가 그대로 복원된다', () async {
      const ref = SongRef(albumId: 'cd', trackId: 'cd-0');
      await store.put(FavoriteSong(ref: ref, createdAt: DateTime(2026, 12)));
      final zipPath = await backup.exportToTempDirectory(
        dir('temp'),
        timestamp: 1,
      );
      final names = ZipDecoder()
          .decodeBytes(File(zipPath!).readAsBytesSync())
          .files
          .map((f) => f.name);
      expect(names, contains('favorite_songs.json'));

      await store.replaceRecords([]);
      final ok = await backup.importFromZipPath(
        zipPath,
        tempDir: dir('temp2'),
        appDir: dir('app'),
        timestamp: 2,
      );
      expect(ok, isTrue);
      expect(store.byId(FavoriteSong.idOf(ref))?.ref, ref);
    });
  });
}
