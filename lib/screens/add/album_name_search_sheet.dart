import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/discogs_service.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_form_viewmodel.dart';
import '../../viewmodels/album_name_search_viewmodel.dart';
import '../settings/discogs_token_help.dart';
import '../../widgets/app_sheet.dart';

/// 이름으로 찾기 시트를 닫은 이유
sealed class AlbumSearchOutcome {
  const AlbumSearchOutcome();
}

/// 결과 하나를 골랐다(양식을 그 정보로 채운다)
class AlbumSearchPicked extends AlbumSearchOutcome {
  const AlbumSearchPicked(this.source, this.id, this.title);
  final AlbumSearchSource source;
  final Object id;
  final String title;
}

/// Discogs 토큰을 넣으러 간다(시트를 닫고 토큰 시트를 연 뒤 같은 검색어로 돌아온다)
class AlbumSearchNeedsToken extends AlbumSearchOutcome {
  const AlbumSearchNeedsToken(this.query);
  final String query;
}

/// 시안 add-album-search: 검색칸 하나로 Discogs·VocaDB·MusicBrainz를 함께 찾고,
/// 찾을 곳 칩으로 한 출처만 볼 수 있다. 결과는 고정 순서의 출처별 묶음으로 보인다.
/// [initialArtist]·[initialTitle]은 양식에서 채워 온 값: 검색어를 고치지 않았으면 MusicBrainz에 나눠서 보낸다.
Future<AlbumSearchOutcome?> showAlbumNameSearchSheet(
  BuildContext context, {
  required String initialQuery,
  required AlbumFormViewModel form,
  String? initialArtist,
  String? initialTitle,
}) {
  return showAppSheet<AlbumSearchOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: _AlbumNameSearchSheet(
        initialQuery: initialQuery,
        form: form,
        musicBrainzFieldQuery: AlbumFormViewModel.musicBrainzFieldQuery(
          artist: initialArtist,
          title: initialTitle,
        ),
      ),
    ),
  );
}

class _AlbumNameSearchSheet extends StatefulWidget {
  const _AlbumNameSearchSheet({
    required this.initialQuery,
    required this.form,
    this.musicBrainzFieldQuery,
  });

  final String initialQuery;
  final AlbumFormViewModel form;

  /// 양식 값 그대로 찾을 때 MusicBrainz에 보낼 나눈 검색어
  final String? musicBrainzFieldQuery;

  @override
  State<_AlbumNameSearchSheet> createState() => _AlbumNameSearchSheetState();
}

class _AlbumNameSearchSheetState extends State<_AlbumNameSearchSheet> {
  /// 전체 보기에서 출처마다 먼저 보이는 결과 수(나머지는 더 보기)
  static const int _previewCount = 2;

  late final TextEditingController _query = TextEditingController(
    text: widget.initialQuery,
  );
  final _queryFocus = FocusNode(debugLabel: '이름 검색칸');
  late final AlbumNameSearchViewModel _search = AlbumNameSearchViewModel(
    searchers: {
      AlbumSearchSource.discogs: widget.form.findOnDiscogs,
      AlbumSearchSource.vocadb: widget.form.findOnVocadb,
      AlbumSearchSource.musicBrainz: (query) => widget.form.findOnMusicBrainz(
        query == widget.initialQuery.trim()
            ? widget.musicBrainzFieldQuery ?? query
            : query,
      ),
    },
    hasDiscogsToken: widget.form.hasDiscogsToken,
    describeError: AlbumFormViewModel.describeSearchError,
    isTokenError: AlbumFormViewModel.isSearchTokenError,
  );

  /// 출처 묶음 제목. 다시 시도를 누르면 사라질 버튼 대신 여기에 포커스를 둬
  /// 화면 읽기가 검색칸 같은 엉뚱한 곳으로 튀지 않게 한다(키보드 Tab 이동에서는 건너뛴다).
  final Map<AlbumSearchSource, FocusNode> _headerFocus = {
    for (final source in AlbumSearchSource.values)
      source: FocusNode(debugLabel: '${source.label} 결과', skipTraversal: true),
  };

