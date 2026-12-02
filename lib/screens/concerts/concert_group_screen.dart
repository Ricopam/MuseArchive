import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/group_progress.dart';
import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/concert_groups_viewmodel.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/concert/concert_photo.dart';
import '../../widgets/concert/unlock_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import 'concert_detail_screen.dart';
import 'concerts_screen.dart';
import '../../widgets/app_sheet.dart';

/// 공연 탭의 '내 그룹' 줄: 그룹마다 합친 진행도 + '+ 새 그룹'
class ConcertGroupsRow extends StatelessWidget {
  const ConcertGroupsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final groupsVm = context.watch<ConcertGroupsViewModel>();
    final concertsVm = context.watch<ConcertsViewModel>();
    final index = concertsVm.indexFor(context.watch<HomeViewModel>().allAlbums);
    final concerts = concertsVm.concerts;
    final t = context.tokens;
    final theme = Theme.of(context);

    Widget chip({
      required Key key,
      required String title,
      String? sub,
      required VoidCallback onTap,
      bool isAdd = false,
    }) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: isAdd ? t.brandTint : t.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 120, minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: isAdd ? t.brandText : t.text1,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return SectionBlock(
      title: '내 그룹',
      // 가로 목록은 높이를 정해야 해서, 글자 확대만큼 줄 높이도 늘린다
      child: SizedBox(
        height: MediaQuery.textScalerOf(context).scale(64),
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final group in groupsVm.groups)
              Builder(
                builder: (context) {
                  final s = mergeGroupSongs(
                    ConcertGroupsViewModel.concertsOf(group, concerts),
                    index,
                  ).summary;
                  return chip(
                    key: ValueKey('group-${group.name}'),
                    title: group.name,
                    sub: '${s.on}/${s.total}곡',
                    onTap: () => Navigator.push(
                      context,
                      CupertinoPageRoute(
                        builder: (_) => ConcertGroupScreen(groupId: group.id),
                      ),
                    ),
                  );
                },
              ),
            chip(
              key: const ValueKey('group-new'),
              title: '+ 새 그룹',
              isAdd: true,
              onTap: () => showGroupEditSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// 새 그룹(또는 그룹의 공연 고치기) 시트: 이름 + 공연 체크
Future<void> showGroupEditSheet(BuildContext context, {ConcertGroup? group}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _GroupEditSheet(group: group),
  );
}

class _GroupEditSheet extends StatefulWidget {
  const _GroupEditSheet({this.group});
  final ConcertGroup? group;

  @override
  State<_GroupEditSheet> createState() => _GroupEditSheetState();
}

class _GroupEditSheetState extends State<_GroupEditSheet> {
  late final _name = TextEditingController(text: widget.group?.name ?? '');
  late final Set<String> _checked = {...?widget.group?.concertIds};
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final groups = context.read<ConcertGroupsViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final existing = widget.group;
    final error = groups.validateName(_name.text, exceptId: existing?.id);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    if (existing == null) {
      final created = await groups.create(_name.text, _checked);
      messenger.showSnackBar(
        SnackBar(
          content: Text('${created.name} 그룹을 만들었어요 · 공연 ${_checked.length}곳'),
        ),
      );
    } else {
      if (_name.text.trim() != existing.name) {
        await groups.rename(existing.id, _name.text);
      }
      await groups.setConcerts(existing.id, _checked);
    }
    HapticService.success();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final concerts = context.watch<ConcertsViewModel>().concerts;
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
            Text(
              widget.group == null ? '새 그룹' : '그룹 고치기',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('group-name'),
              controller: _name,
              decoration: InputDecoration(hintText: '그룹 이름', errorText: _error),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            Text('넣을 공연 ${_checked.length}곳', style: theme.textTheme.bodySmall),
            if (concerts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '아직 공연이 없어요. 그룹만 먼저 만들고 나중에 넣을 수 있어요',
                  style: TextStyle(color: t.text2),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in concerts)
                    CheckboxListTile(
                      key: ValueKey('group-pick-${c.name}'),
                      value: _checked.contains(c.id),
                      activeColor: t.brand,
                      title: Text(c.name),
                      subtitle: Text(
                        [
                          c.date,
                          c.venue,
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                      onChanged: (on) => setState(() {
                        HapticService.selection();
                        on == true ? _checked.add(c.id) : _checked.remove(c.id);
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('group-save'),
              onPressed: _save,
              child: Text(widget.group == null ? '그룹 만들기' : '저장'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 공연 하나를 여러 그룹에 넣고 빼기(공연 길게 누르기·공연 상세 메뉴)
Future<void> showChooseGroupsSheet(BuildContext context, Concert concert) {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => Consumer<ConcertGroupsViewModel>(
      builder: (context, groups, _) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '${concert.name} 넣을 그룹',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final g in groups.groups)
              CheckboxListTile(
                key: ValueKey('choose-group-${g.name}'),
                value: g.concertIds.contains(concert.id),
                activeColor: context.tokens.brand,
                title: Text(g.name),
                onChanged: (_) {
                  HapticService.selection();
                  groups.toggleConcert(g.id, concert.id);
                },
              ),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                showGroupEditSheet(context);
              },
              icon: const Icon(CupertinoIcons.plus),
              label: const Text('새 그룹'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 그룹 상세: 이름(큰 제목) → 요약 → 합친 진행도 → 공연 목록 → 합친 곡 목록
/// 그룹 안에서 공연 추가: 새로 기록하거나(그룹에 바로 들어감) 이미 기록한 공연을 넣는다.
/// 그룹 밖 공연이 없으면 고를 것이 없으니 바로 새 공연 기록으로 간다.
Future<void> _addConcert(BuildContext context, ConcertGroup group) async {
  final outside = context.read<ConcertsViewModel>().concerts.where(
    (c) => !group.concertIds.contains(c.id),
  );
  if (outside.isEmpty) {
    return ConcertsScreen.openNewConcert(context, groupId: group.id);
  }
  final choice = await showAppSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: const ValueKey('group-add-new'),
          leading: const Icon(CupertinoIcons.music_mic),
          title: const Text('새 공연 기록하기'),
          subtitle: Text('저장하면 ${group.name}에 바로 들어가요'),
          onTap: () => Navigator.pop(sheet, 'new'),
        ),
        ListTile(
          key: const ValueKey('group-add-existing'),
          leading: const Icon(CupertinoIcons.square_stack),
          title: const Text('기록한 공연 넣기'),
          subtitle: Text('그룹 밖 공연 ${outside.length}곳에서 골라요'),
          onTap: () => Navigator.pop(sheet, 'existing'),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'new':
      await ConcertsScreen.openNewConcert(context, groupId: group.id);
    case 'existing':
      await showGroupEditSheet(context, group: group);
  }
}

class ConcertGroupScreen extends StatelessWidget {
  const ConcertGroupScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final groupsVm = context.watch<ConcertGroupsViewModel>();
    final group = groupsVm.byId(groupId);
    if (group == null) {
      return const Scaffold(body: Center(child: Text('그룹이 없어요')));
    }
    final concertsVm = context.watch<ConcertsViewModel>();
    final index = concertsVm.indexFor(context.watch<HomeViewModel>().allAlbums);
    final concerts = ConcertGroupsViewModel.concertsOf(
      group,
      concertsVm.concerts,
    );
    final progress = mergeGroupSongs(concerts, index);
    final summary = progress.summary;
    final theme = Theme.of(context);
    final t = context.tokens;

    return LargeTitleScaffold(
      title: group.name,
      lead: '공연 ${concerts.length}곳 · 고유 곡 ${summary.total}곡',
      actions: [
        PopupMenuButton<String>(
          tooltip: '그룹 메뉴',
          onSelected: (v) async {
            if (v == 'edit') {
              await showGroupEditSheet(context, group: group);
            } else {
              HapticService.warning();
              final ok = await ConfirmDialog.show(
                context,
                title: '${group.name} 그룹 삭제',
                content: '그룹만 지우고 공연 기록은 그대로 남아요.',
                confirmText: '삭제',
                isDestructive: true,
              );
              if (!ok) return;
              await groupsVm.delete(group.id);
              if (context.mounted) Navigator.pop(context);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('이름·공연 고치기')),
            PopupMenuItem(
              value: 'delete',
              child: Text('그룹 삭제', style: TextStyle(color: t.danger)),
            ),
          ],
        ),
      ],
      children: [
        Material(
          color: t.surface,
          borderRadius: BorderRadius.circular(AppRadius.large),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.blockPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${summary.on}/${summary.total}곡',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 8),
                UnlockProgress(summary: summary),
                Text(
                  '겹친 곡 ${progress.overlapCount} · 같은 곡은 한 번만 세요',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.blockGap),
        SectionBlock(
          title: '공연 ${concerts.length}곳',
          inCard: true,
          trailing: TextButton.icon(
            key: const ValueKey('group-add-concert'),
            onPressed: () => _addConcert(context, group),
            icon: const Icon(CupertinoIcons.plus, size: 18),
            label: const Text('공연 추가'),
          ),
          child: concerts.isEmpty
              ? const ListTile(title: Text('위 공연 추가로 공연을 넣어 보세요'))
              : Column(
                  children: [
                    for (final c in concerts)
                      ListTile(
                        key: ValueKey('group-concert-${c.id}'),
                        // 시안 concert-group: 사진 · 이름 / 채운 방식 · 곡 수 · 오른쪽에 켜진 곡 수
                        leading: ConcertThumb(photoPath: c.photoPath, size: 44),
                        title: Text(c.name),
                        subtitle: Text(
                          '${c.source.label} · ${c.songs.length}곡',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${concertsVm.summaryOf(c, index).on}/${c.songs.length}곡',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: t.text1,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              CupertinoIcons.chevron_right,
                              size: 18,
                              color: t.text2,
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          CupertinoPageRoute(
                            builder: (_) =>
                                ConcertDetailScreen(concertId: c.id),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        SectionBlock(
          title: '합친 곡 ${summary.total}곡',
          inCard: true,
          child: Column(
            children: [
              for (final song in progress.songs)
                ListTile(
                  key: ValueKey('group-song-${song.title}'),
                  leading: SongStateBadge(state: song.state),
                  title: Text(song.title),
                  subtitle: Text(
                    song.concertCount > 1
                        ? '공연 ${song.concertCount}곳 · ${SongStateBadge.labelOf(song.state)}'
                        : SongStateBadge.labelOf(song.state),
                  ),
                  onTap: () {
                    final concert = concerts.firstWhere(
                      (c) => c.songs.contains(song.sample),
                    );
                    showSongAlbumsSheet(
                      context,
                      concert: concert,
                      song: song.sample,
                      index: index,
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
