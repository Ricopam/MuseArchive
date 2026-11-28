import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/album_match.dart';
import '../../domain/artist_catalog.dart';
import '../../domain/song_identity.dart';
import '../../models/album.dart';
import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_links_viewmodel.dart';
import '../../viewmodels/artist_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/animation_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../add_screen.dart';
import '../concerts/concert_detail_screen.dart';
import '../detail_screen.dart';
import '../songs/all_songs_screen.dart';
import '../songs/song_detail_screen.dart';

// region 많이 가진 곡

/// 많이 가진 곡: 실린 앨범 수 순 5곡(번호) + 'N곡 모두' → 아티스트별 내 곡
class TopSongsBlock extends StatelessWidget {
  const TopSongsBlock({super.key, required this.summary});

  final ArtistSummary summary;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<IAlbumRepository>();
    final top = summary.topSongs();
    return SectionBlock(
      title: '많이 가진 곡',
      inCard: true,
      trailing: TextButton(
        onPressed: () => Navigator.push(
          context,
          AnimatedPageRoute(
            page: AllSongsScreen(
              repository: repository,
              artistName: summary.name,
            ),
          ),
        ),
        child: Text('${summary.songGroups.length}곡 모두'),
      ),
      child: Column(
        children: [
          for (var i = 0; i < top.length; i++)
            _RankedSongRow(
              rank: i + 1,
              group: top[i],
              onTap: () => openSongDetail(
                context,
                repository: repository,
                lead: top[i].lead,
              ),
            ),
        ],
      ),
    );
  }
}

class _RankedSongRow extends StatelessWidget {
  const _RankedSongRow({
    required this.rank,
    required this.group,
    required this.onTap,
  });

  final int rank;
  final SongGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final sub = [
      '앨범 ${group.albumCount}장',
      if (group.versions.length > 1) '버전 ${group.versions.length}',
      if (group.isWishlistOnly) '위시리스트',
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 20,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: t.text2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          CoverStack(
            albums: {
              for (final e in group.entries) e.album.id: e.album,
            }.values.toList(),
            size: 48,
          ),
        ],
      ),
      title: Text(
        group.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: group.isWishlistOnly ? t.text2 : null),
      ),
      subtitle: Text(sub),
      trailing: Icon(CupertinoIcons.chevron_right, size: 18, color: t.text2),
    );
  }
}

// endregion

// region 디스코그래피

enum _DiscFilter { all, albums, singles, wishlist }

/// 디스코그래피: 칩(전체·앨범·싱글·EP·위시리스트)으로 거르고 가로로 넘긴다. 끝에 '앨범 추가' 카드
class DiscographyBlock extends StatefulWidget {
  const DiscographyBlock({
    super.key,
    required this.summary,
    this.sourceAlbumId,
  });

  final ArtistSummary summary;

  /// 이 페이지를 연 앨범(카드에 표시하고 누르면 아무것도 하지 않는다)
  final String? sourceAlbumId;

  @override
  State<DiscographyBlock> createState() => _DiscographyBlockState();
}

class _DiscographyBlockState extends State<DiscographyBlock> {
  _DiscFilter _filter = _DiscFilter.all;

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final vm = context.watch<ArtistViewModel>();
    final options = {
      _DiscFilter.all: ('전체', s.own),
      _DiscFilter.albums: ('앨범', s.ownAlbums),
      _DiscFilter.singles: ('싱글·EP', s.ownSingles),
      _DiscFilter.wishlist: ('위시리스트', s.ownWishlist),
    };
    final albums = vm.sortedByRelease(options[_filter]!.$2);
    final newestFirst = vm.sortOrder == SortOrder.desc;
    return SectionBlock(
      title: '디스코그래피',
      trailing: TextButton(
        onPressed: () {
          HapticService.selection();
          vm.toggleSortOrder();
        },
        child: Text(newestFirst ? '최신순' : '오래된 순'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final MapEntry(key: f, value: (label, list))
                    in options.entries)
                  // 비어 있는 칩은 숨긴다(전체는 남긴다)
                  if (f == _DiscFilter.all || list.isNotEmpty) ...[
                    ChoiceChip(
                      label: Text('$label ${list.length}'),
                      selected: f == _filter,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          AlbumScroller(
            albums: albums,
            sourceAlbumId: widget.sourceAlbumId,
            addArtist: s.name,
          ),
        ],
      ),
    );
  }
}

/// 앨범 카드 가로 줄. 같은 앨범 묶음(CD·LP)은 카드 한 장으로 접는다.
/// [addArtist]를 주면 끝에 그 아티스트로 미리 채운 '앨범 추가' 카드를 둔다.
class AlbumScroller extends StatelessWidget {
  const AlbumScroller({
    super.key,
    required this.albums,
    this.sourceAlbumId,
    this.addArtist,
  });