  @override
  void initState() {
    super.initState();
    // 채워진 이름이 있으면 열자마자 찾는다
    _search.search(_query.text);
  }

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    _search.dispose();
    for (final node in _headerFocus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _submit(String value) {
    FocusScope.of(context).unfocus();
    _search.search(value);
  }

  void _pick(AlbumSearchSource source, Map<String, dynamic> result) {
    final id = result['id'];
    if (id == null) return;
    HapticService.lightTap();
    Navigator.pop(
      context,
      AlbumSearchPicked(source, id as Object, '${result['title'] ?? ''}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _search,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.pageX, 8, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('이름으로 찾기', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: '닫기',
                  icon: const Icon(CupertinoIcons.xmark),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageX),
            child: CupertinoSearchTextField(
              key: const ValueKey('name-search-field'),
              controller: _query,
              focusNode: _queryFocus,
              placeholder: '앨범 제목·아티스트',
              onSubmitted: _submit,
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: 12),
          _ScopeChips(search: _search),
          const SizedBox(height: 4),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageX,
                8,
                AppSpacing.pageX,
                AppSpacing.blockPad,
              ),
              children: [
                if (_search.query.isEmpty)
                  Text(
                    '앨범 제목이나 아티스트를 적고 키보드의 검색을 눌러 주세요',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.tokens.text2,
                    ),
                  )
                else
                  for (final source in _search.visibleSources)
                    ..._sourceSection(context, source),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _sourceSection(BuildContext context, AlbumSearchSource source) {
    final theme = Theme.of(context);
    final state = _search.stateOf(source);
    final count = _search.countOf(source);
    final isAll = _search.scope == null;
    final shown = isAll
        ? state.results.take(_previewCount).toList()
        : state.results;
    final hidden = state.results.length - shown.length;

    return [
      Padding(
        key: ValueKey('search-header-${source.name}'),
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Focus(
          focusNode: _headerFocus[source],
          child: Semantics(
            header: true,
            headingLevel: 2,
            // 결과가 오면 '· N건'이 붙는 것을 화면 읽기가 알린다(실패·0건은 아래 안내가 알린다)
            liveRegion: (count ?? 0) > 0,
            child: Text(
              count == null ? source.label : '${source.label} · $count건',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
      ),
      ...switch (state.status) {
        SourceStatus.idle || SourceStatus.loading => [
          _StatusLine(
            key: ValueKey('search-loading-${source.name}'),
            leading: const CupertinoActivityIndicator(),
            text: '${source.label}에서 찾는 중…',
          ),
        ],
        SourceStatus.failed => [
          _NoticeBox(
            key: ValueKey('search-failed-${source.name}'),
            isError: true,
            text: '${source.label}를 불러오지 못했어요',
            detail: state.message,
            actionLabel: '다시 시도',
            onAction: () {
              // 입력 중이면 키보드를 내리지 않게 검색칸 포커스는 그대로 둔다
              if (!_queryFocus.hasFocus) _headerFocus[source]!.requestFocus();
              _search.retry(source);
            },
          ),
        ],
        SourceStatus.needsToken => [
          _NoticeBox(
            key: const ValueKey('search-needs-token'),
            isError: state.isTokenRejected,
            text: state.isTokenRejected
                ? 'Discogs 토큰이 맞지 않아요'
                : 'Discogs는 토큰을 넣어야 찾을 수 있어요',
            actionLabel: state.isTokenRejected ? '토큰 고치기' : '토큰 넣기',
            onAction: () =>
                Navigator.pop(context, AlbumSearchNeedsToken(_search.query)),
          ),
        ],
        SourceStatus.done when state.results.isEmpty => [
          _StatusLine(
            key: ValueKey('search-empty-${source.name}'),
            text: '${source.label}에는 맞는 앨범이 없어요. ${_emptyTip(source)}',
          ),
        ],
        SourceStatus.done => [
          for (final result in shown)
            _ResultRow(
              source: source,
              result: result,
              onTap: () => _pick(source, result),
            ),
          if (hidden > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: ValueKey('search-more-${source.name}'),
                onPressed: () => _search.selectScope(source),
                child: Text('${source.label} 결과 $hidden건 더 보기'),
              ),
            ),
        ],
      },
    ];
  }

  static String _emptyTip(AlbumSearchSource source) => switch (source) {
    AlbumSearchSource.vocadb => '원제(일본어·영어)로 바꿔 보세요.',
    AlbumSearchSource.musicBrainz => '아티스트를 빼고 제목만으로 찾아 보세요.',
    AlbumSearchSource.discogs => '철자를 바꾸거나 제목만으로 찾아 보세요.',
  };
}

/// 찾을 곳: 개수가 붙은 가로 칩(글자를 키워도 단어가 끊기지 않게 옆으로 넘긴다)
class _ScopeChips extends StatelessWidget {
  const _ScopeChips({required this.search});

  final AlbumNameSearchViewModel search;

  @override
  Widget build(BuildContext context) {
    String label(String name, int? count) =>
        count == null ? name : '$name $count';

    Widget chip(AlbumSearchSource? scope, String text) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: ValueKey('search-scope-${scope?.name ?? 'all'}'),
        label: Text(text),
        selected: search.scope == scope,
        onSelected: (_) {
          HapticService.selection();
          search.selectScope(scope);
        },
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageX),
      child: Row(
        children: [
          chip(null, label('전체', search.totalCount)),
          for (final source in AlbumSearchSource.values)
            chip(source, label(source.label, search.countOf(source))),
        ],
      ),
    );
  }
}

/// 결과 한 줄: 누르면 하위 화면이 아니라 양식을 채우므로 꺾쇠를 두지 않는다
class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.source,
    required this.result,
    required this.onTap,
  });

  final AlbumSearchSource source;
  final Map<String, dynamic> result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final title = '${result['title'] ?? ''}';
    final trackCount = result['trackCount'];
    // 같은 제목이 여럿일 때 판을 가를 수 있게 국가·곡 수·카탈로그 번호까지 보인다
    final sub = [
      result['artist'],
      result['year'],
      result['format'],
      result['country'],
      if (trackCount is int && trackCount > 0) '$trackCount곡',
      result['catalogNumber'],
    ].map((v) => '${v ?? ''}'.trim()).where((v) => v.isNotEmpty).join(' · ');
    final thumb = '${result['thumb'] ?? ''}';

    return Semantics(
      label: [
        '${source.label}의 $title',
        if (sub.isNotEmpty) sub,
        '이 정보로 채우기',
      ].join(', '),
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: ListTile(
        key: ValueKey('search-result-${source.name}-${result['id']}'),
        contentPadding: EdgeInsets.zero,
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.small),
          child: SizedBox.square(
            dimension: 48,
            child: thumb.startsWith('http')
                ? Image.network(
                    thumb,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder(t),
                  )
                : _placeholder(t),
          ),
        ),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: sub.isEmpty
            ? null
            : Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  static Widget _placeholder(AppTokens t) => ColoredBox(
    color: t.line,
    child: Icon(CupertinoIcons.music_albums, color: t.text2, size: 22),
  );
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({super.key, required this.text, this.leading});

  final String text;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: context.tokens.text2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 출처 하나의 실패(빨강)·준비 안 됨(중립) 안내와 다음 행동 버튼
