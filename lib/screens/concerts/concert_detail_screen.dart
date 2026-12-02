import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/unlock.dart';
import '../../models/album.dart';
import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../services/musicbrainz_service.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../utils/korean_search_utils.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../artists/artist_detail_screen.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/concert/concert_photo.dart';
import '../../widgets/concert/unlock_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../detail_screen.dart';
import '../../viewmodels/concert_groups_viewmodel.dart';
import 'concert_group_screen.dart';
import 'song_match_screen.dart';
import '../../widgets/app_sheet.dart';

/// 공연 상세(저장 직후면 결과 화면): 사진 · 해금 진행도 · 곡별 상태(PRD 4.4)
class ConcertDetailScreen extends StatelessWidget {
  const ConcertDetailScreen({
    super.key,
    required this.concertId,
    this.justSaved = false,
  });

  final String concertId;

  /// 저장 직후: 제목을 완료 문장으로 쓰고 진행도를 먼저 보인다
  final bool justSaved;

  @override
  Widget build(BuildContext context) {
    final concerts = context.watch<ConcertsViewModel>();
    final concert = concerts.byId(concertId);
    if (concert == null) {
      return const Scaffold(body: Center(child: Text('공연이 없어요')));
    }
    final albums = context.watch<HomeViewModel>().allAlbums;
    final albumsById = {for (final a in albums) a.id: a};
    final index = concerts.indexFor(albums);
    final states = concerts.statesOf(concert, index);
    final summary = UnlockSummary.of(states);
    final theme = Theme.of(context);
    final t = context.tokens;
    final eyebrow = [
      concert.date,
      concert.venue,
    ].where((s) => s.isNotEmpty).join(' · ');
    final photo = concert.photoPath;
    final hasPhoto = photo != null && fileExistsSync(photo);

    return Scaffold(
      appBar: AppBar(
        title: Text('${summary.on}/${summary.total}곡'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '공연 메뉴',
            onSelected: (v) => switch (v) {
              'match' => _rematch(context, concert),
              'groups' => showChooseGroupsSheet(context, concert),
              _ => _delete(context, concert),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'match', child: Text('곡 다시 맞추기')),
              if (context.read<ConcertGroupsViewModel?>() != null)
                const PopupMenuItem(value: 'groups', child: Text('그룹에 넣기')),
              PopupMenuItem(
                value: 'delete',
                child: Text('공연 삭제', style: TextStyle(color: t.danger)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          // 공연 사진: 있으면 맨 위에 크게(누르면 바꾸기·빼기), 없으면 제목 아래 '사진 추가'
          if (hasPhoto) _PhotoHeader(concert: concert, path: photo),
          if (eyebrow.isNotEmpty)
            Text(eyebrow, style: theme.textTheme.bodySmall),
          Text(
            justSaved
                ? '${withObjectParticle(concert.name)} 저장했어요'
                : concert.name,
            style: theme.textTheme.displaySmall,
          ),
          if (concert.artist.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (_) =>
                        ArtistDetailScreen(artistName: concert.artist),
                  ),
                ),
                child: Text('${concert.artist} 아티스트 페이지'),
              ),
            ),
          if (!hasPhoto)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('concert-photo-add'),
                onPressed: () => _pickPhoto(context, concert),
                icon: const Icon(CupertinoIcons.photo, size: 18),
                label: const Text('사진 추가'),
              ),
            ),
          const SizedBox(height: AppSpacing.blockGap),
          Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(AppRadius.large),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.blockPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (justSaved)
                    Text(
                      '${summary.total}곡 중 ${summary.on}곡에 불이 켜졌어요',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: t.text2,
                      ),
                    ),
                  Text(
                    '${summary.on}/${summary.total}곡',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  UnlockProgress(summary: summary),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.blockGap),
          SectionBlock(
            title: '곡 ${concert.songs.length}곡',
            inCard: true,
            child: Column(
              children: [
                for (var i = 0; i < concert.songs.length; i++) ...[
                  if (i > 0) const Divider(height: 0.5, indent: 72),
                  _SongRow(
                    song: concert.songs[i],
                    state: states[i],
                    album: albumsById[concert.songs[i].link?.albumId],
                    onTap: () => showSongAlbumsSheet(
                      context,
                      concert: concert,
                      song: concert.songs[i],
                      index: index,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (concert.sourceUrl != null)
            // setlist.fm 약관: 곡 목록이 보이는 곳에 출처 링크(nofollow 없음)
            TextButton(
              key: const ValueKey('concert-source-link'),
              onPressed: () => launchUrl(
                Uri.parse(concert.sourceUrl!),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                '곡 목록 출처: ${concert.source.label}의 ${concert.artist} 셋리스트',
              ),
            ),
        ],
      ),
      bottomNavigationBar: justSaved
          ? SafeArea(
              minimum: const EdgeInsets.all(AppSpacing.pageX),
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('확인하기'),
              ),
            )
          : null,
    );
  }

  Future<void> _rematch(BuildContext context, Concert concert) async {
    final concerts = context.read<ConcertsViewModel>();
    final songs = await Navigator.push<List<ConcertSong>>(
      context,
      CupertinoPageRoute(
        builder: (_) => SongMatchScreen(songs: concert.songs, saveLabel: '저장'),
      ),
    );
    if (songs != null) await concerts.update(concert.copyWith(songs: songs));
  }

  Future<void> _delete(BuildContext context, Concert concert) async {
    HapticService.warning();
    final ok = await ConfirmDialog.show(
      context,
      title: '공연 삭제',
      content: '${concert.name} 기록과 곡 연결을 지울까요?',
      confirmText: '삭제',
      isDestructive: true,
    );
    if (!ok || !context.mounted) return;
    await context.read<ConcertsViewModel>().delete(concert.id);
    if (context.mounted) Navigator.pop(context);
  }
}

/// 공연 사진을 골라 바꾼다(없으면 넣는다)
Future<void> _pickPhoto(BuildContext context, Concert concert) async {
  try {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !context.mounted) return;
    await context.read<ConcertsViewModel>().changePhoto(
      concert.id,
      picked.path,
    );
  } catch (e) {
    debugPrint('공연 사진 바꾸기 실패: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('사진을 바꾸지 못했어요. 다시 시도해 주세요')));
    }
  }
}

