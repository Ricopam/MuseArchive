import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/concert_groups_viewmodel.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/large_title_scaffold.dart';
import 'concert_detail_screen.dart';
import 'song_match_screen.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/concert/concert_photo.dart';

/// 곡 목록을 외부에서 불러오는 방법 하나(setlist.fm·Spotify가 등록한다)
class SongSourceOption {
  const SongSourceOption({
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.load,
  });

  final String title;
  final String subtitle;
  final Widget leading;

  /// 불러온 곡과 출처. 사용자가 닫으면 null.
  final Future<ImportedSongs?> Function(
    BuildContext context, {
    required String artist,
    required String date,
  })
  load;
}

/// 외부에서 불러온 곡 목록과 출처(+ 알 수 있으면 공연 정보)
class ImportedSongs {
  const ImportedSongs({
    required this.titles,
    required this.source,
    this.sourceUrl,
    this.name,
    this.artist,
    this.date,
    this.venue,
  });

  final List<String> titles;
  final ConcertSource source;
  final String? sourceUrl;
  final String? name;
  final String? artist;
  final String? date;
  final String? venue;
}

/// 새 공연: 공연 정보·사진 → 곡 목록 채우기 → 곡 맞추기 → 저장(PRD 4.4)
class ConcertNewScreen extends StatefulWidget {
  const ConcertNewScreen({super.key, this.sources = const [], this.groupId});

  /// 직접 입력 외에 쓸 수 있는 불러오기(설정된 서비스만)
  final List<SongSourceOption> sources;

  /// 그룹 화면에서 열었으면 저장한 공연을 이 그룹에 바로 넣는다
  final String? groupId;

  @override
  State<ConcertNewScreen> createState() => _ConcertNewScreenState();
}