  final List<Album> albums;
  final String? sourceAlbumId;
  final String? addArtist;

  static const double cardWidth = 140;

  @override
  Widget build(BuildContext context) {
    final links = context.watch<AlbumLinksViewModel>();
    final stacks = stackLinkedAlbums(albums, links.linkIdOf);
    // 커버 + 간격 6 + 제목·부제 두 줄(본문 줄 높이 약 24 + 작은 글자 약 19, 여유 포함 64를 글자 배율만큼)
    final height = cardWidth + 6 + MediaQuery.textScalerOf(context).scale(64);
    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final st in stacks) ...[
            _AlbumCard(
              stack: st,
              isSource: st.members.any((a) => a.id == sourceAlbumId),
            ),
            const SizedBox(width: 12),
          ],
          if (addArtist != null) _AddAlbumCard(artist: addArtist!),
        ],
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.stack, required this.isSource});

  final AlbumStack stack;
  final bool isSource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final album = stack.representative;
    final year = album.releaseDateString.length >= 4
        ? album.releaseDateString.substring(0, 4)
        : '';
    final meta = [
      stack.isStacked ? stackSummary(stack.members) : album.format,
      if (album.isWishlist) '위시리스트',
      if (year.isNotEmpty) year,
    ].where((s) => s.isNotEmpty).join(' · ');
    return SizedBox(
      width: AlbumScroller.cardWidth,
      child: InkWell(
        // 이 페이지를 연 앨범이면 다시 열지 않는다
        onTap: isSource
            ? null
            : () {
                HapticService.lightTap();
                Navigator.push(
                  context,
                  AnimatedPageRoute(page: DetailScreen(album: album)),
                );
              },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CoverThumb(album: album, size: AlbumScroller.cardWidth),
            const SizedBox(height: 6),
            Text(album.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              isSource ? '현재 보고 있는 앨범' : meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddAlbumCard extends StatelessWidget {
  const _AddAlbumCard({required this.artist});

  final String artist;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return SizedBox(
      width: AlbumScroller.cardWidth,
      child: InkWell(
        key: const ValueKey('artist-add-album'),
        onTap: () => Navigator.push(
          context,
          AnimatedPageRoute(page: AddScreen(prefillArtist: artist)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: AlbumScroller.cardWidth,
              height: AlbumScroller.cardWidth,
              decoration: BoxDecoration(
                color: t.fill,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Icon(CupertinoIcons.plus, size: 32, color: t.brandText),
            ),
            const SizedBox(height: 6),
            const Text('앨범 추가'),
            Text(
              '$artist로 찾기',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

// endregion

// region 공연·정보

/// 이 아티스트의 공연
class ArtistConcertsBlock extends StatelessWidget {
  const ArtistConcertsBlock({super.key, required this.concerts});

  final List<Concert> concerts;

  @override
  Widget build(BuildContext context) {
    return SectionBlock(
      title: '공연',
      inCard: true,
      child: Column(
        children: [
          for (final c in concerts)
            ListTile(
              title: Text(c.name),
              subtitle: Text(
                [
                  c.date,
                  c.venue,
                  '${c.songs.length}곡',
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: Icon(
                CupertinoIcons.chevron_right,
                size: 18,
                color: context.tokens.text2,
              ),
              onTap: () => Navigator.push(
                context,
                AnimatedPageRoute(page: ConcertDetailScreen(concertId: c.id)),
              ),
            ),
        ],
      ),
    );
  }
}

/// 정보: 별명 · 소속 그룹 · 멤버(누르면 그 아티스트 페이지). 편집은 '편집'
class ArtistInfoBlock extends StatelessWidget {
  const ArtistInfoBlock({
    super.key,
    required this.aliases,
    required this.groups,
    required this.members,
    required this.onEdit,
    required this.onOpenArtist,
  });

  final List<String> aliases;
  final List<String> groups;
  final List<String> members;
  final VoidCallback onEdit;
  final ValueChanged<String> onOpenArtist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chips(String label, List<String> names) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final n in names)
          ActionChip(
            label: Text('$label · $n'),
            onPressed: () => onOpenArtist(n),
          ),
      ],
    );
    return SectionBlock(
      title: '정보',
      trailing: TextButton(onPressed: onEdit, child: const Text('편집')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            aliases.isEmpty ? '별명 없음' : '별명 ${aliases.join(' · ')}',
            style: theme.textTheme.bodyMedium,
          ),
          if (groups.isNotEmpty) ...[
            const SizedBox(height: 8),
            chips('소속', groups),
          ],
          if (members.isNotEmpty) ...[
            const SizedBox(height: 8),
            chips('멤버', members),
          ],
        ],
      ),
    );
  }
}

// endregion
