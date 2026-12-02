import 'song_decision.dart';

/// 즐겨찾은 곡 하나의 기록(앨범 id + 트랙 id).
///
/// 즐겨찾기는 '같은 곡 묶음' 단위로 보이지만, 묶음은 앨범 추가·같은 곡 결정으로 바뀌므로
/// 묶음 키가 아니라 그 묶음에 있던 곡들을 기록한다. 지금 묶음에 기록된 곡이 하나라도 있으면 즐겨찾기다.
class FavoriteSong {
  const FavoriteSong({required this.ref, required this.createdAt});

  final SongRef ref;
  final DateTime createdAt;

  /// 같은 곡을 두 번 기록하지 않도록 곡 위치로 id를 만든다
  String get id => idOf(ref);

  static String idOf(SongRef ref) => '${ref.albumId}/${ref.trackId}';

  Map<String, dynamic> toMap() => {
    'ref': ref.toMap(),
    'createdAt': createdAt.toIso8601String(),
  };

  /// 저장소·백업에서 읽는다. 곡 위치를 알 수 없는 기록은 버린다.
  static FavoriteSong fromMap(Map<String, dynamic> map) {
    final ref = SongRef.fromMap(map['ref']);
    if (ref == null) throw const FormatException('즐겨찾기 곡 위치가 없어요');
    return FavoriteSong(
      ref: ref,
      createdAt:
          DateTime.tryParse('${map['createdAt']}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
