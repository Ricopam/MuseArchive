import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/song_album_candidates.dart';
import '../../models/album.dart';
import '../../models/concert.dart';
import '../../services/discogs_service.dart';
import '../../services/musicbrainz_service.dart';
import '../../services/vocadb_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_form_viewmodel.dart';
import '../../viewmodels/album_name_search_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../add/album_name_search_sheet.dart'
    show AlbumSearchPicked, AlbumSearchScopeChips, albumSearchEmptyTip;

/// 곡 시트의 '다른 앨범': 곡 제목으로 자동으로 찾은 앨범을 보이고,
/// 틀리거나 없으면 같은 자리의 검색칸에서 앨범 이름으로 직접 찾는다(이름으로 찾기와 같은 검색).
/// 줄을 누르면 [onPick]으로 그 앨범을 넘긴다(위시리스트에 담을지 곡 정보로만 붙일지는 시트가 묻는다).
class SongOtherAlbums extends StatefulWidget {
  const SongOtherAlbums({
    super.key,
    required this.songTitle,
    this.concertArtist = '',
    required this.autoResults,
    required this.onRetryAuto,
    required this.ownedTitles,
    required this.myAlbums,
    required this.isAdding,
    required this.onPick,
  });

  /// 자동 찾기에 쓴 곡 제목(결과 제목에 보인다)
  final String songTitle;

  /// 공연 아티스트(직접 찾기 결과에서 이 아티스트의 앨범을 먼저 보인다)
  final String concertArtist;
  final Future<List<SongAlbumCandidate>> autoResults;
  final VoidCallback onRetryAuto;

  /// 자동 결과에서 뺄 내 앨범 제목
  final Set<String> ownedTitles;

  /// 직접 찾기 결과에서 '이미 있음'을 표시할 내 앨범(보관함·위시리스트)
  final List<Album> myAlbums;
  final bool isAdding;
  final ValueChanged<SongAlbumChoice> onPick;

  @override
  State<SongOtherAlbums> createState() => _SongOtherAlbumsState();
}

class _SongOtherAlbumsState extends State<SongOtherAlbums> {
  final _query = TextEditingController();
  late final AlbumNameSearchViewModel _search = _createSearch();
  late OwnedAlbumIndex _owned = OwnedAlbumIndex(widget.myAlbums);

  @override
  void didUpdateWidget(SongOtherAlbums oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 내 앨범이 바뀔 때만 색인을 다시 만든다(줄마다·빌드마다 비교하지 않게)
    if (!identical(oldWidget.myAlbums, widget.myAlbums)) {
      _owned = OwnedAlbumIndex(widget.myAlbums);
    }
  }

  /// 직접 찾기 중인지(검색어를 지우면 자동 결과로 돌아간다)
  bool get _isManual => _search.query.isNotEmpty;

  AlbumNameSearchViewModel _createSearch() {
    // 시험 화면처럼 서비스가 없으면 0건으로 둔다
    final discogs = context.read<DiscogsService?>();
    final vocadb = context.read<VocadbService?>();
    final musicBrainz = context.read<MusicBrainzService?>();
    Future<List<Map<String, dynamic>>> none(String _) async => const [];
    return AlbumNameSearchViewModel(
      searchers: {
        AlbumSearchSource.discogs: discogs == null
            ? none
            : (q) => discogs.searchAlbumsByTitleArtist(title: q),
        AlbumSearchSource.vocadb: vocadb?.searchAlbums ?? none,
        AlbumSearchSource.musicBrainz: musicBrainz?.searchAlbums ?? none,
      },
      hasDiscogsToken: discogs?.hasApiToken ?? () async => false,
      describeError: AlbumFormViewModel.describeSearchError,
      isTokenError: AlbumFormViewModel.isSearchTokenError,
    )..addListener(_onSearchChanged);
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _query.dispose();
    _search.dispose();
    super.dispose();
  }

  void _submit(String value) {
    if (value.trim().isEmpty) return _clear();
    _search.search(value);
  }

