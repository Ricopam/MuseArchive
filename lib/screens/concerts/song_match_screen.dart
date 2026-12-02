import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/album.dart';
import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/app_sheet.dart';

/// 곡 맞추기: 불러온 곡과 내 앨범 곡의 연결을 확인·수정한다.
/// 앱 제안은 미리 체크되고, 사용자가 확인한 연결만 저장된다(PRD 4.4).
/// 결과(연결 반영된 곡 목록)를 돌려준다. 닫으면 null.
class SongMatchScreen extends StatefulWidget {
  const SongMatchScreen({super.key, required this.songs, this.saveLabel});

  final List<ConcertSong> songs;
  final String? saveLabel;

  @override
  State<SongMatchScreen> createState() => _SongMatchScreenState();
}

class _SongMatchScreenState extends State<SongMatchScreen> {
  late final List<ConcertSong> _songs = [...widget.songs];

  /// 연결 후보가 있었지만 사용자가 체크를 푼 곡(다시 체크하면 되살린다)
  final Map<String, SongLink> _unchecked = {};

  int get _linkedCount => _songs.where((s) => s.link != null).length;

  void _toggle(int i) {
    HapticService.selection();
    final song = _songs[i];
    setState(() {
      if (song.link != null) {
        _unchecked[song.id] = song.link!;
        _songs[i] = song.withLink(null);
      } else if (_unchecked[song.id] != null) {
        _songs[i] = song.withLink(_unchecked.remove(song.id));
      }
    });
  }

  void _clearAll() {
    HapticService.selection();
    setState(() {
      for (var i = 0; i < _songs.length; i++) {
        final link = _songs[i].link;
        if (link == null) continue;
        _unchecked[_songs[i].id] = link;
        _songs[i] = _songs[i].withLink(null);
      }
    });
  }

  Future<void> _change(int i) async {
    final picked = await showAppSheet<SongLink>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TrackPickerSheet(initialQuery: _songs[i].title),
    );
    if (picked == null) return;
    setState(() {
      _unchecked.remove(_songs[i].id);
      _songs[i] = _songs[i].withLink(picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final albums = {
      for (final a in context.watch<HomeViewModel>().allAlbums) a.id: a,
    };

    return Scaffold(
      appBar: AppBar(title: Text('곡 맞추기 · ${_songs.length}곡')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '내 곡과 연결 $_linkedCount곡',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                key: const ValueKey('match-clear-all'),
                onPressed: _linkedCount == 0 ? null : _clearAll,
                child: const Text('모두 해제'),
              ),
            ],
          ),
          Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(AppRadius.medium),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _songs.length; i++) ...[
                  if (i > 0) const Divider(height: 0.5, indent: 16),
                  _MatchRow(
                    song: _songs[i],
                    album: albums[_songs[i].link?.albumId],
                    canRecheck: _unchecked.containsKey(_songs[i].id),
                    onToggle: () => _toggle(i),
                    onChange: () => _change(i),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.pageX),
        child: FilledButton(
          key: const ValueKey('match-save'),
          onPressed: () => Navigator.pop(context, _songs),
          child: Text(
            widget.saveLabel ??
                (_linkedCount == 0 ? '연결 없이 저장' : '$_linkedCount곡 연결하고 저장'),
          ),
        ),
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.song,
    required this.album,
    required this.canRecheck,
    required this.onToggle,
    required this.onChange,
  });

  final ConcertSong song;
  final Album? album;
  final bool canRecheck;
  final VoidCallback onToggle;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final link = song.link;
    final linked = link != null;
    return ListTile(
      key: ValueKey('match-${song.title}'),
      title: Text(
        linked && link.trackTitle != song.title
            ? '${song.title} → ${link.trackTitle}'
            : song.title,
      ),
      subtitle: Text(
        linked ? (album?.title ?? '연결한 앨범') : '연결 안 함 · 바꾸기로 내 곡을 고를 수 있어요',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(onPressed: onChange, child: const Text('바꾸기')),
          IconButton(
            tooltip: '${song.title} 선택',
            onPressed: linked || canRecheck ? onToggle : null,
            icon: Icon(
              linked
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.circle,
              color: linked ? t.brand : t.lineStrong,
            ),
          ),
        ],
      ),
    );
  }
}

/// 내 앨범의 곡 중에서 고르기(제목·앨범으로 찾기)
class _TrackPickerSheet extends StatefulWidget {
  const _TrackPickerSheet({required this.initialQuery});
  final String initialQuery;

  @override
  State<_TrackPickerSheet> createState() => _TrackPickerSheetState();
}

class _TrackPickerSheetState extends State<_TrackPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = _query.toLowerCase();
    final rows = [
      for (final album in context.watch<HomeViewModel>().allAlbums)
        for (final track in album.tracks.where((t) => !t.isHeader))
          if (q.isEmpty ||
              track.title.toLowerCase().contains(q) ||
              (track.titleKr?.toLowerCase().contains(q) ?? false) ||
              album.title.toLowerCase().contains(q))
            (album: album, track: track),
    ].take(200).toList();

    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼·마지막 줄이 깔리지 않게 한다
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '"${widget.initialQuery}"과 같은 내 곡 고르기',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: CupertinoSearchTextField(
                placeholder: '곡·앨범 이름으로 찾기',
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        '찾는 곡이 없어요',
                        style: TextStyle(color: t.text2),
                      ),
                    )
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(rows[i].track.title),
                        subtitle: Text(
                          '${rows[i].album.title} · ${rows[i].album.isWishlist ? '위시리스트' : '보관함'}',
                        ),
                        onTap: () => Navigator.pop(
                          context,
                          SongLink(
                            albumId: rows[i].album.id,
                            trackId: rows[i].track.id,
                            trackTitle: rows[i].track.title,
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
