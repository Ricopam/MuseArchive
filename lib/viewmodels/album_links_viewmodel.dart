import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/album.dart';
import '../services/record_store.dart';

/// 같은 앨범으로 묶은 판들(사용자가 승인한 것만 저장)
class AlbumLink {
  const AlbumLink({
    required this.id,
    required this.albumIds,
    required this.createdAt,
  });

  final String id;
  final List<String> albumIds;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'albumIds': albumIds,
    'createdAt': createdAt.toIso8601String(),
  };

  /// 경계 검사: id와 앨범 두 장 이상이 있어야 묶음이다
  factory AlbumLink.fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final ids = map['albumIds'];
    if (id is! String || ids is! List || ids.toSet().length < 2) {
      throw const FormatException('묶음 id 또는 앨범 2장 이상이 없음');
    }
    return AlbumLink(
      id: id,
      albumIds: ids.map((e) => e.toString()).toSet().toList(),
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// 같은 앨범 묶음 저장소(Hive 'albumLinkBox', 백업 'album_links.json')
RecordStore<AlbumLink> createAlbumLinkStore() => RecordStore<AlbumLink>(
  boxName: 'albumLinkBox',
  backupFileName: 'album_links.json',
  fromMap: AlbumLink.fromMap,
  toMap: (l) => l.toMap(),
  idOf: (l) => l.id,
);

/// 같은 앨범 묶기·풀기. 앨범이 지워져도 묶음은 남고, 남은 판이 두 장 미만이면
/// 화면에서는 묶이지 않은 것으로 본다(삭제 실행 취소 시 그대로 되살아난다).
class AlbumLinksViewModel extends ChangeNotifier {
  AlbumLinksViewModel(this._store) {
    _store.listenable.addListener(_onChanged);
    _rebuildIndex();
  }

  final RecordStore<AlbumLink> _store;
  Map<String, String> _linkIdByAlbum = const {};

  void _onChanged() {
    _rebuildIndex();
    notifyListeners();
  }

  // 카드마다 묻는 일이 잦아 앨범 id → 묶음 id 색인을 한 번만 만든다(O(1) 조회)
  void _rebuildIndex() {
    _linkIdByAlbum = {
      for (final link in _store.all())
        for (final albumId in link.albumIds) albumId: link.id,
    };
  }

  @override
  void dispose() {
    _store.listenable.removeListener(_onChanged);
    super.dispose();
  }

  String? linkIdOf(String albumId) => _linkIdByAlbum[albumId];

  /// 묶음이 바뀔 때마다 달라지는 값(화면의 계산 결과를 다시 쓸지 판단)
  Object get version => _linkIdByAlbum;

  /// 이 앨범과 묶인 판 중 지금 있는 것(자기 포함, [albums] 순서). 묶음이 없으면 자기만.
  List<Album> membersOf(Album album, List<Album> albums) {
    final linkId = linkIdOf(album.id);
    if (linkId == null) return [album];
    final members = albums.where((a) => linkIdOf(a.id) == linkId).toList();
    return members.length < 2 ? [album] : members;
  }

  /// 고른 판들을 한 묶음으로. 이미 다른 묶음에 든 판이 있으면 그 묶음과 합친다.
  Future<void> link(Iterable<String> albumIds) async {
    final ids = albumIds.toSet();
    final existing = {
      for (final id in ids)
        if (linkIdOf(id) != null) linkIdOf(id)!,
    };
    for (final linkId in existing) {
      ids.addAll(_store.byId(linkId)?.albumIds ?? const []);
    }
    if (ids.length < 2) return;
    for (final linkId in existing.skip(1)) {
      await _store.delete(linkId);
    }
    await _store.put(
      AlbumLink(
        id: existing.firstOrNull ?? const Uuid().v4(),
        albumIds: ids.toList(),
        createdAt: DateTime.now(),
      ),
    );
  }

  /// 이 앨범이 든 묶음을 푼다(판들은 그대로 남는다)
  Future<void> unlink(String albumId) async {
    final linkId = linkIdOf(albumId);
    if (linkId != null) await _store.delete(linkId);
  }
}
