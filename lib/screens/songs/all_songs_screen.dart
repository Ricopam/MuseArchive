import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../domain/song_identity.dart';
import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_links_viewmodel.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/favorite_songs_viewmodel.dart';
import '../../viewmodels/song_decisions_viewmodel.dart';
import '../../viewmodels/songs_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/animation_widgets.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../add_screen.dart';
import 'song_detail_screen.dart';
import 'song_favorite.dart';
import 'song_sheets.dart';
import '../../widgets/app_sheet.dart';

/// 모든 곡(시안 songs): 여러 앨범에 실린 같은 곡을 한 줄로 모아 몇 장에 가졌는지 본다.
/// [artistName]을 주면 그 아티스트의 내 곡만 보인다(시안 artist-songs).
class AllSongsScreen extends StatelessWidget {
  const AllSongsScreen({super.key, required this.repository, this.artistName});

  final IAlbumRepository repository;
  final String? artistName;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SongsViewModel(
        repository,
        context.read<SongDecisionsViewModel>(),
        context.read<AlbumLinksViewModel>(),
        artistName: artistName,
        concerts: context.read<ConcertsViewModel>(),
        favorites: context.read<FavoriteSongsViewModel?>(),
      )..load(),
      child: _SongsView(repository: repository, artistName: artistName),
    );
  }
}

class _SongsView extends StatefulWidget {
  const _SongsView({required this.repository, this.artistName});

  final IAlbumRepository repository;
  final String? artistName;

  @override
  State<_SongsView> createState() => _SongsViewState();
}

class _SongsViewState extends State<_SongsView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _title =>
      widget.artistName == null ? '모든 곡' : '${widget.artistName}의 내 곡';

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SongsViewModel>();
    final sortButton = IconButton(
      tooltip: '정렬',
      icon: const Icon(CupertinoIcons.arrow_up_arrow_down),
      onPressed: vm.groups.isEmpty ? null : () => _pickSort(vm),
    );
    if (vm.isLoading) {
      return LargeTitleScaffold(
        title: _title,
        children: const [
          Padding(
            padding: EdgeInsets.only(top: 48),
            child: Center(child: CupertinoActivityIndicator()),
          ),
        ],
      );
    }
    if (vm.loadFailed) {
      return LargeTitleScaffold(
        title: _title,
        children: [
          _Message(
            text: '곡 목록을 불러오지 못했어요',
            actionLabel: '다시 시도',
            onAction: vm.load,
          ),
        ],
      );
    }
    if (vm.groups.isEmpty) {
      return LargeTitleScaffold(
        title: _title,
        lead: '곡 0개',
        children: [
          SizedBox(
            height: 320,
            child: EmptyState(
              icon: CupertinoIcons.music_note_list,
              message: '아직 모인 곡이 없어요\n앨범을 추가하면 수록곡이 여기에 모여요',
              actionLabel: '앨범 추가',
              onAction: () => Navigator.push(
                context,
                AnimatedPageRoute(page: const AddScreen()),
              ).then((_) => vm.load()),
            ),
          ),
        ],
      );
    }
    final rows = vm.visible;
    final isFavoritesView = vm.filter == SongFilter.favorites;
    final canFavorite = context.read<FavoriteSongsViewModel?>() != null;
    return LargeTitleScaffold(
      title: _title,
      lead: isFavoritesView
          ? '즐겨찾기 ${vm.favoriteCount}곡 · 곡 ${vm.groups.length}개 중'
          : widget.artistName == null
          ? '곡 ${vm.groups.length}개 · 여러 앨범에 실린 곡 ${vm.multiAlbumCount}개'
          : '${vm.groups.length}곡 · 앨범 ${vm.albumCount}장',
      actions: [sortButton],
      itemCount: rows.length,
      itemBuilder: (context, i) => _SongRow(
        group: rows[i],
        showArtist: widget.artistName == null,
        // 즐겨찾기만 보는 중에는 모든 줄이 즐겨찾기라 표시를 생략한다
        isFavorite: !isFavoritesView && vm.isFavorite(rows[i]),
        onTap: () => _openDetail(rows[i]),
        favoriteActionLabel: canFavorite
            ? (vm.isFavorite(rows[i]) ? '즐겨찾기에서 빼기' : '즐겨찾기에 넣기')
            : null,
        onToggleFavorite: canFavorite
            ? () => toggleFavoriteSong(
                context,
                rows[i],
                showUndo: isFavoritesView,
              )
            : null,
        onLongPress: canFavorite
            ? () => showSongMenu(
                context,
                rows[i],
                subtitle: _menuSubtitle(rows[i]),
                showUndo: isFavoritesView,
              )
            : null,
      ),
      children: [
        if (vm.suggestions.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => showSameSongSheet(context, vm.suggestions),
              icon: const Icon(CupertinoIcons.chevron_right, size: 18),
              label: Text('같은 곡 후보 ${vm.suggestions.length}쌍 확인하기'),
            ),
          ),
        CupertinoSearchTextField(
          controller: _search,
          placeholder: widget.artistName == null
              ? '곡·아티스트·한국어 제목으로 찾기'
              : '${widget.artistName} 곡에서 찾기',
          onChanged: vm.setQuery,
        ),
        const SizedBox(height: 8),
        _FilterChips(
          options: widget.artistName == null
              ? SongFilter.songs
              : SongFilter.artist,
          selected: vm.filter,
          onSelected: vm.setFilter,
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty && isFavoritesView && vm.query.trim().isEmpty)
          SizedBox(
            height: 320,
            child: EmptyState(
              icon: CupertinoIcons.star,
              message: '아직 즐겨찾기한 곡이 없어요\n곡 화면 위쪽 별을 누르거나, 목록에서 곡을 길게 눌러 넣어요',
              actionLabel: '모든 곡 보기',
              onAction: () => vm.setFilter(SongFilter.all),
            ),
          )
        else if (rows.isEmpty && isFavoritesView)
          // 즐겨찾기가 없는 것과 구분: 모든 곡에는 있을 수 있다
          _Message(
            text: '‘${vm.query.trim()}’와 맞는 즐겨찾기 곡이 없어요',
            actionLabel: '모든 곡에서 찾기',
            onAction: () => vm.setFilter(SongFilter.all),
            secondaryLabel: '검색어 지우기',
            onSecondary: () {
              _search.clear();
              vm.setQuery('');
            },
          )
        else if (rows.isEmpty)
          _Message(
            text: vm.query.trim().isNotEmpty
                ? '‘${vm.query.trim()}’ 검색 결과가 없어요'
                : '조건에 맞는 곡이 없어요',
            actionLabel: vm.query.trim().isNotEmpty ? '검색어 지우기' : '전체 보기',
            onAction: () {
              if (vm.query.trim().isNotEmpty) {
                _search.clear();
                vm.setQuery('');
              } else {
                vm.setFilter(SongFilter.all);
              }
            },
          ),
      ],
    );
  }

  /// 길게 누르기 메뉴 미리보기 부제(아티스트 · 앨범 수)
  String _menuSubtitle(SongGroup group) => [
    if (widget.artistName == null) group.lead.album.artist,
    songCountLine(group),
  ].join(' · ');

  Future<void> _openDetail(SongGroup group) async {
    HapticService.lightTap();
    final vm = context.read<SongsViewModel>();
    final changed = await Navigator.push(
      context,
      AnimatedPageRoute(
        page: ChangeNotifierProvider.value(
          value: vm,
          child: SongDetailScreen(
            lead: group.lead,
            members: [for (final e in group.entries) e.ref],
          ),
        ),
      ),
    );
    // 곡 상세에서 앨범을 고치거나 지웠으면 다시 불러온다
    if (changed == true && mounted) await vm.load();
  }

  Future<void> _pickSort(SongsViewModel vm) async {
    final picked = await showAppSheet<SongSort>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in SongSort.values)
              ListTile(
                title: Text(s.label),
                trailing: s == vm.sort
                    ? const Icon(CupertinoIcons.check_mark)
                    : null,
                onTap: () => Navigator.pop(context, s),
              ),
          ],
        ),
      ),
    );
    if (picked != null) vm.setSort(picked);
  }
}

