import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/common_widgets.dart';
import 'song_cover_picker.dart';

/// 곡 시트에서 결과 줄을 눌렀을 때 고르는 일
enum SongAlbumAction { wishlist, infoOnly }

/// 곡 정보 부제: '아티스트 · 연도 · {출처}에서 붙임'(직접 넣었으면 '직접 입력')
String songInfoSubtitle(SongInfo info) => [
  info.artist,
  info.year,
  info.from.isEmpty ? '직접 입력' : '${info.from}에서 붙임',
].where((s) => s.trim().isNotEmpty).join(' · ');

/// 곡 정보를 붙이거나 빼고, 곡 시트를 닫은 뒤 되돌리기 알림을 띄운다.
/// 알림이 닫히면 더는 쓰지 않는 표지 파일을 지운다(되돌렸으면 새 표지, 아니면 이전 표지).
Future<void> replaceSongInfoWithUndo(
  BuildContext sheetContext, {
  required String concertId,
  required String songId,
  required SongInfo? info,
  required String message,
}) async {
  final concerts = sheetContext.read<ConcertsViewModel>();
  final navigator = Navigator.of(sheetContext);
  final messenger = ScaffoldMessenger.of(sheetContext);
  final sheet = ModalRoute.of(sheetContext);
  HapticService.lightTap();
  final previous = await concerts.setSongInfo(concertId, songId, info);
  // 연달아 누른 두 번째 호출 등 바뀐 것이 없으면 알리지 않는다
  if (previous == info) return;
  // 알림 띠는 시트 뒤에 가려지므로 시트를 닫고 공연 화면에서 알린다.
  // 저장하는 사이 시트가 이미 닫혔으면 아래 공연 화면을 닫지 않게 건너뛴다
  if (sheet?.isCurrent ?? false) navigator.pop();
  var undone = false;
  final controller = showUndoSnackBar(
    messenger,
    message: message,
    onUndo: () {
      // 그 뒤에 다시 바뀌었으면(다른 알림의 되돌리기 등) 지금 값을 덮지 않는다
      if (concerts.songInfoOf(concertId, songId) != info) return;
      undone = true;
      concerts.setSongInfo(concertId, songId, previous);
    },
  );
  await controller.closed;
  // 쓰지 않게 된 쪽의 표지만 지운다(지금 저장된 곡 정보가 쓰는 표지는 남긴다)
  await concerts.discardSongCover(
    undone ? info : previous,
    current: concerts.songInfoOf(concertId, songId),
  );
}

/// 곡 시트 맨 위 '곡 정보': 붙인 정보가 없으면 직접 입력을, 있으면 표지 바꾸기·고치기·빼기를 둔다
class SongInfoSection extends StatelessWidget {
  const SongInfoSection({super.key, required this.concert, required this.song});

