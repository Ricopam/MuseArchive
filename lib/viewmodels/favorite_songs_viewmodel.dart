import 'package:flutter/foundation.dart';

import '../domain/song_identity.dart';
import '../models/favorite_song.dart';
import '../models/song_decision.dart';
import '../services/record_store.dart';

/// 즐겨찾은 곡 저장소(Hive 'favoriteSongBox', 백업 'favorite_songs.json').
/// 구버전 백업에는 파일이 없어 즐겨찾기 없이 복원된다.
RecordStore<FavoriteSong> createFavoriteSongStore() =>
    RecordStore<FavoriteSong>(
      boxName: 'favoriteSongBox',
      backupFileName: 'favorite_songs.json',
      fromMap: FavoriteSong.fromMap,
      toMap: (f) => f.toMap(),
      idOf: (f) => f.id,
    );

/// 곡 즐겨찾기(시안 songs--favorites).
/// 묶음의 곡을 모두 기록해 두므로, 앨범 하나를 지우거나 같은 곡을 묶고 나눠도 즐겨찾기가 남는다.
class FavoriteSongsViewModel extends ChangeNotifier {
  FavoriteSongsViewModel(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _store.listenable.addListener(_onChanged);
    _reload();
  }

  final RecordStore<FavoriteSong> _store;
  final DateTime Function() _now;
  Set<SongRef> _refs = const {};

  void _reload() => _refs = {for (final f in _store.all()) f.ref};

  void _onChanged() {
    _reload();
    notifyListeners();
  }

  @override
  void dispose() {
    _store.listenable.removeListener(_onChanged);
    super.dispose();
  }

  bool get isEmpty => _refs.isEmpty;

  /// 즐겨찾기가 바뀔 때마다 달라지는 값(화면의 계산 결과를 다시 쓸지 판단)
  Object get version => _refs;

  /// 이 곡 묶음에 즐겨찾은 곡이 하나라도 있으면 즐겨찾기다
  bool isFavorite(SongGroup group) =>
      _refs.isNotEmpty && group.entries.any((e) => _refs.contains(e.ref));

  /// 묶음의 곡을 모두 기록한다(이미 있는 곡은 그대로 둔다)
  Future<void> add(SongGroup group) {
    final at = _now();
    return _store.putAll([
      for (final e in group.entries)
        if (!_refs.contains(e.ref)) FavoriteSong(ref: e.ref, createdAt: at),
    ]);
  }

  /// 묶음의 곡 기록을 모두 지우고, 되돌리기용으로 지운 기록을 돌려준다
  Future<List<FavoriteSong>> remove(SongGroup group) =>
      _removeWhere(group.contains);

  /// 곡 하나를 묶음에서 따로 볼 때: 떨어져 나간 곡까지 즐겨찾기로 남지 않게 그 곡 기록만 지운다
  Future<List<FavoriteSong>> forget(SongRef ref) =>
      _removeWhere((r) => r == ref);

  Future<List<FavoriteSong>> _removeWhere(bool Function(SongRef) test) async {
    final removed = [
      for (final f in _store.all())
        if (test(f.ref)) f,
    ];
    // 한 번에 지워, 지우는 도중 별을 다시 눌러도 반쯤 지운 상태가 보이지 않게 한다
    await _store.deleteAll([for (final f in removed) f.id]);
    return removed;
  }

  /// [remove]로 지운 기록을 되살린다
  Future<void> restore(List<FavoriteSong> removed) => _store.putAll(removed);
}
