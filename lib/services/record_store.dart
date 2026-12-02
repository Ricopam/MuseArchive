import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'backup/backup_section.dart';

/// id로 찾는 단순 기록 목록을 Hive 박스 하나에 저장한다.
///
/// 폴더·같은 앨범 묶음·공연·공연 그룹이 이 저장소를 타입만 바꿔 쓴다.
/// 앨범 기록(albumBox)과 분리돼 있어 앨범 저장 형식에 영향을 주지 않는다.
class RecordStore<T> implements BackupSection {
  RecordStore({
    required this.boxName,
    required this.backupFileName,
    required this.fromMap,
    required this.toMap,
    required this.idOf,
    this.backupImageKey,
    this.backupImageFolder,
  });

  final String boxName;
  final T Function(Map<String, dynamic> map) fromMap;
  final Map<String, dynamic> Function(T record) toMap;
  final String Function(T record) idOf;

  @override
  final String backupFileName;
  @override
  final String? backupImageKey;
  @override
  final String? backupImageFolder;

  Future<void> open() async {
    if (!Hive.isBoxOpen(boxName)) await Hive.openBox(boxName);
  }

  Box get _box => Hive.box(boxName);

  // listenable()은 호출마다 새 구독을 만들므로 한 번만 만든다.
  late final ValueListenable _listenable = _box.listenable();
  ValueListenable get listenable => _listenable;

  /// 저장된 항목 전체. 해석할 수 없는 항목은 건너뛰고 로그만 남긴다.
  List<T> all() {
    final records = <T>[];
    for (final raw in _box.values) {
      final record = _tryParse(raw);
      if (record != null) records.add(record);
    }
    return records;
  }

  T? byId(String id) {
    final raw = _box.get(id);
    return raw == null ? null : _tryParse(raw);
  }

  Future<void> put(T record) => _box.put(idOf(record), toMap(record));

  Future<void> putAll(Iterable<T> records) =>
      _box.putAll({for (final r in records) idOf(r): toMap(r)});

  Future<void> delete(String id) => _box.delete(id);

  /// 여러 기록을 한 번에 지운다(중간 상태가 화면에 보이지 않게)
  Future<void> deleteAll(Iterable<String> ids) => _box.deleteAll(ids);

  @override
  List<Map<String, dynamic>> exportRecords() => [
    // 형식이 깨진 기록 하나 때문에 백업 전체가 실패하지 않게 건너뛴다
    for (final raw in _box.values)
      if (raw is Map) _toStringMap(raw),
  ];

  @override
  Future<int> replaceRecords(List<Map<String, dynamic>> records) async {
    final valid = <T>[];
    for (final map in records) {
      final record = _tryParse(map);
      if (record != null) valid.add(record);
    }
    await _box.clear();
    await putAll(valid);
    return records.length - valid.length;
  }

  T? _tryParse(dynamic raw) {
    try {
      return fromMap(_toStringMap(raw));
    } catch (e) {
      debugPrint('[$boxName] 기록 해석 실패, 건너뜀: $e');
      return null;
    }
  }

  /// Hive가 돌려주는 `Map<dynamic, dynamic>`을 JSON 형태로 바꾼다.
  static Map<String, dynamic> _toStringMap(dynamic raw) {
    if (raw is! Map) throw FormatException('기록이 Map이 아님: $raw');
    return raw.map((key, value) => MapEntry(key.toString(), _plain(value)));
  }

  static dynamic _plain(dynamic value) {
    if (value is Map) return _toStringMap(value);
    if (value is List) return value.map(_plain).toList();
    return value;
  }
}
