import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../services/artist_photo_search.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/artist_viewmodel.dart';
import '../../widgets/app_sheet.dart';

/// 사진 바꾸기(시안 artist-photo-find): 이름으로 VocaDB·Deezer 후보를 찾아 고르거나,
/// 갤러리에서 고르거나, 지금 사진을 지운다.
Future<void> showArtistPhotoSheet(
  BuildContext context,
  ArtistViewModel viewModel, {
  required VoidCallback onChanged,
}) {
  // 시트는 화면 위 다른 경로라 위쪽 Provider를 직접 넘긴다
  final search = context.read<ArtistPhotoSearch?>();
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ArtistPhotoSheet(
      viewModel: viewModel,
      search: search,
      onChanged: onChanged,
      host: context,
    ),
  );
}

/// 출처 하나의 검색 상태: 불러오는 중 · 후보 · 실패
class _SourceResult {
  const _SourceResult.loading() : items = const [], error = null, done = false;
  const _SourceResult.items(this.items) : error = null, done = true;
  const _SourceResult.failed(String this.error) : items = const [], done = true;

  final List<ArtistPhotoCandidate> items;
  final String? error;
  final bool done;
}

class ArtistPhotoSheet extends StatefulWidget {
  const ArtistPhotoSheet({
    super.key,
    required this.viewModel,
    required this.search,
    required this.onChanged,
    required this.host,
  });

  final ArtistViewModel viewModel;

  /// 없으면(테스트·오프라인 구성) 갤러리·지우기만 보인다
  final ArtistPhotoSearch? search;
  final VoidCallback onChanged;

  /// 시트를 연 화면: 시트가 닫힌 뒤에도 갤러리 저장 결과를 반영한다
  final BuildContext host;

  @override
  State<ArtistPhotoSheet> createState() => _ArtistPhotoSheetState();
}

class _ArtistPhotoSheetState extends State<ArtistPhotoSheet> {
  late final _query = TextEditingController(
    text: widget.viewModel.currentArtist?.name ?? '',
  );
  final _results = <ArtistPhotoSource, _SourceResult>{};
  ArtistPhotoCandidate? _selected;
  bool _applying = false;
  String? _applyError;

  /// 이름을 바꿔 다시 찾으면 늦게 온 이전 결과를 버린다
  int _generation = 0;

  /// 마지막으로 찾은 이름: 출처별 다시 시도도 같은 이름으로 찾는다
  String _searchedName = '';

