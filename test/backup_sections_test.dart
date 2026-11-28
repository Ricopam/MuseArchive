import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as path;

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/services/backup/backup_service.dart';
import 'package:my_album_app/services/record_store.dart';

/// 추가 저장 정보 시험용 기록(이름 + 사진)
class _Note {
  const _Note(this.id, this.name, [this.photoPath]);
  final String id;
  final String name;
  final String? photoPath;

  static _Note fromMap(Map<String, dynamic> map) => _Note(
    map['id'] as String,
    map['name'] as String,
    map['photoPath'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'photoPath': photoPath,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory sandbox;
  late BackupService backup;
  late RecordStore<_Note> notes;

  RecordStore<_Note> makeStore() => RecordStore<_Note>(
    boxName: 'noteBox',
    backupFileName: 'notes.json',
    fromMap: _Note.fromMap,
    toMap: (n) => n.toMap(),
    idOf: (n) => n.id,
    backupImageKey: 'photoPath',
    backupImageFolder: 'note_images',
  );

  Directory dir(String name) =>
      Directory(path.join(sandbox.path, name))..createSync(recursive: true);

  setUp(() async {
    await Hive.close();
    sandbox = await Directory.systemTemp.createTemp('musearchive_sections_');
    Hive.init(dir('hive').path);
    await Hive.openBox('albumBox');
    await Hive.openBox('artistBox');
    notes = makeStore();
    await notes.open();
    backup = BackupService(
      albumBox: () => Hive.box('albumBox'),
      artistBox: () => Hive.box('artistBox'),
    )..sections = [notes];
  });

  tearDown(() async {
    await Hive.close();
    if (await sandbox.exists()) await sandbox.delete(recursive: true);
  });

  group('RecordStore', () {
    test('저장·조회·삭제와 해석 불가 기록 건너뛰기', () async {
      await notes.put(const _Note('n1', '첫 번째'));
      await notes.put(const _Note('n2', '두 번째'));
      await Hive.box('noteBox').put('broken', {'id': 'broken'});

      expect(notes.all().map((n) => n.id), unorderedEquals(['n1', 'n2']));
      expect(notes.byId('n2')?.name, '두 번째');

      await notes.delete('n1');
      expect(notes.byId('n1'), isNull);
    });

    test('replaceRecords는 기존 기록을 바꾸고 건너뛴 수를 돌려준다', () async {
      await notes.put(const _Note('old', '지워질 기록'));

      final skipped = await notes.replaceRecords([
        {'id': 'a', 'name': '새 기록'},
        {'id': 'b'},
      ]);

      expect(skipped, 1);
      expect(notes.all().map((n) => n.id), ['a']);
    });
  });

  group('BackupService 추가 저장 정보', () {
    test('백업 왕복에서 기록과 사진이 그대로 복원된다', () async {
      final photo = File(path.join(dir('source').path, 'stage.jpg'))
        ..writeAsBytesSync([7, 8, 9]);
      await Hive.box(
        'albumBox',
      ).add(Album(id: 'a1', title: '앨범', artists: ['가수']).toMap());
      await notes.put(_Note('n1', '공연 사진 있음', photo.path));
      await notes.put(const _Note('n2', '사진 없음'));

      final zipPath = await backup.exportToTempDirectory(
        dir('temp'),
        timestamp: 1,
      );
      expect(zipPath, isNotNull);
      final names = ZipDecoder()
          .decodeBytes(File(zipPath!).readAsBytesSync())
          .files
          .map((f) => f.name);
      expect(names, containsAll(['albums.json', 'artists.json', 'notes.json']));
      expect(names.where((n) => n.startsWith('note_images/')), hasLength(1));

      await notes.replaceRecords([]);
      final appDir = dir('app');
      final ok = await backup.importFromZipPath(
        zipPath,
        tempDir: dir('temp2'),
        appDir: appDir,
        timestamp: 2,
      );

      expect(ok, isTrue);
      final restored = notes.byId('n1')!;
      expect(restored.name, '공연 사진 있음');
      expect(path.isWithin(appDir.path, restored.photoPath!), isTrue);
      expect(File(restored.photoPath!).readAsBytesSync(), [7, 8, 9]);
      expect(notes.byId('n2')?.photoPath, isNull);
      expect(Hive.box('albumBox').length, 1);
    });

    test('추가 파일이 없는 구버전 백업은 빈 목록으로 복원된다', () async {
      await Hive.box(
        'albumBox',
      ).add(Album(id: 'a1', title: '앨범', artists: ['가수']).toMap());
      // 구버전 백업 재현: 추가 저장 정보 없이 만든다
      backup.sections = const [];
      final zipPath = await backup.exportToTempDirectory(
        dir('temp'),
        timestamp: 3,
      );

      await notes.put(const _Note('n1', '복원 뒤 사라져야 함'));
      backup.sections = [notes];
      final ok = await backup.importFromZipPath(
        zipPath!,
        tempDir: dir('temp2'),
        appDir: dir('app'),
        timestamp: 4,
      );

      expect(ok, isTrue);
      expect(notes.all(), isEmpty);
      expect(Hive.box('albumBox').length, 1);
    });

    test('추가 파일 형식이 깨지면 기존 데이터를 지우지 않고 실패한다', () async {
      await Hive.box(
        'albumBox',
      ).add(Album(id: 'keep', title: '보존', artists: ['가수']).toMap());
      await notes.put(const _Note('keep', '보존할 기록'));

      final zipPath = path.join(sandbox.path, 'broken.zip');
      final encoder = ZipFileEncoder()..create(zipPath);
      final work = dir('work');
      final albums = File(path.join(work.path, 'albums.json'))
        ..writeAsStringSync('[{"id":"x","title":"t","artists":["a"]}]');
      final broken = File(path.join(work.path, 'notes.json'))
        ..writeAsStringSync('{"note": "목록이 아님"}');
      await encoder.addFile(albums);
      await encoder.addFile(broken);
      await encoder.close();

      final ok = await backup.importFromZipPath(
        zipPath,
        tempDir: dir('temp'),
        appDir: dir('app'),
        timestamp: 5,
      );

      expect(ok, isFalse);
      expect(backup.lastRestoreError, contains('notes.json'));
      expect(notes.byId('keep')?.name, '보존할 기록');
      expect(Hive.box('albumBox').length, 1);
    });
  });
}
