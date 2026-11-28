import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as path;

import '../../models/album.dart';
import '../../models/artist.dart';
import '../../utils/file_utils.dart';
import '../album_backup_utils.dart';
import 'backup_section.dart';

/// 백업 zip 만들기와 복원.
///
/// zip 구성: albums.json · artists.json · images/ · artist_images/
/// + 추가 저장 정보마다 JSON 파일 1개(+ 이미지 폴더).
/// 복원은 전부 해석·스테이징한 뒤에만 기존 데이터를 지워 실패 시 데이터를 보존한다.
class BackupService {
  BackupService({required this.albumBox, required this.artistBox});

  final Box Function() albumBox;
  final Box Function() artistBox;

  /// 앨범·아티스트 외에 함께 백업할 저장 정보
  List<BackupSection> sections = const [];

  /// 마지막 복원 시도의 실패 사유(사용자 표시용). 성공 시 null.
  String? lastRestoreError;

  /// 마지막 복원에서 해석하지 못해 건너뛴 항목 수
  int lastSkippedCount = 0;
  int _skippedMalformed = 0;

  // region 내보내기
  Future<String?> exportToTempDirectory(
    Directory tempDir, {
    int? timestamp,
  }) async {
    Directory? backupDir;
    String? zipFilePath;
    final effectiveTimestamp =
        timestamp ?? DateTime.now().millisecondsSinceEpoch;

    try {
      backupDir = Directory('${tempDir.path}/backup_$effectiveTimestamp');
      await backupDir.create(recursive: true);

      final albums = albumBox().values.map((e) => Album.fromMap(e)).toList();
      final albumImagesDir = Directory('${backupDir.path}/images');
      await albumImagesDir.create(recursive: true);

      final albumsJson = <Map<String, dynamic>>[];
      for (final album in albums) {
        final albumJson = album.toMap();
        albumJson['imagePath'] = await _copyImageForBackup(
          album.imagePath,
          albumImagesDir,
          prefix: 'album_${album.id}',
          zipFolder: 'images',
        );
        albumsJson.add(albumJson);
      }

      final albumsFile = File('${backupDir.path}/albums.json');
      await albumsFile.writeAsString(jsonEncode(albumsJson));

      final artists = artistBox().values.map((e) => Artist.fromMap(e)).toList();
      final artistImagesDir = Directory('${backupDir.path}/artist_images');
      await artistImagesDir.create(recursive: true);

      final artistsJson = <Map<String, dynamic>>[];
      for (final artist in artists) {
        final artistJson = artist.toMap();
        artistJson['imagePath'] = await _copyImageForBackup(
          artist.imagePath,
          artistImagesDir,
          prefix: 'artist_${artist.id}',
          zipFolder: 'artist_images',
        );
        artistsJson.add(artistJson);
      }

      final artistsFile = File('${backupDir.path}/artists.json');
      await artistsFile.writeAsString(jsonEncode(artistsJson));

      final sectionFiles = <File>[];
      final sectionImageDirs = <String, Directory>{};
      for (final section in sections) {
        sectionFiles.add(
          await _writeSection(section, backupDir, sectionImageDirs),
        );
      }

      zipFilePath =
          '${tempDir.path}/muse_archive_backup_$effectiveTimestamp.zip';
      final encoder = ZipFileEncoder();
      encoder.create(zipFilePath);

      await encoder.addFile(albumsFile);
      await encoder.addFile(artistsFile);
      for (final file in sectionFiles) {
        await encoder.addFile(file);
      }
      await _addImageFolder(encoder, albumImagesDir, 'images');
      await _addImageFolder(encoder, artistImagesDir, 'artist_images');
      for (final entry in sectionImageDirs.entries) {
        await _addImageFolder(encoder, entry.value, entry.key);
      }

      await encoder.close();

      final size = await File(zipFilePath).length();
      if (size <= 22) {
        throw Exception(
          'Backup file generation failed (size too small: ${size}B)',
        );
      }

      return zipFilePath;
    } catch (e) {
      debugPrint('Backup export failed: $e');
      if (zipFilePath != null) {
        await _deleteQuietly(File(zipFilePath));
      }
      return null;
    } finally {
      if (backupDir != null) await _deleteQuietly(backupDir);
    }
  }