  /// 검색어를 지우면 자동 결과로 돌아간다
  void _clear() {
    if (_isManual) _search.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('다른 앨범', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        CupertinoSearchTextField(
          key: const ValueKey('song-album-search-field'),
          controller: _query,
          placeholder: '앨범 이름으로 직접 찾기',
          onSubmitted: _submit,
          onChanged: (value) {
            if (value.isEmpty) _clear();
          },
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 4),
        // 자동 결과는 직접 찾는 동안에도 트리에 남겨, 검색어를 지웠을 때 '찾는 중'이 깜빡이지 않게 한다
        Visibility(
          visible: !_isManual,
          maintainState: true,
          child: _autoResults(context),
        ),
        if (_isManual) ..._manualResults(context),
      ],
    );
  }

  Widget _autoResults(BuildContext context) {
    return FutureBuilder<List<SongAlbumCandidate>>(
      future: widget.autoResults,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _StatusLine(
            leading: const CupertinoActivityIndicator(),
            text: "'${widget.songTitle}' 수록 앨범 찾는 중",
          );
        }
        if (snap.hasError) {
          // 외부 조회 실패: 내 앨범은 그대로 보이고 다시 시도할 수 있다(PRD 8장)
          return _ErrorLine(
            text: '다른 앨범을 불러오지 못했어요',
            onRetry: widget.onRetryAuto,
          );
        }
        final others = rankSongAlbums(
          snap.data!,
          ownedTitles: widget.ownedTitles,
        );
        if (others.isEmpty) {
          return _StatusLine(
            text:
                "'${widget.songTitle}' 수록 앨범을 찾지 못했어요. "
                '앨범 이름을 알면 위 검색칸에서 찾아 보세요',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Heading("'${widget.songTitle}' 수록 앨범 · ${others.length}건"),
            for (final c in others)
              _ResultRow(
                key: ValueKey('song-album-${c.source.name}-${c.id}'),
                thumbUrl: c.thumbUrl,
                title: c.title,
                subtitle: [
                  c.subtitle,
                  c.source.label,
                ].where((s) => s.isNotEmpty).join(' · '),
                enabled: !widget.isAdding,
                onTap: () => widget.onPick((
                  picked: AlbumSearchPicked(c.source, c.id, c.title),
                  // 자동 결과에는 아티스트가 없어 공연 아티스트를 쓴다
                  info: SongInfo(
                    album: c.title,
                    artist: widget.concertArtist,
                    year: SongInfo.yearOf(c.year),
                    cover: c.thumbUrl,
                    from: c.source.label,
                  ),
                )),
              ),
            const _Footnote('MusicBrainz·VocaDB에 등록된 것만 보여 전체 목록이 아닐 수 있어요'),
          ],
        );
      },
    );
  }

  /// 전체 보기에서 출처마다 먼저 보일 결과 수(나머지는 'N건 더 보기')
  static const int _previewCount = 3;

  /// 직접 찾기: 찾을 곳 칩 + 출처별 구역(앨범 추가의 이름으로 찾기와 같은 구성)
  List<Widget> _manualResults(BuildContext context) => [
    const SizedBox(height: 8),
    AlbumSearchScopeChips(search: _search, padding: EdgeInsets.zero),
    for (final source in _search.visibleSources) ..._sourceSection(source),
  ];

  List<Widget> _sourceSection(AlbumSearchSource source) {
    final state = _search.stateOf(source);
    final count = _search.countOf(source);
    // 출처 안에서는 공연 아티스트 앨범을 먼저 보인다
    final rows = concertArtistFirst(
      [for (final result in state.results) _ManualRow.from(source, result)],
      (row) => row.artist,
      widget.concertArtist,
    );
    final shown = _search.scope == null
        ? rows.take(_previewCount).toList()
        : rows;
    final hidden = rows.length - shown.length;

    return [
      _Heading(
        count == null ? source.label : '${source.label} · $count건',
        key: ValueKey('song-album-search-header-${source.name}'),
        // 결과가 오면 '· N건'이 붙는 것을 알린다(실패·0건은 아래 줄이 알린다)
        announce: (count ?? 0) > 0,
      ),
      ...switch (state.status) {
        SourceStatus.idle || SourceStatus.loading => [
          _StatusLine(
            key: ValueKey('song-album-search-loading-${source.name}'),
            leading: const CupertinoActivityIndicator(),
            text: '${source.label}에서 찾는 중',
          ),
        ],
        SourceStatus.failed => [
          _ErrorLine(
            key: ValueKey('song-album-search-failed-${source.name}'),
            text: '${source.label}는 불러오지 못했어요',
            onRetry: () => _search.retry(source),
          ),
        ],
        SourceStatus.needsToken => [
          _StatusLine(
            text: state.isTokenRejected
                ? 'Discogs 토큰이 맞지 않아요. 설정에서 고쳐 주세요'
                : 'Discogs는 설정에서 토큰을 넣으면 함께 찾아요',
          ),
        ],
        SourceStatus.done when rows.isEmpty => [
          _StatusLine(
            key: ValueKey('song-album-search-empty-${source.name}'),
            text:
                '${source.label}에는 맞는 앨범이 없어요. '
                '${albumSearchEmptyTip(source)}',
          ),
        ],
        SourceStatus.done => [
          for (final row in shown) _manualRow(row),
          if (hidden > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: ValueKey('song-album-search-more-${source.name}'),
                onPressed: () => _search.selectScope(source),
                child: Text('${source.label} 결과 $hidden건 더 보기'),
              ),
            ),
        ],
      },
    ];
  }

  Widget _manualRow(_ManualRow row) {
    final _ManualRow(:source, :result, :title, :artist) = row;
    final owned = _owned.match(title, artist);
    final id = result['id'];
    return _ResultRow(
      key: ValueKey('song-album-search-${source.name}-$id'),
      thumbUrl: '${result['thumb'] ?? ''}',
      title: title,
      subtitle: [
        artist,
        '${result['year'] ?? ''}',
        source.label,
        if (owned != null) owned.isWishlist ? '위시리스트에 있음' : '보관함에 있음',
      ].where((s) => s.trim().isNotEmpty).join(' · '),
      isOwned: owned != null,
      enabled: !widget.isAdding && id != null,
      onTap: () => widget.onPick((
        picked: AlbumSearchPicked(source, id as Object, row.rawTitle),
        info: SongInfo(
          album: title,
          artist: artist,
          year: SongInfo.yearOf('${result['year'] ?? ''}'),
          cover: row.cover,
          from: source.label,
        ),
      )),
    );
  }
}

