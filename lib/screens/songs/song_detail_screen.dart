import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/song_identity.dart';
import '../../models/concert.dart';
import '../../models/song_decision.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../services/i_album_repository.dart';
import '../../viewmodels/album_links_viewmodel.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/favorite_songs_viewmodel.dart';
import '../../viewmodels/song_decisions_viewmodel.dart';
import '../../viewmodels/songs_viewmodel.dart';
import '../../widgets/album/album_grid.dart';
import '../../widgets/animation_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../artists/artist_detail_screen.dart';
import '../concerts/concert_detail_screen.dart';
import '../detail_screen.dart';
import 'all_songs_screen.dart' show songCountLine;
import 'song_favorite.dart';
import 'song_sheets.dart';
import '../../widgets/app_sheet.dart';

/// 모든 곡 밖(아티스트 페이지 등)에서 곡 상세를 연다: 곡 묶음을 새로 불러와 [lead]를 따라간다
Future<void> openSongDetail(
  BuildContext context, {
  required IAlbumRepository repository,
  required SongGroup group,
}) {
  return Navigator.push(
    context,
    AnimatedPageRoute(
      page: ChangeNotifierProvider(
        create: (context) => SongsViewModel(
          repository,
          context.read<SongDecisionsViewModel>(),
          context.read<AlbumLinksViewModel>(),
          concerts: context.read<ConcertsViewModel>(),
          favorites: context.read<FavoriteSongsViewModel?>(),
        )..load(),
        child: SongDetailScreen(
          lead: group.lead,
          members: [for (final e in group.entries) e.ref],
        ),
      ),
    ),
  );
}

/// 곡 상세(시안 song-detail): 버전별 수록 앨범과 공연에서 부른 기록.
/// 결정(따로 보기·묶기) 뒤에도 [lead] 곡이 들어 있는 묶음을 따라간다.
class SongDetailScreen extends StatelessWidget {
  const SongDetailScreen({
    super.key,
    required this.lead,
    this.members = const [],
  });

  final SongEntry lead;

  /// 처음 열 때 같은 묶음이던 곡들(대표 곡의 앨범을 지워도 남은 곡으로 따라간다)
  final List<SongRef> members;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SongsViewModel>();
    if (vm.isLoading) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CupertinoActivityIndicator()),
      );
    }
    final group = vm.groupContainingAny([lead.ref, ...members]);
    if (group == null) {
      // 앨범이 지워져 곡이 사라졌다
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('이 곡이 담긴 앨범이 없어요')),
      );
    }
    final concerts = _concertsWith(
      group,
      context.watch<ConcertsViewModel>().concerts,
    );
    final byVersion = <String, List<SongEntry>>{};
    for (final v in group.versions) {
      byVersion[v] = [];
    }
    for (final e in group.entries) {
      byVersion[e.version]!.add(e);
    }
    final artist = group.lead.album.artist;
    return LargeTitleScaffold(
      title: group.title,
      lead: [
        artist,
        songCountLine(group),
        if (group.versions.length > 1) '버전 ${group.versions.length}',
      ].join(' · '),
      actions: [
        if (context.watch<FavoriteSongsViewModel?>() case final favorites?)
          IconButton(
            key: const ValueKey('song-favorite'),
            // 위시리스트 별처럼 상태에 따라 할 일을 이름으로 알린다
            tooltip: favorites.isFavorite(group) ? '즐겨찾기에서 빼기' : '즐겨찾기에 넣기',
            isSelected: favorites.isFavorite(group),
            icon: const Icon(CupertinoIcons.star),
            selectedIcon: Icon(
              CupertinoIcons.star_fill,
              color: context.tokens.brand,
            ),
            onPressed: () => toggleFavoriteSong(context, group),
          ),
        if (group.entries.length > 1)
          IconButton(
            tooltip: '곡 메뉴',
            icon: const Icon(CupertinoIcons.ellipsis_vertical),
            onPressed: () => _openMenu(context, group),
          ),
      ],
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => Navigator.push(
              context,
              AnimatedPageRoute(page: ArtistDetailScreen(artistName: artist)),
            ),
            child: Text('$artist 아티스트 페이지'),
          ),
        ),
        for (final MapEntry(key: version, value: entries) in byVersion.entries)
          SectionBlock(
            title:
                '$version · 앨범 ${{for (final e in entries) e.album.id}.length}장',
            inCard: true,
            child: Column(
              children: [
                for (final e in entries)
                  AlbumRow(
                    album: e.album,
                    onTap: () => _openAlbum(context, e),
                    // 길게 누르면 이 앨범의 곡을 따로 본다(묶음에 두 곡 이상일 때)
                    onLongPress: group.entries.length > 1 && e != group.lead
                        ? () => showSplitSheet(context, group, e)
                        : null,
                  ),
              ],
            ),
          ),
        if (concerts.isNotEmpty)
          SectionBlock(
            title: '공연에서 부른 기록',
            inCard: true,
            child: Column(
              children: [
                for (final c in concerts)
                  ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      [c.date, c.venue].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    trailing: Icon(
                      CupertinoIcons.chevron_right,
                      size: 18,
                      color: context.tokens.text2,
                    ),
                    onTap: () => Navigator.push(
                      context,
                      AnimatedPageRoute(
                        page: ConcertDetailScreen(concertId: c.id),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// 이 곡을 부른 공연: 공연 곡이 이 묶음의 곡에 연결돼 있거나 연결 제목이 같은 곡
  List<Concert> _concertsWith(SongGroup group, List<Concert> concerts) {
    final trackIds = {for (final e in group.entries) e.track.id};
    final keys = {for (final e in group.entries) e.key};
    return [
      for (final c in concerts)
        if (c.songs.any((s) {
          final link = s.link;
          if (link == null) return false;
          return trackIds.contains(link.trackId) ||
              keys.contains(songKey(link.trackTitle));
        }))
          c,
    ];
  }

  Future<void> _openAlbum(BuildContext context, SongEntry entry) async {
    HapticService.lightTap();
    final vm = context.read<SongsViewModel>();
    final changed = await Navigator.push(
      context,
      AnimatedPageRoute(page: DetailScreen(album: entry.album)),
    );
    if (changed == true) await vm.load();
  }

  void _openMenu(BuildContext context, SongGroup group) {
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListTile(
          leading: const Icon(CupertinoIcons.arrow_branch),
          title: const Text('이 곡 따로 보기'),
          subtitle: const Text('잘못 묶인 앨범의 곡을 나눠요'),
          onTap: () {
            Navigator.pop(sheet);
            showSplitSheet(context, group, group.entries.last);
          },
        ),
      ),
    );
  }
}
