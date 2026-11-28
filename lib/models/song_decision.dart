/// 사용자가 확인한 '같은 곡' 결정(PRD 4.10). 자동 판정보다 우선한다.
enum SongDecisionKind {
  /// 두 곡을 같은 곡으로 묶음(제안 승인)
  merge,

  /// 묶여 있던 곡 [SongDecision.b]를 따로 봄
  split,

  /// 제안된 두 곡이 다른 곡임(다시 제안하지 않음)
  different,
}

/// 결정이 가리키는 곡: 앨범 id + 트랙 id(트랙 순서를 바꿔도 같은 곡을 가리킨다)
class SongRef {
  const SongRef({required this.albumId, required this.trackId});

  final String albumId;
  final String trackId;

  Map<String, dynamic> toMap() => {'albumId': albumId, 'trackId': trackId};

  static SongRef? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final albumId = raw['albumId'];
    final trackId = raw['trackId'];
    if (albumId is! String || trackId is! String) return null;
    return SongRef(albumId: albumId, trackId: trackId);
  }

  @override
  bool operator ==(Object other) =>
      other is SongRef && other.albumId == albumId && other.trackId == trackId;

  @override
  int get hashCode => Object.hash(albumId, trackId);
}

class SongDecision {
  const SongDecision({
    required this.id,
    required this.kind,
    required this.a,
    required this.b,
    required this.createdAt,
  });

  final String id;
  final SongDecisionKind kind;
  final SongRef a;
  final SongRef b;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'id': id,
    'kind': kind.name,
    'a': a.toMap(),
    'b': b.toMap(),
    'createdAt': createdAt.toIso8601String(),
  };

  /// 백업·저장소 경계 검사: 형식이 맞지 않으면 FormatException(저장소가 그 항목만 건너뛴다)
  factory SongDecision.fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final kind = SongDecisionKind.values
        .where((k) => k.name == map['kind'])
        .firstOrNull;
    final a = SongRef.fromMap(map['a']);
    final b = SongRef.fromMap(map['b']);
    final createdAt = DateTime.tryParse('${map['createdAt']}');
    if (id is! String || kind == null || a == null || b == null) {
      throw const FormatException('같은 곡 결정 형식이 아님(id·종류·두 곡 필요)');
    }
    return SongDecision(
      id: id,
      kind: kind,
      a: a,
      b: b,
      createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
