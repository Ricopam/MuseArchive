import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as path;

import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/services/backup/backup_service.dart';
import 'package:my_album_app/services/record_store.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';

import 'memory_record_store.dart';

const _a = SongRef(albumId: 'cd', trackId: 't1');
const _b = SongRef(albumId: 'single', trackId: 't9');

SongDecision _decision(String id) => SongDecision(
  id: id,
  kind: SongDecisionKind.split,
  a: _a,
  b: _b,
  createdAt: DateTime(2026, 11, 29),
);

void main() {
  group('같은 곡 결정 모델', () {
    test('저장 형식 왕복이 같은 값을 돌려준다', () {
      final back = SongDecision.fromMap(_decision('d1').toMap());
      expect(back.id, 'd1');
      expect(back.kind, SongDecisionKind.split);
      expect(back.a, _a);
      expect(back.b, _b);
      expect(back.createdAt, DateTime(2026, 11, 29));
    });

    test('종류·곡 참조가 없거나 모르는 종류면 형식 오류', () {
      expect(
        () => SongDecision.fromMap({'id': 'x', 'kind': 'merge'}),
        throwsFormatException,
      );
      expect(
        () => SongDecision.fromMap({
          ..._decision('d1').toMap(),
          'kind': 'unknown',
        }),
        throwsFormatException,
      );
    });
  });

  group('결정 저장·되돌리기', () {
    test('결정하면 목록에 생기고 되돌리면 사라진다', () async {
      final store = MemoryRecordStore<SongDecision>(
        fromMap: SongDecision.fromMap,
        toMap: (d) => d.toMap(),
        idOf: (d) => d.id,
      );
      final vm = SongDecisionsViewModel(
        store,
        now: () => DateTime(2026, 11, 29, 12),
      );
      var notified = 0;
      vm.addListener(() => notified++);

      final d = await vm.decide(SongDecisionKind.merge, _a, _b);
      expect(vm.decisions.single.kind, SongDecisionKind.merge);
      expect(vm.decisions.single.createdAt, DateTime(2026, 11, 29, 12));

      await vm.undo(d);
      expect(vm.decisions, isEmpty);
      expect(notified, 2);
      vm.dispose();
    });
  });

  group('백업 섹션 song_decisions.json', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory sandbox;
    late BackupService backup;
    late RecordStore<SongDecision> store;

    Directory dir(String name) =>
        Directory(path.join(sandbox.path, name))..createSync(recursive: true);

    setUp(() async {
      await Hive.close();
      sandbox = await Directory.systemTemp.createTemp('musearchive_songs_');
      Hive.init(dir('hive').path);
      await Hive.openBox('albumBox');
      await Hive.openBox('artistBox');
      store = createSongDecisionStore();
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

    test('백업 왕복에서 결정이 그대로 복원된다', () async {
      await store.put(_decision('d1'));
      final zipPath = await backup.exportToTempDirectory(
        dir('temp'),
        timestamp: 1,
      );
      final names = ZipDecoder()
          .decodeBytes(File(zipPath!).readAsBytesSync())
          .files
          .map((f) => f.name);
      expect(names, contains('song_decisions.json'));

      await store.replaceRecords([]);
      final ok = await backup.importFromZipPath(
        zipPath,
        tempDir: dir('temp2'),
        appDir: dir('app'),
        timestamp: 2,
      );
      expect(ok, isTrue);
      expect(store.byId('d1')?.b, _b);
    });

    test('결정 파일이 없는 구버전 백업은 결정 없이 복원된다', () async {
      backup.sections = const [];
      final zipPath = await backup.exportToTempDirectory(
        dir('temp'),
        timestamp: 3,
      );
      await store.put(_decision('d1'));
      backup.sections = [store];
      final ok = await backup.importFromZipPath(
        zipPath!,
        tempDir: dir('temp2'),
        appDir: dir('app'),
        timestamp: 4,
      );
      expect(ok, isTrue);
      expect(store.all(), isEmpty);
    });
  });
}
