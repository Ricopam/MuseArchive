import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../services/spotify_playlist_service.dart';
import '../../utils/design_system.dart';
import '../settings_screen.dart';
import 'concert_new_screen.dart';
import '../../widgets/app_sheet.dart';

/// 새 공연의 'Spotify 플레이리스트 링크' 항목
SongSourceOption spotifyOption(SpotifyPlaylistService service) =>
    SongSourceOption(
      title: 'Spotify 플레이리스트 링크',
      subtitle: '내가 만든 플레이리스트만 가져와요',
      leading: const Icon(
        CupertinoIcons.music_note_list,
        color: AppBrandColors.spotify,
      ),
      load: (context, {required artist, required date}) =>
          showAppSheet<ImportedSongs>(
            context: context,
            isScrollControlled: true,
            builder: (_) => SpotifyImportSheet(service: service),
          ),
    );

/// 링크를 붙여 내 플레이리스트의 곡을 불러온다. 로그인이 필요하면 먼저 로그인한다.
class SpotifyImportSheet extends StatefulWidget {
  const SpotifyImportSheet({super.key, required this.service});
  final SpotifyPlaylistService service;

  @override
  State<SpotifyImportSheet> createState() => _SpotifyImportSheetState();
}

class _SpotifyImportSheetState extends State<SpotifyImportSheet> {
  final _link = TextEditingController();
  bool _busy = false;
  SpotifyImportException? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on SpotifyImportException catch (e) {
      if (mounted) setState(() => _error = e);
    } on Object catch (e) {
      // 예상 못 한 오류도 화면에 남겨 다시 시도할 수 있게 한다
      debugPrint('Spotify 불러오기 실패: $e');
      if (mounted) {
        setState(
          () => _error = const SpotifyImportException(
            SpotifyImportErrorKind.network,
            '불러오지 못했어요. 다시 시도해 주세요',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() => _run(() async {
    final playlist = await widget.service.fetch(_link.text);
    if (!mounted) return;
    HapticService.success();
    Navigator.pop(
      context,
      ImportedSongs(
        titles: playlist.titles,
        source: ConcertSource.spotify,
        name: playlist.name,
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final error = _error;
    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼·마지막 줄이 깔리지 않게 한다
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Spotify 플레이리스트 불러오기', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '내가 만들었거나 공동 편집하는 플레이리스트만 곡을 읽을 수 있어요(Spotify 규칙).',
              style: theme.textTheme.bodyMedium?.copyWith(color: t.text2),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('spotify-link'),
              controller: _link,
              decoration: const InputDecoration(
                hintText: 'https://open.spotify.com/playlist/…',
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error.message,
                key: const ValueKey('spotify-error'),
                style: theme.textTheme.bodyMedium?.copyWith(color: t.danger),
              ),
              if (error.kind == SpotifyImportErrorKind.missingClientId)
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    CupertinoPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                  child: const Text('설정으로 가기'),
                ),
              if (error.kind == SpotifyImportErrorKind.needsLogin)
                OutlinedButton(
                  key: const ValueKey('spotify-login'),
                  onPressed: _busy ? null : () => _run(widget.service.login),
                  child: const Text('Spotify로 로그인'),
                ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('spotify-import'),
              onPressed: _busy ? null : _import,
              child: Text(_busy ? '불러오는 중' : '불러오기'),
            ),
          ],
        ),
      ),
    );
  }
}