  final Concert concert;
  final ConcertSong song;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    // 시트를 연 뒤 바뀐 곡 정보(표지 바꾸기·고치기)를 바로 보인다
    final current = context
        .watch<ConcertsViewModel>()
        .byId(concert.id)
        ?.songs
        .where((s) => s.id == song.id)
        .firstOrNull;
    final info = current?.info;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text('곡 정보', style: theme.textTheme.bodySmall),
        ),
        if (info == null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('붙인 곡 정보 없음', style: TextStyle(color: t.text2)),
            subtitle: const Text('아래 결과에서 고르거나 직접 넣으면 표지와 앨범 정보가 보여요'),
            trailing: TextButton(
              key: const ValueKey('song-info-manual'),
              onPressed: () => _enterManually(context),
              child: const Text('직접 입력'),
            ),
          )
        else ...[
          ListTile(
            key: const ValueKey('song-info-attached'),
            contentPadding: EdgeInsets.zero,
            leading: InfoCoverThumb(cover: info.cover),
            title: Text(
              info.album,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(songInfoSubtitle(info)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ActionChip(
                key: const ValueKey('song-info-cover'),
                label: const Text('표지 바꾸기'),
                onPressed: () => _changeCover(context, info),
              ),
              ActionChip(
                key: const ValueKey('song-info-edit'),
                label: const Text('정보 고치기'),
                onPressed: () => _edit(context, info),
              ),
              ActionChip(
                key: const ValueKey('song-info-remove'),
                label: Text('곡 정보 빼기', style: TextStyle(color: t.danger)),
                onPressed: () => replaceSongInfoWithUndo(
                  context,
                  concertId: concert.id,
                  songId: song.id,
                  info: null,
                  message: '${song.title}의 곡 정보를 뺐어요',
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _enterManually(BuildContext context) async {
    final concerts = context.read<ConcertsViewModel>();
    final info = await showSongInfoForm(
      context,
      songTitle: song.title,
      defaultArtist: concert.artist,
    );
    if (info == null) return;
    // 폼이 닫히는 사이 시트가 사라졌으면 복사해 둔 표지를 남기지 않는다
    if (!context.mounted) return concerts.discardCoverCopy(info.cover);
    await replaceSongInfoWithUndo(
      context,
      concertId: concert.id,
      songId: song.id,
      info: info,
      message: '${song.title}에 곡 정보를 붙였어요',
    );
  }

  Future<void> _edit(BuildContext context, SongInfo info) async {
    final next = await showSongInfoForm(
      context,
      songTitle: song.title,
      defaultArtist: concert.artist,
      initial: info,
    );
    if (next == null || !context.mounted) return;
    await _update(context, next);
  }

  Future<void> _changeCover(BuildContext context, SongInfo info) async {
    final pick = await showSongCoverMenu(
      context,
      artist: info.artist,
      album: info.album,
      hasCover: info.hasCover,
    );
    if (pick == null || !context.mounted) return;
    final concerts = context.read<ConcertsViewModel>();
    try {
      final cover = pick.fromGallery
          ? await concerts.persistSongCover(pick.path)
          : pick.path;
      // 복사하는 사이 시트가 닫혔으면 사본을 남기지 않는다
      if (!context.mounted) {
        await concerts.discardCoverCopy(cover);
        return;
      }
      await _update(context, info.withCover(cover));
    } catch (e) {
      debugPrint('곡 표지 저장 실패: $e');
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            content: const Text('표지를 바꾸지 못했어요. 다시 시도해 주세요'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('확인'),
              ),
            ],
          ),
        );
      }
    }
  }

  /// 시트를 연 채로 고친다(눈앞에서 바뀌므로 되돌리기 알림 없이 이전 표지 파일만 정리)
  Future<void> _update(BuildContext context, SongInfo next) async {
    final concerts = context.read<ConcertsViewModel>();
    HapticService.lightTap();
    final previous = await concerts.setSongInfo(concert.id, song.id, next);
    await concerts.discardSongCover(previous, current: next);
  }
}

/// 결과 줄을 누르면 뜨는 선택: 위시리스트에 담기 또는 곡 정보로만 붙이기
Future<SongAlbumAction?> showSongAlbumChoice(
  BuildContext context, {
  required SongInfo info,
}) {
  HapticService.lightTap();
  return showAppSheet<SongAlbumAction>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: InfoCoverThumb(cover: info.cover),
          title: Text(info.album, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              info.artist,
              info.year,
              info.from,
            ].where((s) => s.trim().isNotEmpty).join(' · '),
          ),
        ),
        const Divider(height: 1),
        ListTile(
          key: const ValueKey('song-pick-wishlist'),
          leading: const Icon(CupertinoIcons.heart),
          title: const Text('위시리스트에 담기'),
          subtitle: const Text('앨범이 위시리스트에 들어가고 이 곡이 반쯤 켜져요'),
          onTap: () => Navigator.pop(sheet, SongAlbumAction.wishlist),
        ),
        ListTile(
          key: const ValueKey('song-pick-info'),
          leading: const Icon(CupertinoIcons.music_note),
          title: const Text('곡 정보로만 붙이기'),
          subtitle: const Text('표지와 앨범 정보만 이 곡에 보여요. 곡은 꺼진 채로 남아요'),
          onTap: () => Navigator.pop(sheet, SongAlbumAction.infoOnly),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton(
            onPressed: () => Navigator.pop(sheet),
            child: const Text('취소'),
          ),
        ),
      ],
    ),
  );
}

