import '../models/concert.dart';
import 'unlock.dart';

/// 그룹에서 합친 곡 하나
class GroupSong {
  const GroupSong({
    required this.title,
    required this.state,
    required this.concertCount,
    required this.sample,
  });

  /// 처음 나온 공연의 곡 제목(연결돼 있으면 내 곡 제목)
  final String title;

  /// 여러 공연에서 나왔으면 가장 밝은 상태(켜짐 > 반쯤 > 꺼짐)
  final UnlockState state;

  /// 이 곡이 나온 공연 수(2 이상이면 겹친 곡)
  final int concertCount;

  /// 수록 앨범 시트를 열 때 쓰는 대표 곡
  final ConcertSong sample;
}

/// 그룹 합친 진행도: 고유 곡 목록 + 요약 + 겹친 곡 수
class GroupProgress {
  const GroupProgress({required this.songs, required this.overlapCount});

  final List<GroupSong> songs;
  final int overlapCount;
  UnlockSummary get summary => UnlockSummary.of(songs.map((s) => s.state));
}

/// 그룹 안 공연들의 곡을 합치고 같은 곡은 한 번만 센다(PRD 4.9).
///
/// 같은 곡 판단: 곡 맞추기로 연결된 내 곡이 있으면 그 곡 제목, 없으면 불러온 제목을
/// 정규화(songKey)해 비교한다. 순서는 공연 순서 → 곡 순서로 처음 나온 자리.
GroupProgress mergeGroupSongs(List<Concert> concerts, SongIndex index) {
  final order = <String>[];
  final first = <String, ConcertSong>{};
  final best = <String, UnlockState>{};
  final counts = <String, int>{};

  for (final concert in concerts) {
    final seenHere = <String>{};
    for (final song in concert.songs) {
      final title = song.link?.trackTitle ?? song.title;
      final key = songKey(title);
      if (key.isEmpty) continue;
      if (!first.containsKey(key)) {
        order.add(key);
        first[key] = song;
      }
      final state = index.stateFor(song.link?.trackTitle);
      if (best[key] == null || state.index < best[key]!.index) {
        best[key] = state;
      }
      // 한 공연에서 같은 곡을 두 번 불러도 공연 수는 한 번만 센다
      if (seenHere.add(key)) counts[key] = (counts[key] ?? 0) + 1;
    }
  }

  final songs = [
    for (final key in order)
      GroupSong(
        title: first[key]!.link?.trackTitle ?? first[key]!.title,
        state: best[key]!,
        concertCount: counts[key]!,
        sample: first[key]!,
      ),
  ];
  return GroupProgress(
    songs: songs,
    overlapCount: songs.where((s) => s.concertCount > 1).length,
  );
}
