import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../domain/song_album_candidates.dart';
import '../../services/discogs_service.dart';
import '../../services/haptic_service.dart';
import '../../services/spotify_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_form_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/app_sheet.dart';

/// 표지 메뉴에서 고른 결과. [path]가 비면 표지 빼기, [fromGallery]면 아직 앱 폴더로 복사하기 전의 사진 경로.
typedef CoverPick = ({String path, bool fromGallery});

/// 표지를 찾는 외부 출처
enum CoverSource {
  spotify('Spotify'),
  discogs('Discogs');

  const CoverSource(this.label);
  final String label;
}

enum _CoverAction { gallery, spotify, discogs, remove }

/// 곡 정보 표지 메뉴: 사진 보관함·Spotify·Discogs에서 고르거나 표지를 뺀다.
/// 고르지 않고 닫으면 null. [artist]·[album]은 표지 찾기 검색어로 미리 채운다.
Future<CoverPick?> showSongCoverMenu(
  BuildContext context, {
  required String artist,
  required String album,
  required bool hasCover,
}) async {
  HapticService.lightTap();
  final spotify = context.read<SpotifyService?>();
  final discogs = context.read<DiscogsService?>();
  final action = await showAppSheet<_CoverAction>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Semantics(
            header: true,
            headingLevel: 2,
            child: Text('표지 바꾸기', style: Theme.of(sheet).textTheme.titleMedium),
          ),
        ),
        ListTile(
          key: const ValueKey('song-cover-gallery'),
          leading: const Icon(CupertinoIcons.photo_on_rectangle),
          title: const Text('사진 보관함에서 고르기'),
          onTap: () => Navigator.pop(sheet, _CoverAction.gallery),
        ),
        ListTile(
          key: const ValueKey('song-cover-spotify'),
          leading: const Icon(CupertinoIcons.search),
          title: const Text('Spotify에서 찾기'),
          onTap: () => Navigator.pop(sheet, _CoverAction.spotify),
        ),
        ListTile(
          key: const ValueKey('song-cover-discogs'),
          leading: const Icon(CupertinoIcons.search),
          title: const Text('Discogs에서 찾기'),
          onTap: () => Navigator.pop(sheet, _CoverAction.discogs),
        ),
        if (hasCover)
          ListTile(
            key: const ValueKey('song-cover-remove'),
            leading: Icon(CupertinoIcons.trash, color: sheet.tokens.danger),
            title: Text('표지 빼기', style: TextStyle(color: sheet.tokens.danger)),
            onTap: () => Navigator.pop(sheet, _CoverAction.remove),
          ),
      ],
    ),
  );
  if (action == null || !context.mounted) return null;
  final query = [artist, album].where((s) => s.trim().isNotEmpty).join(' ');

  switch (action) {
    case _CoverAction.remove:
      return (path: '', fromGallery: false);
    case _CoverAction.gallery:
      try {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
        );
        return picked == null ? null : (path: picked.path, fromGallery: true);
      } catch (e) {
        debugPrint('곡 표지 사진 고르기 실패: $e');
        if (context.mounted) await _notice(context, '사진을 고르지 못했어요. 다시 시도해 주세요');
        return null;
      }
    case _CoverAction.spotify:
      if (spotify == null || !await spotify.hasConfiguredCredentials()) {
        if (context.mounted) await _notice(context, '설정에서 Spotify 키를 입력해 주세요');
        return null;
      }
      if (!context.mounted) return null;
      return _findCover(context, CoverSource.spotify, query);
    case _CoverAction.discogs:
      if (discogs == null || !await discogs.hasApiToken()) {
        if (context.mounted) await _notice(context, '설정에서 Discogs 토큰을 입력해 주세요');
        return null;
      }
      if (!context.mounted) return null;
      return _findCover(context, CoverSource.discogs, query);
  }
}

Future<CoverPick?> _findCover(
  BuildContext context,
  CoverSource source,
  String query,
) async {
  final url = await showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => CoverSearchSheet(source: source, initialQuery: query),
  );
  return url == null ? null : (path: url, fromGallery: false);
}

/// 시트 위에서도 보이는 짧은 안내(알림 띠는 시트 뒤에 가려진다)
Future<void> _notice(BuildContext context, String text) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    content: Text(text),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialog),
        child: const Text('확인'),
      ),
    ],
  ),
);

/// 찾은 표지 한 장
@immutable
class _CoverOption {
  const _CoverOption(this.url, this.title, this.caption);
  final String url;
  final String title;
  final String caption;
}

/// Spotify·Discogs에서 표지를 찾아 3열로 보이고, 고른 표지 주소를 돌려준다
class CoverSearchSheet extends StatefulWidget {
  const CoverSearchSheet({
    super.key,
    required this.source,
    required this.initialQuery,
  });

  final CoverSource source;
  final String initialQuery;