class _ConcertNewScreenState extends State<ConcertNewScreen> {
  final _name = TextEditingController();
  final _artist = TextEditingController();
  final _date = TextEditingController();
  final _venue = TextEditingController();
  String? _photoPath;
  String? _nameError;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _artist, _date, _venue]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked != null) setState(() => _photoPath = picked.path);
    } catch (e) {
      // 권한 거부·취소 등은 사진 없이 계속 진행할 수 있게 알리기만 한다
      debugPrint('공연 사진 선택 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('사진을 불러오지 못했어요. 권한을 확인해 주세요')),
        );
      }
    }
  }

  bool _checkName() {
    final empty = _name.text.trim().isEmpty;
    setState(() => _nameError = empty ? '공연 이름을 적어 주세요' : null);
    return !empty;
  }

  Future<void> _fillManually() async {
    if (!_checkName()) return;
    final text = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ManualSongsSheet(),
    );
    if (text == null) return;
    final songs = ConcertsViewModel.songsFromLines(text);
    if (songs.isEmpty) return;
    await _match(songs, ConcertSource.manual, null);
  }

  Future<void> _fillFrom(SongSourceOption option) async {
    final imported = await option.load(
      context,
      artist: _artist.text.trim(),
      date: _date.text.trim(),
    );
    if (imported == null || !mounted) return;
    // 불러온 공연 정보로 빈칸을 채운다(사용자가 적은 값은 그대로)
    void fill(TextEditingController c, String? v) {
      if (c.text.trim().isEmpty && v != null) c.text = v;
    }

    fill(_name, imported.name);
    fill(_artist, imported.artist);
    fill(_date, imported.date);
    fill(_venue, imported.venue);
    if (!_checkName()) return;
    await _match(
      ConcertsViewModel.songsFromLines(imported.titles.join('\n')),
      imported.source,
      imported.sourceUrl,
    );
  }

  Future<void> _match(
    List<ConcertSong> songs,
    ConcertSource source,
    String? sourceUrl,
  ) async {
    final concerts = context.read<ConcertsViewModel>();
    final albums = context.read<HomeViewModel>().allAlbums;
    final suggested = ConcertsViewModel.suggestLinks(
      songs,
      concerts.indexFor(albums),
    );
    final linked = await Navigator.push<List<ConcertSong>>(
      context,
      CupertinoPageRoute(builder: (_) => SongMatchScreen(songs: suggested)),
    );
    if (linked == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final concert = await concerts.create(
        name: _name.text,
        artist: _artist.text,
        date: _date.text,
        venue: _venue.text,
        songs: linked,
        source: source,
        sourceUrl: sourceUrl,
        photoSourcePath: _photoPath,
      );
      if (widget.groupId case final groupId?) {
        if (!mounted) return;
        await context.read<ConcertGroupsViewModel>().addConcert(
          groupId,
          concert.id,
        );
      }
      HapticService.success();
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        CupertinoPageRoute(
          builder: (_) =>
              ConcertDetailScreen(concertId: concert.id, justSaved: true),
        ),
      );
    } catch (e) {
      debugPrint('공연 저장 실패: $e');
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('공연을 저장하지 못했어요. 다시 시도해 주세요')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    Widget field(
      TextEditingController c,
      String label, {
      String? error,
      String? hint,
      Key? key,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: key,
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark),
          tooltip: '닫기',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('새 공연'),
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.pageX),
          children: [
            SectionBlock(
              title: '공연 정보',
              child: Column(
                children: [
                  field(
                    _name,
                    '공연 이름',
                    error: _nameError,
                    key: const ValueKey('concert-name'),
                  ),
                  field(_artist, '아티스트', key: const ValueKey('concert-artist')),
                  field(_date, '날짜', hint: '2026-04-05'),
                  field(_venue, '장소'),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      child: SizedBox.square(
                        dimension: 48,
                        child: _photoPath == null
                            ? ColoredBox(
                                color: t.line,
                                child: Icon(
                                  CupertinoIcons.photo,
                                  color: t.text2,
                                ),
                              )
                            : ConcertPhoto(path: _photoPath!),
                      ),
                    ),
                    title: const Text('공연 사진'),
                    subtitle: const Text('공연 카드와 저장 화면에 보여요'),
                    trailing: TextButton(
                      onPressed: _pickPhoto,
                      child: Text(_photoPath == null ? '고르기' : '바꾸기'),
                    ),
                  ),
                ],
              ),
            ),
            SectionBlock(
              title: '곡 목록 채우기',
              inCard: true,
              child: Column(
                children: [
                  for (final option in widget.sources) ...[
                    ListTile(
                      leading: option.leading,
                      title: Text(option.title),
                      subtitle: Text(option.subtitle),
                      trailing: const Icon(
                        CupertinoIcons.chevron_right,
                        size: 18,
                      ),
                      onTap: () => _fillFrom(option),
                    ),
                    const Divider(height: 0.5, indent: 72),
                  ],
                  ListTile(
                    key: const ValueKey('concert-manual'),
                    leading: Icon(
                      CupertinoIcons.list_bullet,
                      color: t.brandText,
                    ),
                    title: const Text('직접 입력'),
                    subtitle: const Text('곡을 한 줄씩 적어요'),
                    trailing: const Icon(
                      CupertinoIcons.chevron_right,
                      size: 18,
                    ),
                    onTap: _fillManually,
                  ),
                ],
              ),
            ),
            if (_busy)
              Center(child: Text('저장하는 중', style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

class _ManualSongsSheet extends StatefulWidget {
  const _ManualSongsSheet();

  @override
  State<_ManualSongsSheet> createState() => _ManualSongsSheetState();
}

class _ManualSongsSheetState extends State<_ManualSongsSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = ConcertsViewModel.songsFromLines(_text.text).length;
    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼·마지막 줄이 깔리지 않게 한다
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.pageX,
          0,
          AppSpacing.pageX,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.pageX,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('곡 직접 입력', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('manual-songs'),
              controller: _text,
              autofocus: true,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(hintText: '한 줄에 한 곡씩 적어 주세요'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('manual-songs-done'),
              onPressed: count == 0
                  ? null
                  : () => Navigator.pop(context, _text.text),
              child: Text(count == 0 ? '곡을 적어 주세요' : '$count곡으로 곡 맞추기'),
            ),
          ],
        ),
      ),
    );
  }
}
