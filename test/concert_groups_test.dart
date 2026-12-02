import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/group_progress.dart';
import 'package:my_album_app/domain/unlock.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/concerts/concert_group_screen.dart';
import 'package:my_album_app/screens/concerts/concert_new_screen.dart';
import 'package:my_album_app/screens/concerts/concerts_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/concert_groups_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';
import 'package:my_album_app/widgets/concert/concert_photo.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

ConcertSong song(String id, String title, {String? linkedTo}) => ConcertSong(
  id: id,
  title: title,
  link: linkedTo == null
      ? null
      : SongLink(albumId: 'a', trackId: 't', trackTitle: linkedTo),
);

Concert concert(String id, List<ConcertSong> songs, {String? name}) => Concert(
  id: id,
  name: name ?? '공연 $id',
  artist: '初音ミク',
  date: '2025-08-0$id',
  venue: '',
  songs: songs,
  source: ConcertSource.manual,
  createdAt: DateTime(2026),
);

final mikuAlbum = Album(
  id: 'a',
  title: 'マジカルミライ 2024 OFFICIAL ALBUM',
  artists: const ['初音ミク'],
  tracks: [
    Track(title: 'ブリキノダンス'),
    Track(title: 'Hand in Hand'),
  ],
);

ConcertGroupsViewModel groupsVm() => ConcertGroupsViewModel(
  MemoryRecordStore<ConcertGroup>(
    fromMap: ConcertGroup.fromMap,
    toMap: (g) => g.toMap(),
    idOf: (g) => g.id,
  ),
);