  @override
  State<CoverSearchSheet> createState() => _CoverSearchSheetState();
}

/// Discogs 결과의 표지 주소: 큰 표지가 없으면 작은 썸네일이라도 쓴다(둘 다 없으면 null)
String? _discogsCover(Map<String, dynamic> result) {
  for (final key in const ['coverImage', 'thumb']) {
    final url = '${result[key] ?? ''}';
    if (url.startsWith('http')) return url;
  }
  return null;
}

class _CoverSearchSheetState extends State<CoverSearchSheet> {
  late final _query = TextEditingController(text: widget.initialQuery);
  Future<List<_CoverOption>>? _results;
  String? _selected;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) _search(widget.initialQuery);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    setState(() {
      _selected = null;
      _results = _load(query);
    });
  }

  Future<List<_CoverOption>> _load(String query) async {
    switch (widget.source) {
      case CoverSource.spotify:
        final found = await context.read<SpotifyService>().searchAlbums(query);
        return [
          for (final r in found)
            if ((r['image_url'] ?? '').startsWith('http'))
              _CoverOption(
                r['image_url']!,
                r['title'] ?? '',
                (r['release_date'] ?? '').split('-').first,
              ),
        ];
      case CoverSource.discogs:
        final found = await context
            .read<DiscogsService>()
            .searchAlbumsByTitleArtist(title: query);
        return [
          for (final r in found)
            if (_discogsCover(r) case final url?)
              _CoverOption(
                url,
                splitDiscogsTitle(
                  '${r['title'] ?? ''}',
                  '${r['artist'] ?? ''}',
                ).title,
                '${r['year'] ?? ''}',
              ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final screen = MediaQuery.sizeOf(context).height;
    final height = math.max(
      0.0,
      math.min(
        screen * 0.85,
        screen -
            keyboard -
            MediaQuery.viewPaddingOf(context).top -
            kMinInteractiveDimension,
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  '${widget.source.label}에서 표지 찾기',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 12),
              CupertinoSearchTextField(
                key: const ValueKey('cover-search-field'),
                controller: _query,
                placeholder: '아티스트·앨범 이름',
                onSubmitted: _search,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              Expanded(child: _body(context)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '표지는 ${widget.source.label}에서 불러와요. 표지 저작권은 각 출처에 있어요.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              FilledButton(
                key: const ValueKey('cover-search-apply'),
                onPressed: _selected == null
                    ? null
                    : () => Navigator.pop(context, _selected),
                child: const Text('이 표지로 바꾸기'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final results = _results;
    final t = context.tokens;
    if (results == null) {
      return Text(
        '아티스트나 앨범 이름을 적고 키보드의 검색을 눌러 주세요',
        style: TextStyle(color: t.text2),
      );
    }
    return FutureBuilder<List<_CoverOption>>(
      future: results,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Semantics(
            liveRegion: true,
            child: Row(
              children: [
                const CupertinoActivityIndicator(),
                const SizedBox(width: 8),
                Text(
                  '${widget.source.label}에서 찾는 중',
                  style: TextStyle(color: t.text2),
                ),
              ],
            ),
          );
        }
        if (snap.hasError) {
          return Semantics(
            liveRegion: true,
            child: ListTile(
              key: const ValueKey('cover-search-failed'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${widget.source.label}에서 불러오지 못했어요',
                style: TextStyle(color: t.text2),
              ),
              subtitle: Text(
                AlbumFormViewModel.describeSearchError(snap.error!),
              ),
              trailing: TextButton(
                onPressed: () => _search(_query.text),
                child: const Text('다시 시도'),
              ),
            ),
          );
        }
        final options = snap.data!;
        if (options.isEmpty) {
          return Semantics(
            liveRegion: true,
            child: Text(
              "'${_query.text.trim()}'(으)로 찾은 표지가 없어요. 앨범 이름만으로 찾아 보세요",
              style: TextStyle(color: t.text2),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              headingLevel: 3,
              liveRegion: true,
              child: Text(
                '${widget.source.label} · ${options.length}장',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 8,
                childAspectRatio: 0.68,
                children: [
                  for (final (i, option) in options.indexed)
                    _CoverTile(
                      key: ValueKey('cover-option-$i'),
                      option: option,
                      selected: option.url == _selected,
                      onTap: () {
                        HapticService.selection();
                        setState(() => _selected = option.url);
                      },
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _CoverOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: [
        option.title,
        option.caption,
      ].where((s) => s.isNotEmpty).join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, box) => DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: selected
                      ? Border.all(color: theme.colorScheme.primary, width: 3)
                      : null,
                ),
                child: RemoteCoverThumb(url: option.url, size: box.maxWidth),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              option.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.tokens.text1,
              ),
            ),
            if (option.caption.isNotEmpty)
              Text(
                option.caption,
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
