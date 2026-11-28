import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/song_decision.dart';
import '../services/record_store.dart';

/// 같은 곡 결정 저장소(Hive 'songDecisionBox', 백업 'song_decisions.json').
/// 구버전 백업에는 파일이 없어 빈 목록으로 복원되고, 그때는 자동 판정만 쓴다.
RecordStore<SongDecision> createSongDecisionStore() =>
    RecordStore<SongDecision>(
      boxName: 'songDecisionBox',
      backupFileName: 'song_decisions.json',
      fromMap: SongDecision.fromMap,
      toMap: (d) => d.toMap(),
      idOf: (d) => d.id,
    );

/// 사용자가 확인한 묶기·따로 보기·다른 곡 결정(PRD 4.10).
/// 앨범이 지워져도 결정은 남고(삭제 실행 취소 시 그대로 되살아난다), 판정에서 무시된다.
class SongDecisionsViewModel extends ChangeNotifier {
  SongDecisionsViewModel(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _store.listenable.addListener(_onChanged);
    _decisions = _store.all();
  }

  final RecordStore<SongDecision> _store;
  final DateTime Function() _now;
  List<SongDecision> _decisions = const [];

  /// 저장된 결정 전체(판정 함수에 그대로 넘긴다)
  List<SongDecision> get decisions => _decisions;

  void _onChanged() {
    _decisions = _store.all();
    notifyListeners();
  }

  @override
  void dispose() {
    _store.listenable.removeListener(_onChanged);
    super.dispose();
  }

  /// 결정을 저장하고 그 결정을 돌려준다(바로 되돌리기에 쓴다)
  Future<SongDecision> decide(
    SongDecisionKind kind,
    SongRef a,
    SongRef b,
  ) async {
    final decision = SongDecision(
      id: const Uuid().v4(),
      kind: kind,
      a: a,
      b: b,
      createdAt: _now(),
    );
    await _store.put(decision);
    return decision;
  }

  /// 방금 한 결정을 되돌린다(결정 전 판정으로 돌아간다)
  Future<void> undo(SongDecision decision) => _store.delete(decision.id);
}