void main() {
  group('합친 진행도', () {
    test('같은 곡은 한 번만 세고(연결 곡 제목·정규화 제목 기준) 가장 밝은 상태를 쓴다', () {
      final index = SongIndex([mikuAlbum]);
      final progress = mergeGroupSongs([
        concert('1', [
          song('1a', 'Buriki no Dance', linkedTo: 'ブリキノダンス'),
          song('1b', 'Hiasobi'),
          song('1c', 'Hiasobi'), // 같은 공연에서 두 번
        ]),
        concert('2', [
          song('2a', 'ブリキノダンス', linkedTo: 'ブリキノダンス'),
          song('2b', 'hiasobi (Live)'),
          song('2c', 'Hand in Hand', linkedTo: 'Hand in Hand'),
        ]),
      ], index);

      expect(progress.songs.map((s) => s.title), [
        'ブリキノダンス',
        'Hiasobi',
        'Hand in Hand',
      ]);
      expect(progress.summary.on, 2);
      expect(progress.summary.off, 1);
      expect(progress.overlapCount, 2);
      expect(progress.songs[1].concertCount, 2);
    });

    test('공연이 없으면 빈 진행도', () {
      final p = mergeGroupSongs(const [], SongIndex(const []));
      expect(p.summary.total, 0);
    });
  });

  group('ConcertGroupsViewModel', () {
    test('이름 검사·공연 목록 바꾸기(기존 순서 유지)·넣고 빼기·삭제', () async {
      final vm = groupsVm();
      expect(vm.validateName(''), '그룹 이름을 적어 주세요');
      final g = await vm.create('매지컬미라이 전체', ['2', '1']);
      expect(vm.validateName('매지컬미라이 전체'), '같은 이름의 그룹이 있어요');

      await vm.setConcerts(g.id, ['1', '3', '2']);
      expect(vm.byId(g.id)!.concertIds, ['2', '1', '3']);
      await vm.toggleConcert(g.id, '1');
      expect(vm.byId(g.id)!.concertIds, ['2', '3']);

      await vm.delete(g.id);
      expect(vm.groups, isEmpty);
    });

    test('그룹 안에서 새로 기록한 공연은 뒤에 붙고 두 번 넣지 않는다', () async {
      final vm = groupsVm();
      final g = await vm.create('원정', ['1']);
      await vm.addConcert(g.id, '2');
      await vm.addConcert(g.id, '2');
      expect(vm.byId(g.id)!.concertIds, ['1', '2']);
    });

    test('지운 공연은 그룹에서 빠진다', () {
      final g = ConcertGroup(
        id: 'g',
        name: 'x',
        concertIds: const ['1', 'gone'],
        createdAt: DateTime(2026),
      );
      expect(
        ConcertGroupsViewModel.concertsOf(g, [
          concert('1', const []),
        ]).map((c) => c.id),
        ['1'],
      );
    });
  });

  testWidgets('새 그룹 만들기 → 그룹 상세의 합친 진행도', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = FakeAlbumRepository(albums: [mikuAlbum]);
    final concerts = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
    );
    await concerts.update(
      concert('1', [
        song('1a', 'Buriki no Dance', linkedTo: 'ブリキノダンス'),
      ], name: '매지컬미라이 2024'),
    );
    await concerts.update(
      concert('2', [
        song('2a', 'ブリキノダンス', linkedTo: 'ブリキノダンス'),
        song('2b', 'Hiasobi'),
      ], name: '매지컬미라이 2025'),
    );
    final groups = groupsVm();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
          ChangeNotifierProvider.value(value: groups),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('group-name')),
      '매지컬미라이 전체',
    );
    await tester.tap(find.byKey(const ValueKey('group-pick-매지컬미라이 2024')));
    await tester.tap(find.byKey(const ValueKey('group-pick-매지컬미라이 2025')));
    await tester.tap(find.byKey(const ValueKey('group-save')));
    await tester.pumpAndSettle();

    // 공연 탭은 요약 줄 없이 그룹 줄·공연 카드가 바로 보인다(시안 concerts)
    expect(find.byKey(const ValueKey('group-매지컬미라이 전체')), findsOneWidget);
    expect(find.text('1/2곡'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('group-매지컬미라이 전체')));
    await tester.pumpAndSettle();
    expect(find.text('공연 2곳 · 고유 곡 2곡'), findsOneWidget);
    expect(find.text('겹친 곡 1 · 같은 곡은 한 번만 세요'), findsOneWidget);
    expect(find.text('공연 2곳 · 켜짐'), findsOneWidget);
  });

  testWidgets('공연이 하나도 없으면 새 그룹 입구를 숨기고 공연 만들기만 보인다', (tester) async {
    final repo = FakeAlbumRepository();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(
            value: ConcertsViewModel(
              MemoryRecordStore<Concert>(
                fromMap: Concert.fromMap,
                toMap: (c) => c.toMap(),
                idOf: (c) => c.id,
              ),
            ),
          ),
          ChangeNotifierProvider.value(value: groupsVm()),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('group-new')), findsNothing);
    expect(find.text('공연 만들기'), findsOneWidget);
  });

  testWidgets('공연을 모두 지워도 만들어 둔 그룹이 있으면 그룹 줄은 남는다', (tester) async {
    final repo = FakeAlbumRepository();
    final groups = groupsVm();
    await groups.create('매지컬미라이 전체', const []);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(
            value: ConcertsViewModel(
              MemoryRecordStore<Concert>(
                fromMap: Concert.fromMap,
                toMap: (c) => c.toMap(),
                idOf: (c) => c.id,
              ),
            ),
          ),
          ChangeNotifierProvider.value(value: groups),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: const ConcertsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('group-new')), findsOneWidget);
    expect(find.text('매지컬미라이 전체'), findsOneWidget);
  });

  testWidgets('그룹 안의 공연 추가: 그룹 밖 공연이 있으면 새 기록·기존 공연 넣기를 고르고, 없으면 바로 새 공연 기록', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = FakeAlbumRepository(albums: [mikuAlbum]);
    final concerts = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
    );
    await concerts.update(concert('1', const [], name: '매지컬미라이 2024'));
    await concerts.update(concert('2', const [], name: '매지컬미라이 2025'));
    final groups = groupsVm();
    final g = await groups.create('원정', ['1']);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
          ChangeNotifierProvider.value(value: groups),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: ConcertGroupScreen(groupId: g.id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-add-concert')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group-add-new')), findsOneWidget);
    expect(find.text('그룹 밖 공연 1곳에서 골라요'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('group-add-existing')));
    await tester.pumpAndSettle();
    // 기존 공연 고르기 시트(그룹 편집)가 열린다
    expect(
      find.byKey(const ValueKey('group-pick-매지컬미라이 2025')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('group-pick-매지컬미라이 2025')));
    await tester.tap(find.byKey(const ValueKey('group-save')));
    await tester.pumpAndSettle();
    expect(groups.byId(g.id)!.concertIds, ['1', '2']);

    // 이제 그룹 밖 공연이 없으니 바로 새 공연 기록 화면으로 간다
    await tester.tap(find.byKey(const ValueKey('group-add-concert')));
    await tester.pumpAndSettle();
    expect(find.byType(ConcertNewScreen), findsOneWidget);
    expect(
      tester.widget<ConcertNewScreen>(find.byType(ConcertNewScreen)).groupId,
      g.id,
    );
  });

  testWidgets('그룹 상세 공연 줄에 공연 사진이 보이고, 사진이 없으면 마이크 아이콘이 보인다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('group_photo_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/c1.jpg')..writeAsBytesSync([0, 1, 2]);

    final repo = FakeAlbumRepository(albums: [mikuAlbum]);
    final concerts = ConcertsViewModel(
      MemoryRecordStore<Concert>(
        fromMap: Concert.fromMap,
        toMap: (c) => c.toMap(),
        idOf: (c) => c.id,
      ),
    );
    await concerts.update(
      concert('1', const [], name: '사진 있는 공연').copyWith(photoPath: photo.path),
    );
    await concerts.update(concert('2', const [], name: '사진 없는 공연'));
    final groups = groupsVm();
    final g = await groups.create('원정', ['1', '2']);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IAlbumRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: HomeViewModel(repo)),
          ChangeNotifierProvider.value(value: concerts),
          ChangeNotifierProvider.value(value: groups),
        ],
        child: MaterialApp(
          theme: AppDesign.light,
          home: ConcertGroupScreen(groupId: g.id),
        ),
      ),
    );
    await tester.pump();

    Finder inRow(String id, Finder f) => find.descendant(
      of: find.byKey(ValueKey('group-concert-$id')),
      matching: f,
    );
    expect(inRow('1', find.byType(ConcertPhoto)), findsOneWidget);
    expect(inRow('2', find.byType(ConcertPhoto)), findsNothing);
    expect(inRow('2', find.byIcon(CupertinoIcons.music_mic)), findsOneWidget);
    // 시안처럼 부제는 채운 방식·곡 수, 켜진 곡 수는 오른쪽
    expect(inRow('1', find.text('직접 입력 · 0곡')), findsOneWidget);
    expect(inRow('1', find.text('0/0곡')), findsOneWidget);
  });
}
