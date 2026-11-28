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
  ConcertsViewModel(this._store, {PersistPhoto? persistPhoto})
    : _persistPhoto = persistPhoto ?? _copyIntoAppFolder {
    _store.listenable.addListener(notifyListeners);
  }

  final RecordStore<Concert> _store;
  final PersistPhoto _persistPhoto;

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
  }

  Future<void> delete(String concertId) => _store.delete(concertId);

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
