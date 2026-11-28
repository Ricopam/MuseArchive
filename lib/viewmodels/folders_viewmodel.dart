import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/album.dart';
import '../models/user_folder.dart';
import '../services/record_store.dart';

/// 사용자 폴더 저장소(Hive 'folderBox', 백업 'folders.json')
RecordStore<UserFolder> createFolderStore() => RecordStore<UserFolder>(
  boxName: 'folderBox',
  backupFileName: 'folders.json',
  fromMap: UserFolder.fromMap,
  toMap: (f) => f.toMap(),
  idOf: (f) => f.id,
);

/// 사용자 폴더 목록과 만들기·이름 바꾸기·삭제·앨범 넣고 빼기.
/// 폴더를 지워도 앨범은 지우지 않는다(PRD 4.2).
class FoldersViewModel extends ChangeNotifier {
  FoldersViewModel(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _store.listenable.addListener(notifyListeners);
  }

  final RecordStore<UserFolder> _store;
  final DateTime Function() _now;

  @override
  void dispose() {
    _store.listenable.removeListener(notifyListeners);
    super.dispose();
  }

  /// 만든 순서대로의 폴더
  List<UserFolder> get folders =>
      _store.all()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  UserFolder? byId(String id) => _store.byId(id);

  /// 폴더에 든 앨범 중 지금 남아 있는 것만(넣은 순서)
  static List<Album> albumsOf(UserFolder folder, List<Album> allAlbums) {
    final byId = {for (final a in allAlbums) a.id: a};
    return [
      for (final id in folder.albumIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// 이름 검사. 문제가 없으면 null, 있으면 같은 칸에 보일 안내 문구.
  String? validateName(String raw, {String? exceptId}) {
    final name = raw.trim();
    if (name.isEmpty) return '폴더 이름을 적어 주세요';
    final duplicated = folders.any(
      (f) => f.id != exceptId && f.name.trim() == name,
    );
    return duplicated ? '같은 이름의 폴더가 있어요' : null;
  }

  Future<UserFolder> create(String name, Iterable<String> albumIds) async {
    final error = validateName(name);
    if (error != null) throw ArgumentError(error);
    final folder = UserFolder(
      id: const Uuid().v4(),
      name: name.trim(),
      albumIds: albumIds.toSet().toList(),
      createdAt: _now(),
    );
    await _store.put(folder);
    return folder;
  }

  Future<void> rename(String folderId, String name) async {
    final folder = _store.byId(folderId);
    if (folder == null) return;
    final error = validateName(name, exceptId: folderId);
    if (error != null) throw ArgumentError(error);
    await _store.put(folder.copyWith(name: name.trim()));
  }

  Future<void> delete(String folderId) => _store.delete(folderId);

  Future<void> addAlbums(String folderId, Iterable<String> albumIds) async {
    final folder = _store.byId(folderId);
    if (folder == null) return;
    final merged = {...folder.albumIds, ...albumIds}.toList();
    await _store.put(folder.copyWith(albumIds: merged));
  }

  Future<void> removeAlbum(String folderId, String albumId) async {
    final folder = _store.byId(folderId);
    if (folder == null) return;
    await _store.put(
      folder.copyWith(
        albumIds: folder.albumIds.where((id) => id != albumId).toList(),
      ),
    );
  }

  /// 앨범이 이 폴더에 들어 있는지(폴더 고르기 시트의 체크 표시)
  bool contains(String folderId, String albumId) =>
      _store.byId(folderId)?.albumIds.contains(albumId) ?? false;
}