/// 사진을 뺀다. 흔하고 되돌릴 수 있는 일이라 확인 창 대신 되돌리기 알림을 주고,
/// 알림이 닫힐 때까지 되돌리지 않으면 그때 파일을 지운다.
Future<void> _removePhoto(BuildContext context, Concert concert) async {
  final concerts = context.read<ConcertsViewModel>();
  final messenger = ScaffoldMessenger.of(context);
  HapticService.warning();
  final old = await concerts.detachPhoto(concert.id);
  if (old == null) return;
  var undone = false;
  final controller = showUndoSnackBar(
    messenger,
    message: '공연 사진을 뺐어요',
    onUndo: () {
      undone = true;
      concerts.reattachPhoto(concert.id, old);
    },
  );
  await controller.closed;
  if (!undone) await concerts.discardPhoto(old);
}

/// 사진을 누르면 뜨는 메뉴(Apple Music 재생목록 표지처럼 사진 자체를 눌러 고친다)
Future<void> _showPhotoMenu(BuildContext context, Concert concert) {
  HapticService.lightTap();
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: const ValueKey('concert-photo-change'),
          leading: const Icon(CupertinoIcons.photo_on_rectangle),
          title: const Text('다른 사진 고르기'),
          onTap: () {
            Navigator.pop(sheet);
            _pickPhoto(context, concert);
          },
        ),
        ListTile(
          key: const ValueKey('concert-photo-remove'),
          leading: Icon(CupertinoIcons.trash, color: sheet.tokens.danger),
          title: Text('사진 빼기', style: TextStyle(color: sheet.tokens.danger)),
          onTap: () {
            Navigator.pop(sheet);
            _removePhoto(context, concert);
          },
        ),
      ],
    ),
  );
}

