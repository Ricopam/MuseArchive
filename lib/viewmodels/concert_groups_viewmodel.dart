import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/concert.dart';
import '../services/record_store.dart';

/// 사용자가 직접 만든 공연 묶음(한 공연은 여러 그룹에 들어갈 수 있다, 한 단계만)
class ConcertGroup {
  const ConcertGroup({
    required this.id,
    required this.name,
    required this.concertIds,
    required this.createdAt,
  });

  final String id;
  final String name;

  /// 넣은 순서대로의 공연 id
  final List<String> concertIds;
  final DateTime createdAt;

  ConcertGroup copyWith({String? name, List<String>? concertIds}) =>
      ConcertGroup(
        id: id,
        name: name ?? this.name,
        concertIds: concertIds ?? this.concertIds,
        createdAt: createdAt,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'concertIds': concertIds,
    'createdAt': createdAt.toIso8601String(),
  };

  /// 경계 검사: id·이름이 없으면 예외로 건너뛴다
  factory ConcertGroup.fromMap(Map<String, dynamic> map) {
    final id = map['id'], name = map['name'];
    if (id is! String || id.isEmpty || name is! String) {
      throw const FormatException('그룹 id·이름이 없음');
    }
    final ids = map['concertIds'];
    return ConcertGroup(
      id: id,
      name: name,
      concertIds: ids is List
          ? ids.map((e) => e.toString()).toSet().toList()
          : const [],
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// 공연 그룹 저장소(Hive 'concertGroupBox', 백업 'concert_groups.json')
RecordStore<ConcertGroup> createConcertGroupStore() =>
    RecordStore<ConcertGroup>(
      boxName: 'concertGroupBox',
      backupFileName: 'concert_groups.json',
      fromMap: ConcertGroup.fromMap,
      toMap: (g) => g.toMap(),
      idOf: (g) => g.id,
    );

/// 공연 그룹 만들기·이름 바꾸기·삭제·공연 넣고 빼기.
/// 그룹을 지워도 공연은 남고, 지운 공연은 그룹 화면에서 빠진다(PRD 4.9).
class ConcertGroupsViewModel extends ChangeNotifier {
  ConcertGroupsViewModel(this._store) {
    _store.listenable.addListener(notifyListeners);
  }

  final RecordStore<ConcertGroup> _store;

  @override
  void dispose() {
    _store.listenable.removeListener(notifyListeners);
    super.dispose();
  }

  List<ConcertGroup> get groups =>
      _store.all()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  ConcertGroup? byId(String id) => _store.byId(id);

  /// 그룹에 든 공연 중 지금 남아 있는 것(넣은 순서)
  static List<Concert> concertsOf(ConcertGroup group, List<Concert> all) {
    final byId = {for (final c in all) c.id: c};
    return [
      for (final id in group.concertIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// 이름 검사. 문제가 없으면 null, 있으면 같은 칸에 보일 안내 문구.
  String? validateName(String raw, {String? exceptId}) {
    final name = raw.trim();
    if (name.isEmpty) return '그룹 이름을 적어 주세요';
    final duplicated = groups.any(
      (g) => g.id != exceptId && g.name.trim() == name,
    );
    return duplicated ? '같은 이름의 그룹이 있어요' : null;
  }

  Future<ConcertGroup> create(String name, Iterable<String> concertIds) async {
    final error = validateName(name);
    if (error != null) throw ArgumentError(error);
    final group = ConcertGroup(
      id: const Uuid().v4(),
      name: name.trim(),
      concertIds: concertIds.toSet().toList(),
      createdAt: DateTime.now(),
    );
    await _store.put(group);
    return group;
  }

  Future<void> rename(String groupId, String name) async {
    final group = _store.byId(groupId);
    if (group == null) return;
    final error = validateName(name, exceptId: groupId);
    if (error != null) throw ArgumentError(error);
    await _store.put(group.copyWith(name: name.trim()));
  }

  Future<void> delete(String groupId) => _store.delete(groupId);

  /// 그룹의 공연 목록을 통째로 바꾼다(여러 공연을 골라 한 번에 넣고 빼기)
  Future<void> setConcerts(String groupId, Iterable<String> concertIds) async {
    final group = _store.byId(groupId);
    if (group == null) return;
    // 이미 있던 공연의 순서는 지키고 새로 고른 공연은 뒤에 붙인다
    final chosen = concertIds.toSet();
    final kept = group.concertIds.where(chosen.contains);
    final added = chosen.where((id) => !group.concertIds.contains(id));
    await _store.put(group.copyWith(concertIds: [...kept, ...added]));
  }

  /// 그룹 안에서 새로 기록한 공연을 그 그룹에 넣는다(이미 있으면 그대로)
  Future<void> addConcert(String groupId, String concertId) async {
    final group = _store.byId(groupId);
    if (group == null || group.concertIds.contains(concertId)) return;
    await _store.put(
      group.copyWith(concertIds: [...group.concertIds, concertId]),
    );
  }

  Future<void> toggleConcert(String groupId, String concertId) async {
    final group = _store.byId(groupId);
    if (group == null) return;
    final ids = group.concertIds.contains(concertId)
        ? group.concertIds.where((id) => id != concertId).toList()
        : [...group.concertIds, concertId];
    await _store.put(group.copyWith(concertIds: ids));
  }
}