  /// 이미지를 백업 폴더에 복사하고 zip 안 상대 경로를 돌려준다. 없으면 null.
  Future<String?> _copyImageForBackup(
    String? rawPath,
    Directory targetDir, {
    required String prefix,
    required String zipFolder,
  }) async {
    final imagePath = rawPath?.trim();
    if (imagePath == null || imagePath.isEmpty) return rawPath;
    final imageFile = File(imagePath);
    if (!await imageFile.exists()) return null;
    final fileName = buildBackupImageFileName(prefix, imagePath);
    await imageFile.copy('${targetDir.path}/$fileName');
    return '$zipFolder/$fileName';
  }

  Future<File> _writeSection(
    BackupSection section,
    Directory backupDir,
    Map<String, Directory> imageDirs,
  ) async {
    final records = section.exportRecords();
    final imageKey = section.backupImageKey;
    final imageFolder = section.backupImageFolder;
    if (imageKey != null && imageFolder != null) {
      final imagesDir = Directory('${backupDir.path}/$imageFolder');
      await imagesDir.create(recursive: true);
      imageDirs[imageFolder] = imagesDir;
      for (var i = 0; i < records.length; i++) {
        final record = records[i];
        record[imageKey] = await _copyImageForBackup(
          record[imageKey] as String?,
          imagesDir,
          prefix: '${imageFolder}_$i',
          zipFolder: imageFolder,
        );
      }
    }
    final file = File('${backupDir.path}/${section.backupFileName}');
    await file.writeAsString(jsonEncode(records));
    return file;
  }

