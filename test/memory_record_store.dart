import 'package:flutter/foundation.dart';

import 'package:my_album_app/services/record_store.dart';

/// Hive 없이 쓰는 RecordStore(위젯 테스트용, 메모리 보관)
class MemoryRecordStore<T> extends RecordStore<T> {
  MemoryRecordStore({
    required super.fromMap,
    required super.toMap,
    required super.idOf,
    super.backupFileName = 'memory.json',
  }) : super(boxName: 'memory');

  final Map<String, Map<String, dynamic>> _data = {};
  final ValueNotifier<int> _changes = ValueNotifier(0);

  @override
  ValueListenable get listenable => _changes;

  @override
  Future<void> open() async {}

  @override
  List<T> all() => _data.values.map(fromMap).toList();

  @override
  T? byId(String id) => _data[id] == null ? null : fromMap(_data[id]!);

  @override
  Future<void> put(T record) async {
    _data[idOf(record)] = toMap(record);
    _changes.value++;
  }

  @override
  Future<void> putAll(Iterable<T> records) async {
    for (final r in records) {
      _data[idOf(r)] = toMap(r);
    }
    _changes.value++;
  }

  @override
  Future<void> delete(String id) async {
    _data.remove(id);
    _changes.value++;
  }

  @override
  Future<void> deleteAll(Iterable<String> ids) async {
    ids.forEach(_data.remove);
    _changes.value++;
  }

  @override
  List<Map<String, dynamic>> exportRecords() => _data.values.toList();

  @override
  Future<int> replaceRecords(List<Map<String, dynamic>> records) async {
    _data
      ..clear()
      ..addAll({for (final r in records) r['id'] as String: r});
    _changes.value++;
    return 0;
  }
}
