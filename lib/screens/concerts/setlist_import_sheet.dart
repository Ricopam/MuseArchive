import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../services/setlist_fm_service.dart';
import '../../utils/design_system.dart';
import '../settings_screen.dart';
import 'concert_new_screen.dart';
import '../../widgets/app_sheet.dart';

/// 새 공연의 'setlist.fm에서 불러오기' 항목
SongSourceOption setlistFmOption(SetlistFmService service) => SongSourceOption(
  title: 'setlist.fm에서 불러오기',
  subtitle: '아티스트와 날짜로 찾아요',
  leading: Image.asset('assets/brand/setlistfm.png', width: 28, height: 28),
  load: (context, {required artist, required date}) =>
      showAppSheet<ImportedSongs>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SetlistImportSheet(
          service: service,
          initialArtist: artist,
          initialDate: date,
        ),
      ),
);

/// setlist.fm 검색 결과 시트: 아티스트·날짜로 찾고 하나를 골라 곡 목록을 불러온다.
class SetlistImportSheet extends StatefulWidget {
  const SetlistImportSheet({
    super.key,
    required this.service,
    required this.initialArtist,
    required this.initialDate,
  });

  final SetlistFmService service;
  final String initialArtist;
  final String initialDate;

  @override
  State<SetlistImportSheet> createState() => _SetlistImportSheetState();
}

class _SetlistImportSheetState extends State<SetlistImportSheet> {
  late final _artist = TextEditingController(text: widget.initialArtist);
  late final _date = TextEditingController(text: widget.initialDate);
  Future<List<SetlistSummary>>? _results;
  SetlistSummary? _picked;

  @override
  void initState() {
    super.initState();
    if (widget.initialArtist.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _artist.dispose();
    _date.dispose();
    super.dispose();
  }

  void _search() {
    setState(() {
      _picked = null;
      _results = widget.service.search(artist: _artist.text, date: _date.text);
    });
  }

  void _import() {
    final s = _picked!;
    HapticService.success();
    Navigator.pop(
      context,
      ImportedSongs(
        titles: s.songs,
        source: ConcertSource.setlistFm,
        sourceUrl: s.url,
        name: s.tour ?? '${s.artist} ${s.city} 공연'.trim(),
        artist: s.artist,
        date: s.date,
        venue: [s.venue, s.city].where((v) => v.isNotEmpty).join(', '),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼·마지막 줄이 깔리지 않게 한다
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('setlist.fm 검색 결과', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      key: const ValueKey('setlist-artist'),
                      controller: _artist,
                      decoration: const InputDecoration(hintText: '아티스트'),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _date,
                      decoration: const InputDecoration(hintText: '2026-04-05'),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('setlist-search'),
                    tooltip: '찾기',
                    icon: const Icon(CupertinoIcons.search),
                    onPressed: _search,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _results == null
                    ? _Hint('아티스트를 적고 찾기를 눌러 주세요', color: t.text2)
                    : FutureBuilder<List<SetlistSummary>>(
                        future: _results,
                        builder: (context, snap) {
                          if (snap.connectionState != ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (snap.hasError) return _error(context, snap.error);
                          final results = snap.data!;
                          if (results.isEmpty) {
                            return _Hint(
                              '찾는 공연이 없어요. 날짜를 비우고 찾거나 직접 입력으로 곡을 적을 수 있어요',
                              color: t.text2,
                            );
                          }
                          return RadioGroup<SetlistSummary>(
                            groupValue: _picked,
                            onChanged: (v) => setState(() => _picked = v),
                            child: ListView(
                              children: [
                                for (final s in results)
                                  RadioListTile<SetlistSummary>(
                                    value: s,
                                    activeColor: t.brand,
                                    title: Text('${s.artist} · ${s.date}'),
                                    subtitle: Text(
                                      '${[s.venue, s.city].where((v) => v.isNotEmpty).join(', ')} · ${s.songs.length}곡\n${s.songs.take(3).join(', ')}…',
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Text(
                '곡 목록은 setlist.fm에서 가져오며 출처 링크가 공연에 함께 저장돼요',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const ValueKey('setlist-import'),
                onPressed: _picked == null ? null : _import,
                child: const Text('이 셋리스트 불러오기'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 키 없음·키 오류는 설정으로, 네트워크·한도는 다시 시도로 안내한다(PRD 8장)
  Widget _error(BuildContext context, Object? error) {
    final e = error is SetlistFmException
        ? error
        : const SetlistFmException(SetlistFmErrorKind.network, '불러오지 못했어요');
    final goSettings =
        e.kind == SetlistFmErrorKind.missingKey ||
        e.kind == SetlistFmErrorKind.auth;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(e.message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        goSettings
            ? OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  CupertinoPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: const Text('설정으로 가기'),
              )
            : OutlinedButton(onPressed: _search, child: const Text('다시 시도')),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: color),
    ),
  );
}