  @override
  void initState() {
    super.initState();
    _searchAll();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _searchAll() {
    if (widget.search == null) return;
    _generation++;
    _searchedName = _query.text;
    setState(() {
      _selected = null;
      _applyError = null;
    });
    for (final source in ArtistPhotoSource.values) {
      _searchOne(source);
    }
  }

  Future<void> _searchOne(ArtistPhotoSource source) async {
    final generation = _generation;
    setState(() => _results[source] = const _SourceResult.loading());
    _SourceResult result;
    try {
      result = _SourceResult.items(
        await widget.search!.search(source, _searchedName),
      );
    } on ArtistPhotoSearchException catch (e) {
      result = _SourceResult.failed(e.message);
    }
    if (!mounted || generation != _generation) return;
    setState(() => _results[source] = result);
  }

  Future<void> _apply() async {
    final candidate = _selected;
    if (candidate == null) return;
    setState(() {
      _applying = true;
      _applyError = null;
    });
    File? temp;
    try {
      temp = await widget.search!.download(candidate);
      await widget.viewModel.updateArtistImage(temp.path);
      HapticService.success();
      if (mounted) Navigator.pop(context);
      if (widget.host.mounted) widget.onChanged();
    } on ArtistPhotoSearchException catch (e) {
      if (mounted) setState(() => _applyError = e.message);
    } finally {
      // 저장소가 앱 폴더로 복사했으므로 임시 파일은 지운다.
      // 저장이 실패하면 상세 화면의 다시 시도가 이 파일을 다시 쓰므로 남긴다.
      final saved = !widget.viewModel.imageSaveFailed;
      if (saved && temp != null && await temp.exists()) await temp.delete();
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _pickFromGallery() async {
    HapticService.selection();
    Navigator.pop(context);
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    await widget.viewModel.updateArtistImage(picked.path);
    // 저장을 기다리는 동안 화면이 닫혔으면 요약을 새로 만들지 않는다
    if (widget.host.mounted) widget.onChanged();
  }

  Future<void> _clear() async {
    HapticService.warning();
    Navigator.pop(context);
    await widget.viewModel.updateArtistImage(null);
    if (widget.host.mounted) widget.onChanged();
  }

  bool get _hasCandidates => _results.values.any((r) => r.items.isNotEmpty);

  bool get _foundNothing =>
      widget.search != null &&
      _results.length == ArtistPhotoSource.values.length &&
      _results.values.every((r) => r.done && r.error == null) &&
      !_hasCandidates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final hasImage = widget.viewModel.currentArtist?.imagePath != null;
    final canSearch = widget.search != null;

    return SafeArea(
      // 시스템 내비게이션 바 밑으로 버튼이 깔리지 않게 한다
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageX,
                ),
                child: Text('사진 바꾸기', style: theme.textTheme.titleMedium),
              ),
              if (canSearch)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageX,
                      12,
                      AppSpacing.pageX,
                      8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const ValueKey('photo-query'),
                          controller: _query,
                          enabled: !_applying,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _searchAll(),
                          decoration: InputDecoration(
                            labelText: '찾을 이름',
                            helperText: '못 찾으면 영어·일본어 이름으로 바꿔 찾아 보세요',
                            suffixIcon: IconButton(
                              tooltip: '찾기',
                              icon: const Icon(CupertinoIcons.search),
                              onPressed: _applying ? null : _searchAll,
                            ),
                          ),
                        ),
                        for (final source in ArtistPhotoSource.values)
                          if (_results[source] case final result?)
                            _SourceSection(
                              source: source,
                              result: result,
                              selected: _selected,
                              onSelect: (c) {
                                HapticService.selection();
                                setState(() => _selected = c);
                              },
                              onRetry: () => _searchOne(source),
                            ),
                        if (_foundNothing)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Column(
                              children: [
                                Text(
                                  '사진을 찾지 못했어요',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'VocaDB와 Deezer에 이 이름이 없어요. '
                                  '다른 표기로 찾거나 갤러리에서 골라 주세요.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: t.text2),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageX,
                  8,
                  AppSpacing.pageX,
                  AppSpacing.pageX,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_applyError case final error?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '$error. 다른 사진을 고르거나 다시 눌러 주세요.',
                          key: const ValueKey('photo-apply-error'),
                          style: TextStyle(color: t.danger),
                        ),
                      ),
                    if (canSearch)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '고른 사진은 휴대폰에 저장돼요. 사진 저작권은 각 출처에 있어요.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: t.text2,
                          ),
                        ),
                      ),
                    if (_hasCandidates) ...[
                      FilledButton(
                        key: const ValueKey('photo-apply'),
                        onPressed: _selected == null || _applying
                            ? null
                            : _apply,
                        child: _applying
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('이 사진으로 바꾸기'),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: _applying ? null : _pickFromGallery,
                        child: const Text('갤러리에서 고르기'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: _applying ? null : _pickFromGallery,
                        child: const Text('갤러리에서 고르기'),
                      ),
                    if (hasImage)
                      TextButton(
                        onPressed: _applying ? null : _clear,
                        style: TextButton.styleFrom(foregroundColor: t.danger),
                        child: const Text('사진 지우기'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 출처 하나: 이름표 + 3칸 후보 격자(불러오는 중·실패·후보)
class _SourceSection extends StatelessWidget {
  const _SourceSection({
    required this.source,
    required this.result,
    required this.selected,
    required this.onSelect,
    required this.onRetry,
  });

  final ArtistPhotoSource source;
  final _SourceResult result;
  final ArtistPhotoCandidate? selected;
  final ValueChanged<ArtistPhotoCandidate> onSelect;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final label = Theme.of(
      context,
    ).textTheme.labelLarge?.copyWith(color: t.text2);
    // 다 불러왔는데 후보가 없는 출처는 숨긴다(둘 다 없으면 '찾지 못했어요')
    if (result.done && result.error == null && result.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            result.items.isEmpty
                ? source.label
                : '${source.label} · ${result.items.length}장',
            style: label,
          ),
          const SizedBox(height: 8),
          if (!result.done)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (result.error case final error?)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: t.dangerTint,
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.exclamationmark_triangle,
                    color: t.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(error, style: TextStyle(color: t.danger)),
                  ),
                  TextButton(
                    key: ValueKey('photo-retry-${source.name}'),
                    onPressed: onRetry,
                    child: const Text('다시 시도'),
                  ),
                ],
              ),
            )
          else
            // 칸 높이를 비율로 고정하면 큰 글자에서 이름이 넘친다: 너비만 3등분하고 높이는 내용대로
            LayoutBuilder(
              builder: (context, box) {
                const gap = 8.0;
                final width = (box.maxWidth - gap * 2) / 3;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final c in result.items)
                      SizedBox(
                        width: width,
                        child: _PickTile(
                          candidate: c,
                          selected: identical(c, selected),
                          onTap: () => onSelect(c),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// 후보 한 장: 정사각 사진 + 이름·구분 정보, 고르면 초록 테두리와 체크
class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.candidate,
    required this.selected,
    required this.onTap,
  });

  final ArtistPhotoCandidate candidate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final radius = BorderRadius.circular(AppRadius.medium);
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${candidate.source.label} ${candidate.name} ${candidate.detail} 사진 고르기',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(
          'photo-pick-${candidate.source.name}-${candidate.imageUrl}',
        ),
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    // 테두리를 사진 위에 그려야 고른 칸의 초록 테두리가 보인다
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        color: selected ? t.brand : t.line,
                        width: selected ? 3 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: radius,
                      child: Image.network(
                        candidate.imageUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 300,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: t.fill,
                          child: Icon(CupertinoIcons.photo, color: t.text2),
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: t.brand,
                        child: Icon(
                          CupertinoIcons.checkmark,
                          size: 16,
                          color: t.onBrand,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(candidate.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              candidate.detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: t.text2),
            ),
          ],
        ),
      ),
    );
  }
}