/// 곡 정보 직접 입력·고치기 시트. 저장하면 사진 보관함 표지를 앱 폴더로 복사한 곡 정보를 돌려준다.
Future<SongInfo?> showSongInfoForm(
  BuildContext context, {
  required String songTitle,
  required String defaultArtist,
  SongInfo? initial,
}) => showAppSheet<SongInfo>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _SongInfoForm(
    songTitle: songTitle,
    defaultArtist: defaultArtist,
    initial: initial,
  ),
);

class _SongInfoForm extends StatefulWidget {
  const _SongInfoForm({
    required this.songTitle,
    required this.defaultArtist,
    this.initial,
  });

  final String songTitle;
  final String defaultArtist;
  final SongInfo? initial;

  @override
  State<_SongInfoForm> createState() => _SongInfoFormState();
}

class _SongInfoFormState extends State<_SongInfoForm> {
  late final _album = TextEditingController(text: widget.initial?.album);
  late final _artist = TextEditingController(
    text: widget.initial?.artist ?? widget.defaultArtist,
  );
  late final _year = TextEditingController(text: widget.initial?.year);

  /// 지금 보이는 표지(이미지 주소·저장된 사진 경로·아직 복사 전 사진 경로)
  late String _cover = widget.initial?.cover ?? '';

  /// [_cover]가 사진 보관함에서 막 고른 원본인지(저장할 때만 앱 폴더로 복사해 취소 시 파일이 남지 않게 한다)
  bool _coverIsPending = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _album.addListener(_onAlbumChanged);
  }

  void _onAlbumChanged() => setState(() {});

  @override
  void dispose() {
    _album.dispose();
    _artist.dispose();
    _year.dispose();
    super.dispose();
  }

  bool get _canSave => _album.text.trim().isNotEmpty && !_saving;

  /// 앨범 이름·아티스트를 그대로 두었으면 붙인 곳(출처) 표시를 유지한다
  bool get _keepsSource =>
      widget.initial != null &&
      _album.text.trim() == widget.initial!.album &&
      _artist.text.trim() == widget.initial!.artist;

  Future<void> _pickCover() async {
    final pick = await showSongCoverMenu(
      context,
      artist: _artist.text,
      album: _album.text,
      hasCover: _cover.isNotEmpty,
    );
    if (pick == null || !mounted) return;
    setState(() {
      _cover = pick.path;
      _coverIsPending = pick.fromGallery;
    });
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final concerts = context.read<ConcertsViewModel>();
    try {
      final cover = _coverIsPending
          ? await concerts.persistSongCover(_cover)
          : _cover;
      if (!mounted) {
        // 복사하는 사이 폼이 닫혔으면 사본을 남기지 않는다
        if (_coverIsPending) await concerts.discardCoverCopy(cover);
        return;
      }
      Navigator.pop(
        context,
        SongInfo(
          album: _album.text.trim(),
          artist: _artist.text.trim(),
          year: _year.text.trim(),
          cover: cover,
          from: _keepsSource ? widget.initial!.from : '',
        ),
      );
    } catch (e) {
      debugPrint('곡 정보 표지 저장 실패: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          content: const Text('표지 사진을 저장하지 못했어요. 다른 사진을 골라 주세요'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              headingLevel: 2,
              child: Text(
                '${widget.songTitle} 곡 정보',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: InfoCoverThumb(cover: _cover, size: 56),
              title: const Text('표지 사진'),
              subtitle: const Text('사진 보관함·Spotify·Discogs에서 골라요'),
              trailing: TextButton(
                key: const ValueKey('song-info-form-cover'),
                onPressed: _saving ? null : _pickCover,
                child: const Text('고르기'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('song-info-form-album'),
              controller: _album,
              autofocus: widget.initial == null,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '앨범 이름'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('song-info-form-artist'),
              controller: _artist,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: '아티스트'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('song-info-form-year'),
              controller: _year,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(labelText: '발매 연도'),
            ),
            const SizedBox(height: 12),
            Text(
              '보관함·위시리스트에는 들어가지 않아 곡은 꺼진 채로 남아요',
              style: theme.textTheme.bodySmall?.copyWith(color: t.text2),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('song-info-form-save'),
              onPressed: _canSave ? _save : null,
              child: const Text('저장'),
            ),
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('취소'),
            ),
          ],
        ),
      ),
    );
  }
}
