import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../domain/unlock.dart';
import '../models/album.dart';
import '../models/concert.dart';
import '../services/record_store.dart';

/// 공연 저장소(Hive 'concertBox', 백업 'concerts.json' + 'concert_images/')
RecordStore<Concert> createConcertStore() => RecordStore<Concert>(
  boxName: 'concertBox',
  backupFileName: 'concerts.json',
  fromMap: Concert.fromMap,
  toMap: (c) => c.toMap(),
  idOf: (c) => c.id,
  backupImageKey: 'photoPath',
  backupImageFolder: 'concert_images',
);

/// 고른 사진을 앱 폴더로 복사하고 새 경로를 돌려준다(원본이 지워져도 남게)
typedef PersistPhoto = Future<String> Function(String sourcePath);

/// 앱 폴더에 복사해 둔 사진을 지운다(바꾸거나 공연을 지울 때)
typedef RemovePhoto = Future<void> Function(String path);

Future<void> _deleteAppPhoto(String path) async {
  // 앱이 복사한 사진만 지운다(사용자 갤러리 원본은 건드리지 않음)
  if (!path.contains('concert_images')) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } catch (e) {
    // 정리 실패는 쓰지 않는 파일로만 남고 공연 기록에는 영향이 없다
    debugPrint('공연 사진 정리 실패: $e');
  }
}

Future<String> _copyIntoAppFolder(String sourcePath) async {
  final appDir = await getApplicationDocumentsDirectory();
  final dir = Directory(path.join(appDir.path, 'concert_images'));
  await dir.create(recursive: true);
  final target = path.join(
    dir.path,
    '${DateTime.now().millisecondsSinceEpoch}${path.extension(sourcePath)}',
  );
  await File(sourcePath).copy(target);
  return target;
}

/// 공연 목록과 저장·삭제·사진 바꾸기, 앨범 목록 기준 해금 계산
class ConcertsViewModel extends ChangeNotifier {
  ConcertsViewModel(
    this._store, {
    PersistPhoto? persistPhoto,
    RemovePhoto? removePhoto,
  }) : _persistPhoto = persistPhoto ?? _copyIntoAppFolder,
       _removePhoto = removePhoto ?? _deleteAppPhoto {
    _store.listenable.addListener(notifyListeners);
  }

  final RecordStore<Concert> _store;
  final PersistPhoto _persistPhoto;
  final RemovePhoto _removePhoto;

  SongIndex? _index;
  List<Album>? _indexedAlbums;

  @override
  void dispose() {
    _store.listenable.removeListener(notifyListeners);
    super.dispose();
  }

  /// 최근 공연 먼저(날짜 없으면 만든 순서)
  List<Concert> get concerts => _store.all()
    ..sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });

  Concert? byId(String id) => _store.byId(id);

  /// 앨범 목록이 바뀔 때만 곡 색인을 다시 만든다(같은 목록이면 재사용)
  SongIndex indexFor(List<Album> albums) {
    if (!identical(albums, _indexedAlbums) || _index == null) {
      _index = SongIndex(albums);
      _indexedAlbums = albums;
    }
    return _index!;
  }

  List<UnlockState> statesOf(Concert concert, SongIndex index) => [
    for (final s in concert.songs) index.stateFor(s.link?.trackTitle),
  ];

  UnlockSummary summaryOf(Concert concert, SongIndex index) =>
      UnlockSummary.of(statesOf(concert, index));

  /// 새 공연을 저장한다. 사진은 앱 폴더로 복사한다.
  Future<Concert> create({
    required String name,
    required String artist,
    required String date,
    required String venue,
    required List<ConcertSong> songs,
    ConcertSource source = ConcertSource.manual,
    String? sourceUrl,
    String? photoSourcePath,
  }) async {
    final concert = Concert(
      id: const Uuid().v4(),
      name: name.trim(),
      artist: artist.trim(),
      date: date.trim(),
      venue: venue.trim(),
      songs: songs,
      source: source,
      sourceUrl: sourceUrl,
      photoPath: photoSourcePath == null
          ? null
          : await _persistPhoto(photoSourcePath),
      createdAt: DateTime.now(),
    );
    await _store.put(concert);
    return concert;
  }

  Future<void> update(Concert concert) => _store.put(concert);

  Future<void> changePhoto(String concertId, String sourcePath) async {
    final concert = _store.byId(concertId);
    if (concert == null) return;
    final saved = await _persistPhoto(sourcePath);
    await _store.put(concert.copyWith(photoPath: saved));
    final old = concert.photoPath;
    if (old != null && old != saved) await _removePhoto(old);
  }

  /// 공연에서 사진을 뺀다. 되돌릴 수 있게 파일은 남겨 두고 뺀 사진 경로를 돌려준다.
  Future<String?> detachPhoto(String concertId) async {
    final concert = _store.byId(concertId);
    final old = concert?.photoPath;
    if (concert == null || old == null) return null;
    await _store.put(concert.withoutPhoto());
    return old;
  }

  /// [detachPhoto]로 뺀 사진을 되돌린다
  Future<void> reattachPhoto(String concertId, String path) async {
    final concert = _store.byId(concertId);
    if (concert == null) return;
    await _store.put(concert.copyWith(photoPath: path));
  }

  /// 되돌리지 않은 사진 파일을 지운다(되돌리기 알림이 닫힌 뒤)
  Future<void> discardPhoto(String path) => _removePhoto(path);

  Future<void> delete(String concertId) async {
    final photo = _store.byId(concertId)?.photoPath;
    await _store.delete(concertId);
    if (photo != null) await _removePhoto(photo);
  }

  /// 곡 제목 목록(한 줄에 한 곡)을 공연 곡으로 바꾼다. 빈 줄·앞 번호는 버린다.
  static List<ConcertSong> songsFromLines(String text) {
    final numbering = RegExp(r'^\s*\d+[\.\)]\s*');
    return [
      for (final line in text.split('\n'))
        if (line.replaceFirst(numbering, '').trim().isNotEmpty)
          ConcertSong(
            id: const Uuid().v4(),
            title: line.replaceFirst(numbering, '').trim(),
          ),
    ];
  }

  /// 연결 안 된 곡 중 [index](방금 넣은 앨범)에 같은 제목이 있는 곡을 연결하고, 연결한 곡 수를 돌려준다.
  /// 이미 연결된 곡은 건드리지 않는다(사용자가 고른 연결 유지).
  Future<int> linkUnlinked(String concertId, SongIndex index) async {
    final concert = byId(concertId);
    if (concert == null) return 0;
    final songs = suggestLinks(concert.songs, index);
    var linked = 0;
    for (var i = 0; i < songs.length; i++) {
      if (concert.songs[i].link == null && songs[i].link != null) linked++;
    }
    if (linked > 0) await update(concert.copyWith(songs: songs));
    return linked;
  }

  /// 곡 맞추기 첫 제안: 제목 키가 같은 내 곡이 있으면 미리 연결한다
  static List<ConcertSong> suggestLinks(
    List<ConcertSong> songs,
    SongIndex index,
  ) => [
    for (final s in songs)
      if (s.link != null)
        s
      else
        s.withLink(
          index.tracksFor(s.title).map((hit) {
            return SongLink(
              albumId: hit.album.id,
              trackId: hit.track.id,
              trackTitle: hit.track.title,
            );
          }).firstOrNull,
        ),
  ];
}