  Future<void> _addImageFolder(
    ZipFileEncoder encoder,
    Directory dir,
    String zipFolder,
  ) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File) {
        await encoder.addFile(
          entity,
          '$zipFolder/${path.basename(entity.path)}',
        );
      }
    }
  }
  // endregion

  // region 복원
  Future<bool> importFromZipPath(
    String zipPath, {
    required Directory tempDir,
    required Directory appDir,
    int? timestamp,
  }) async {
    lastRestoreError = null;
    lastSkippedCount = 0;
    _skippedMalformed = 0;
    Directory? extractDir;
    Directory? stageDir;
    final effectiveTimestamp =
        timestamp ?? DateTime.now().millisecondsSinceEpoch;

    try {
      extractDir = Directory('${tempDir.path}/restore_$effectiveTimestamp');
      await extractDir.create(recursive: true);

      final bytes = await File(zipPath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      // 추출이 끝나기 전에 스테이징하면 이미지 해석이 누락된다
      await extractArchiveToDisk(archive, extractDir.path);

      // 구버전·재압축 zip에서 albums.json이 하위 폴더에 있을 수 있다
      final albumsFile = findBackupJsonFile(extractDir, 'albums.json');
      if (albumsFile == null) {
        throw Exception('백업 파일에서 albums.json을 찾을 수 없습니다.');
      }
      final backupRoot = albumsFile.parent;

      final albumsJsonRaw = decodeBackupList(await albumsFile.readAsString());
      if (albumsJsonRaw == null) {
        throw Exception('앨범 백업 데이터 형식이 올바르지 않습니다.');
      }

      final artistsFile = findBackupJsonFile(backupRoot, 'artists.json');
      List<dynamic>? artistsJsonRaw;
      if (artistsFile != null && await artistsFile.exists()) {
        artistsJsonRaw = decodeBackupList(await artistsFile.readAsString());
        if (artistsJsonRaw == null) {
          throw Exception('아티스트 백업 데이터 형식이 올바르지 않습니다.');
        }
      }

      stageDir = Directory('${tempDir.path}/restore_stage_$effectiveTimestamp');
      await stageDir.create(recursive: true);

      final stagedAlbumImagesDir = Directory('${stageDir.path}/album_images');
      await stagedAlbumImagesDir.create(recursive: true);
      final stagedArtistImagesDir = Directory('${stageDir.path}/artist_images');
      await stagedArtistImagesDir.create(recursive: true);

      // 한 항목의 파싱 실패가 전체 복원을 중단시키지 않도록 항목별로 건너뛴다
      var skippedAlbums = 0;
      final stagedAlbums = <Map<String, dynamic>>[];
      for (final albumData in albumsJsonRaw) {
        try {
          final albumMap = parseBackupJsonMap(albumData, 'album');
          final album = Album.fromMap(normalizeBackupAlbumMap(albumMap));
          final stagedAlbum = album.toMap();
          stagedAlbum['imagePath'] = await _stageImage(
            backupRoot,
            album.imagePath,
            stagedAlbumImagesDir,
            fileStem: 'album_${album.id}',
            searchFolders: const ['images'],
            logLabel: 'albumId=${album.id}',
          );
          stagedAlbums.add(stagedAlbum);
        } catch (e) {
          skippedAlbums++;
          debugPrint('[Backup] 앨범 항목 건너뜀: $e');
        }
      }

      // 파일은 정상인데 전부 파싱 실패면 데이터를 건드리지 않고 실패 처리한다
      if (albumsJsonRaw.isNotEmpty && stagedAlbums.isEmpty) {
        throw Exception('앨범 데이터를 해석할 수 없습니다.');
      }

      var skippedArtists = 0;
      final stagedArtists = <Map<String, dynamic>>[];
      if (artistsJsonRaw != null) {
        for (final artistData in artistsJsonRaw) {
          try {
            final artistMap = parseBackupJsonMap(artistData, 'artist');
            final artist = Artist.fromMap(normalizeBackupArtistMap(artistMap));
            final stagedArtist = artist.toMap();
            stagedArtist['imagePath'] = await _stageImage(
              backupRoot,
              artist.imagePath,
              stagedArtistImagesDir,
              fileStem: 'artist_${artist.id}',
              searchFolders: const ['artist_images', 'images'],
              logLabel: 'artistId=${artist.id}',
            );
            stagedArtists.add(stagedArtist);
          } catch (e) {
            skippedArtists++;
            debugPrint('[Backup] 아티스트 항목 건너뜀: $e');
          }
        }
      }

      // 추가 저장 정보도 기존 데이터를 지우기 전에 모두 해석해 둔다
      final stagedSections = <BackupSection, List<Map<String, dynamic>>>{};
      for (final section in sections) {
        stagedSections[section] = await _stageSection(
          section,
          backupRoot,
          stageDir,
        );
      }

      await _resetDirectory(appDir, 'album_images');
      await _resetDirectory(appDir, 'artist_images');

      // 이미지 디렉터리가 통째로 바뀌므로 경로 캐시를 전부 버린다
      clearFileExistsCache();

      // 파일 작업(이미지 이동)을 모두 먼저 끝내고 저장소 쓰기를 마지막에 몰아,
      // 중간 실패로 앨범과 추가 저장 정보가 서로 다른 백업 상태가 되는 구간을 줄인다
      final currentStageDir = stageDir;
      for (final album in stagedAlbums) {
        await _moveStagedImage(album, 'imagePath', currentStageDir, appDir);
      }
      for (final artist in stagedArtists) {
        await _moveStagedImage(artist, 'imagePath', currentStageDir, appDir);
      }
      for (final entry in stagedSections.entries) {
        final imageKey = entry.key.backupImageKey;
        final imageFolder = entry.key.backupImageFolder;
        if (imageKey == null || imageFolder == null) continue;
        await _resetDirectory(appDir, imageFolder);
        for (final record in entry.value) {
          await _moveStagedImage(record, imageKey, currentStageDir, appDir);
        }
      }

      await albumBox().clear();
      await artistBox().clear();
      for (final album in stagedAlbums) {
        await albumBox().add(album);
      }
      for (final artist in stagedArtists) {
        await artistBox().add(artist);
      }
      var skippedSections = 0;
      for (final entry in stagedSections.entries) {
        skippedSections += await entry.key.replaceRecords(entry.value);
      }

      lastSkippedCount =
          skippedAlbums + skippedArtists + skippedSections + _skippedMalformed;
      return true;
    } catch (e) {
      debugPrint('Backup restore failed: $e');
      lastRestoreError = e is Exception
          ? e.toString().replaceFirst('Exception: ', '')
          : '복원 중 오류가 발생했습니다.';
      return false;
    } finally {
      if (stageDir != null) await _deleteQuietly(stageDir);
      if (extractDir != null) await _deleteQuietly(extractDir);
    }
  }

  /// 백업 안 이미지를 스테이징 폴더로 복사하고 스테이징 상대 경로를 돌려준다.
  Future<String?> _stageImage(
    Directory backupRoot,
    String? rawPath,
    Directory stagedDir, {
    required String fileStem,
    required List<String> searchFolders,
    required String logLabel,
  }) async {
    final imagePath = rawPath?.trim();
    if (imagePath == null || imagePath.isEmpty) return null;
    final sourceImage = resolveBackupImageFile(
      backupRoot,
      imagePath,
      searchFolders: searchFolders,
    );
    if (sourceImage == null) {
      debugPrint('[Backup] 이미지 해석 실패: $logLabel, path=$imagePath');
      return null;
    }
    final fileName = '$fileStem${path.extension(sourceImage.path)}';
    await sourceImage.copy('${stagedDir.path}/$fileName');
    return '${path.basename(stagedDir.path)}/$fileName';
  }

  /// 추가 저장 정보 파일을 해석한다. 파일이 없으면(구버전 백업) 빈 목록.
  Future<List<Map<String, dynamic>>> _stageSection(
    BackupSection section,
    Directory backupRoot,
    Directory stageDir,
  ) async {
    final file = findBackupJsonFile(backupRoot, section.backupFileName);
    if (file == null) return [];
    final raw = decodeBackupList(await file.readAsString());
    if (raw == null) {
      throw Exception('${section.backupFileName} 형식이 올바르지 않습니다.');
    }
    final records = raw
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .toList();
    // Map이 아닌 항목은 해석할 수 없어 건너뛴 수에 넣는다
    _skippedMalformed += raw.length - records.length;

    final imageKey = section.backupImageKey;
    final imageFolder = section.backupImageFolder;
    if (imageKey != null && imageFolder != null) {
      final stagedDir = Directory('${stageDir.path}/$imageFolder');
      await stagedDir.create(recursive: true);
      for (var i = 0; i < records.length; i++) {
        records[i][imageKey] = await _stageImage(
          backupRoot,
          records[i][imageKey] as String?,
          stagedDir,
          fileStem: '${imageFolder}_$i',
          searchFolders: [imageFolder],
          logLabel: '${section.backupFileName}[$i]',
        );
      }
    }
    return records;
  }

  /// 스테이징한 이미지를 앱 폴더로 옮기고 기록의 경로를 절대 경로로 바꾼다.
  Future<void> _moveStagedImage(
    Map<String, dynamic> record,
    String imageKey,
    Directory stageDir,
    Directory appDir,
  ) async {
    final stagedImagePath = record[imageKey] as String?;
    if (stagedImagePath == null) return;
    final stagedFile = File(path.join(stageDir.path, stagedImagePath));
    if (!await stagedFile.exists()) {
      record[imageKey] = null;
      return;
    }
    final newImagePath = path.normalize(
      path.join(appDir.path, stagedImagePath),
    );
    await stagedFile.copy(newImagePath);
    record[imageKey] = newImagePath;
  }

  Future<Directory> _resetDirectory(Directory appDir, String name) async {
    final dir = Directory('${appDir.path}/$name');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return dir;
  }
  // endregion

  /// 임시 파일 정리. 정리 실패는 백업 결과에 영향이 없어 로그만 남긴다.
  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) await entity.delete(recursive: true);
    } catch (e) {
      debugPrint('[Backup] 임시 파일 정리 실패: $e');
    }
  }
}