/// 맨 위 공연 사진(16:9). 사진을 누르거나 오른쪽 아래 카메라 버튼으로 바꾸기·빼기 메뉴를 연다.
/// 사진 아래에 '공연 사진' 같은 설명 줄을 두지 않는다(사진이 곧 그 자리의 이름이다).
class _PhotoHeader extends StatelessWidget {
  const _PhotoHeader({required this.concert, required this.path});
  final Concert concert;
  final String path;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: ClipRRect(
        key: const ValueKey('concert-detail-photo'),
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: true,
                label: '${concert.name} 공연 사진, 바꾸거나 빼기',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => _showPhotoMenu(context, concert),
                  child: ConcertPhoto(path: path),
                ),
              ),
              // 사진 위에서 고칠 수 있다는 단서: 반투명 원 위 카메라
              Positioned(
                right: 8,
                bottom: 8,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  child: IconButton(
                    key: const ValueKey('concert-photo-menu'),
                    tooltip: '사진 바꾸기·빼기',
                    onPressed: () => _showPhotoMenu(context, concert),
                    icon: const Icon(
                      CupertinoIcons.camera_fill,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.state,
    required this.album,
    required this.onTap,
  });

  final ConcertSong song;
  final UnlockState state;
  final Album? album;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sub = switch (state) {
      UnlockState.off => '연결된 앨범 없음',
      _ =>
        '${album?.title ?? song.link?.trackTitle ?? ''} · ${state == UnlockState.on ? '보관함' : '위시리스트'}',
    };
    return ListTile(
      key: ValueKey('song-${song.title}'),
      onTap: onTap,
      leading: SongStateBadge(
        state: state,
        coverPath: album?.imagePath,
        editions: album?.editions ?? const [],
      ),
      title: Text(
        song.title,
        style: TextStyle(color: state == UnlockState.off ? t.text2 : t.text1),
      ),
      subtitle: Text(sub),
      trailing: const Icon(CupertinoIcons.chevron_right, size: 18),
    );
  }
}

/// 곡의 수록 앨범: 내 앨범(보관함·위시리스트) + 다른 앨범(MusicBrainz).
/// 무엇을 사면 해금되는지 알려 준다(PRD 4.4).
Future<void> showSongAlbumsSheet(
  BuildContext context, {
  required Concert concert,
  required ConcertSong song,
  required SongIndex index,
}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _SongAlbumsSheet(
      concert: concert,
      song: song,
      mine: index.albumsFor(song.link?.trackTitle ?? song.title),
    ),
  );
}

class _SongAlbumsSheet extends StatefulWidget {
  const _SongAlbumsSheet({
    required this.concert,
    required this.song,
    required this.mine,
  });

  final Concert concert;
  final ConcertSong song;
  final List<Album> mine;

  @override
  State<_SongAlbumsSheet> createState() => _SongAlbumsSheetState();
}

class _SongAlbumsSheetState extends State<_SongAlbumsSheet> {
  late Future<List<RecordingRelease>> _others = _load();

  Future<List<RecordingRelease>> _load() =>
      context.read<MusicBrainzService?>()?.searchRecordingReleases(
        widget.song.link?.trackTitle ?? widget.song.title,
        artist: widget.concert.artist,
      ) ??
      Future.value(const []);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final mineTitles = widget.mine.map((a) => a.title.toLowerCase()).toSet();

    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼·마지막 줄이 깔리지 않게 한다
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              '${widget.song.title} 수록 앨범',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text('내 앨범', style: theme.textTheme.bodySmall),
            if (widget.mine.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('내 앨범 없음', style: TextStyle(color: t.text2)),
              ),
            for (final album in widget.mine)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(album.title),
                subtitle: Text(
                  '${album.format} · ${album.isWishlist ? '위시리스트' : '보관함'}',
                ),
                trailing: const Icon(CupertinoIcons.chevron_right, size: 18),
                onTap: () => Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (_) => DetailScreen(album: album),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text('다른 앨범(MusicBrainz)', style: theme.textTheme.bodySmall),
            FutureBuilder<List<RecordingRelease>>(
              future: _others,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  // 외부 조회 실패: 내 앨범은 그대로 보이고 다시 시도할 수 있다(PRD 8장)
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '다른 앨범을 불러오지 못했어요',
                      style: TextStyle(color: t.text2),
                    ),
                    trailing: TextButton(
                      onPressed: () => setState(() => _others = _load()),
                      child: const Text('다시 시도'),
                    ),
                  );
                }
                final others = snap.data!
                    .where((r) => !mineTitles.contains(r.title.toLowerCase()))
                    .toList();
                if (others.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '찾은 다른 앨범이 없어요',
                      style: TextStyle(color: t.text2),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in others)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(r.title),
                        subtitle: Text(
                          [
                            if (r.type.isNotEmpty) r.type,
                            if (r.date.length >= 4) r.date.substring(0, 4),
                          ].join(', '),
                        ),
                      ),
                    Text(
                      'MusicBrainz에 등록된 것만 보여 전체 목록이 아닐 수 있어요',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