/// 결과 줄에서 고른 앨범: 위시리스트에 담을 때 쓸 검색 정보와 곡 정보로만 붙일 때 쓸 정보
typedef SongAlbumChoice = ({AlbumSearchPicked picked, SongInfo info});

/// 직접 찾기 결과 한 건과 화면에 보일 제목·아티스트(Discogs는 '아티스트 - 제목'을 나눈다)
class _ManualRow {
  _ManualRow.from(this.source, this.result)
    : rawTitle = '${result['title'] ?? ''}',
      _rawArtist = '${result['artist'] ?? ''}';

  final AlbumSearchSource source;
  final Map<String, dynamic> result;

  /// 서비스가 준 제목 그대로(앨범을 불러올 때 쓴다)
  final String rawTitle;
  final String _rawArtist;

  late final ({String title, String artist}) _shown =
      source == AlbumSearchSource.discogs
      ? splitDiscogsTitle(rawTitle, _rawArtist)
      : (title: rawTitle, artist: _rawArtist);
  String get title => _shown.title;
  String get artist => _shown.artist;

  /// 곡 정보로 붙일 표지(Discogs는 큰 표지가 있으면 그것을 쓴다)
  String get cover {
    final large = '${result['coverImage'] ?? ''}';
    return large.startsWith('http') ? large : '${result['thumb'] ?? ''}';
  }
}

/// 결과 한 줄: 표지 · 제목 · 부제 · 오른쪽 추가 아이콘(이미 있으면 체크)
class _ResultRow extends StatelessWidget {
  const _ResultRow({
    super.key,
    required this.thumbUrl,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
    this.isOwned = false,
  });

  final String thumbUrl;
  final String title;
  final String subtitle;
  final bool enabled;
  final bool isOwned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: enabled && !isOwned,
      leading: RemoteCoverThumb(url: thumbUrl),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      // 줄 이름에 합쳐 읽혀 무엇을 하는 줄인지 알린다
      trailing: isOwned
          ? Icon(
              CupertinoIcons.checkmark_circle,
              color: t.text2,
              semanticLabel: '이미 있음',
            )
          : Icon(
              CupertinoIcons.plus_circle,
              color: theme.colorScheme.primary,
              semanticLabel: '담기 또는 곡 정보로 붙이기',
            ),
      onTap: onTap,
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {super.key, this.announce = true});
  final String text;

  /// 글이 바뀔 때 화면 읽기가 알릴지
  final bool announce;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Semantics(
      header: true,
      headingLevel: 2,
      liveRegion: announce,
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// 찾는 중·0건 안내 한 줄(화면 읽기가 바뀐 내용을 알린다)
class _StatusLine extends StatelessWidget {
  const _StatusLine({super.key, required this.text, this.leading});
  final String text;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Text(text, style: TextStyle(color: context.tokens.text2)),
          ),
        ],
      ),
    ),
  );
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({super.key, required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(text, style: TextStyle(color: context.tokens.text2)),
    trailing: TextButton(onPressed: onRetry, child: const Text('다시 시도')),
  );
}