class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    super.key,
    required this.isError,
    required this.text,
    required this.actionLabel,
    required this.onAction,
    this.detail,
  });

  final bool isError;
  final String text;
  final String? detail;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final color = isError ? t.danger : t.text1;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: isError ? t.dangerTint : t.fill,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Row(
          children: [
            Icon(
              CupertinoIcons.exclamationmark_triangle,
              size: 18,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(color: color),
                  ),
                  if (detail != null)
                    Text(detail!, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

/// 시안 add-album-search--token: Discogs 토큰을 넣고 저장하면 true(검색 시트로 돌아가 다시 찾는다)
Future<bool> showDiscogsTokenSheet(BuildContext context) async {
  final saved = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _DiscogsTokenSheet(),
  );
  return saved ?? false;
}

class _DiscogsTokenSheet extends StatefulWidget {
  const _DiscogsTokenSheet();

  @override
  State<_DiscogsTokenSheet> createState() => _DiscogsTokenSheetState();
}

class _DiscogsTokenSheetState extends State<_DiscogsTokenSheet> {
  final _token = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_token.text.trim().isEmpty) {
      setState(() => _error = '토큰을 적어 주세요');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await DiscogsService.saveApiToken(_token.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Discogs 토큰 저장 실패: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '토큰을 저장하지 못했어요. 다시 시도해 주세요';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageX,
        8,
        AppSpacing.pageX,
        AppSpacing.blockPad + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Discogs', style: theme.textTheme.titleLarge),
              ),
              IconButton(
                tooltip: '닫기',
                icon: const Icon(CupertinoIcons.xmark),
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
          Text(
            '토큰을 저장하면 같은 이름으로 Discogs에서도 바로 찾아요.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.tokens.text2,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('discogs-token-field'),
            controller: _token,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Discogs API 토큰',
              hintText: '토큰을 입력하세요',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => showDiscogsTokenHelp(context),
              child: const Text('토큰은 어디서 받나요?'),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('저장하고 다시 찾기'),
          ),
        ],
      ),
    );
  }
}