/// 거르기 칩 한 줄(가로로 넘긴다)
class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<SongFilter> options;
  final SongFilter selected;
  final ValueChanged<SongFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final f in options) ...[
            ChoiceChip(
              label: Text(f.label),
              selected: f == selected,
              labelStyle: TextStyle(
                color: f == selected ? scheme.surface : scheme.onSurface,
              ),
              onSelected: (_) {
                HapticService.selection();
                onSelected(f);
              },
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

/// 곡 한 줄: 겹친 커버 + 제목 + 두 줄 부제(아티스트·버전 / 앨범 수·보관함·위시)
class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.group,
    required this.showArtist,
    required this.onTap,
    this.isFavorite = false,
    this.onLongPress,
    this.favoriteActionLabel,
    this.onToggleFavorite,
  });

  final SongGroup group;
  final bool showArtist;
  final VoidCallback onTap;

  /// 꺾쇠 앞에 별 표시(즐겨찾기만 보는 중에는 끈다)
  final bool isFavorite;

  /// 길게 누르기 메뉴(즐겨찾기 넣기·빼기)
  final VoidCallback? onLongPress;

  /// 화면 읽기의 '동작' 목록에 바로 두는 즐겨찾기 넣기·빼기(길게 누르기를 찾지 않아도 되게)
  final String? favoriteActionLabel;
  final VoidCallback? onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final albums = {for (final e in group.entries) e.album.id: e.album};
    final versions = group.versions.length;
    final line1 = [
      if (showArtist) group.lead.album.artist,
      if (versions > 1) '버전 $versions',
    ].join(' · ');
    final line2 = songCountLine(group);
    return Semantics(
      button: true,
      label: [group.title, if (isFavorite) '즐겨찾기', line2].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      customSemanticsActions:
          favoriteActionLabel != null && onToggleFavorite != null
          ? {
              CustomSemanticsAction(label: favoriteActionLabel!):
                  onToggleFavorite!,
            }
          : null,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              CoverStack(albums: albums.values.toList()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        // 위시리스트에만 있는 곡은 흐리게
                        color: group.isWishlistOnly ? t.text2 : null,
                      ),
                    ),
                    if (line1.isNotEmpty)
                      Text(
                        line1,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: t.text2,
                        ),
                      ),
                    Text(
                      line2,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: t.text2,
                      ),
                    ),
                  ],
                ),
              ),
              if (isFavorite) ...[
                const FavoriteMark(),
                const SizedBox(width: 8),
              ],
              Icon(CupertinoIcons.chevron_right, size: 18, color: t.text2),
            ],
          ),
        ),
      ),
    );
  }
}

/// '앨범 2장 · 보관함 1 · 위시 1'(0인 칸은 뺀다)
String songCountLine(SongGroup g) => [
  '앨범 ${g.albumCount}장',
  if (g.collectionCount > 0) '보관함 ${g.collectionCount}',
  if (g.wishlistCount > 0) '위시 ${g.wishlistCount}',
].join(' · ');

/// 목록 자리 안내(검색 결과 없음·불러오기 실패): 문구 + 다음 행동 하나
class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.actionLabel,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String text;
  final String actionLabel;
  final VoidCallback onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
          if (secondaryLabel != null && onSecondary != null)
            TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
        ],
      ),
    );
  }
}
