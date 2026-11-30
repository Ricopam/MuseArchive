import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/category.dart';
import 'package:my_album_app/domain/edition.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/user_folder.dart';
import 'package:my_album_app/models/value_objects/release_date.dart';
import 'package:my_album_app/screens/artists/artists_screen.dart';
import 'package:my_album_app/screens/categories/categories_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/services/record_store.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/folders_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';
import 'song_providers.dart';

Album album(
  String id, {
  List<String> formats = const ['CD'],
  List<String> genres = const [],
  String date = '',
  List<Edition>? editions,
  bool wish = false,
}) => Album(
  id: id,
  title: 'Album $id',
  artists: const ['A'],
  formats: formats,
  genres: genres,
  releaseDate: ReleaseDate.parse(date),
  editions: editions,
  isWishlist: wish,
);

MemoryRecordStore<UserFolder> folderStore() => MemoryRecordStore<UserFolder>(
  fromMap: UserFolder.fromMap,
  toMap: (f) => f.toMap(),
  idOf: (f) => f.id,
);

void main() {
  group('자동 카테고리 묶음', () {
    test('포맷: 여러 매체가 든 판은 각 묶음에 모두 들어가고 매체 순서로 정렬', () {
      final groups = groupAlbums([
        album('1', formats: ['CD', 'Blu-ray']),
        album('2', formats: ['Vinyl']),
        album('3', formats: ['Cassette']),
        album('4', formats: []),
      ], CategoryAxis.format);

      expect(groups.map((g) => '${g.name}:${g.count}'), [
        'LP:1',
        'CD:1',
        'Blu-ray:1',
        'Cassette:1',
        '정보 없음:1',
      ]);
    });

    test('발매 연도는 최신순, 판 종류는 정의 순 + 통상판', () {
      final albums = [
        album('1', date: '2020.01.01', editions: [Edition.signed]),
        album('2', date: '2024.05.01'),
        album('3', date: '2021', editions: [Edition.limited, Edition.signed]),
      ];
      expect(groupAlbums(albums, CategoryAxis.year).map((g) => g.name), [
        '2024',
        '2021',
        '2020',
      ]);
      expect(groupAlbums(albums, CategoryAxis.edition).map((g) => g.name), [
        '한정판',
        '사인반',
        '통상판',
      ]);
      expect(
        albumsInGroup(albums, CategoryAxis.edition, '사인반').map((a) => a.id),
        ['1', '3'],
      );
    });

    test('장르는 장수 많은 순 → 이름순', () {
      final groups = groupAlbums([
        album('1', genres: ['Rock']),
        album('2', genres: ['J-Pop']),
        album('3', genres: ['J-Pop', ' ']),
      ], CategoryAxis.genre);
      expect(groups.map((g) => g.name), ['J-Pop', 'Rock']);
    });

    test('앨범 1,000장 묶기 6기준이 50ms 안에 끝난다', () {
      final albums = [
        for (var i = 0; i < 1000; i++)
          album(
            '$i',
            formats: [i.isEven ? 'CD' : 'LP'],
            genres: ['G${i % 20}'],
            date: '${2000 + i % 25}',
          ),
      ];
      // 병렬 테스트 부하로 한 번 측정은 흔들리므로 5번 중 가장 짧은 값으로 판정한다
      var best = 1 << 30;
      for (var run = 0; run < 5; run++) {
        final watch = Stopwatch()..start();
        for (final axis in CategoryAxis.values) {
          groupAlbums(albums, axis);
        }
        watch.stop();
        if (watch.elapsedMilliseconds < best) best = watch.elapsedMilliseconds;
      }
      // 측정값은 테스트 로그로 남긴다(성능 근거)
      debugPrint('카테고리 6기준 × 1000장(5회 중 최솟값): ${best}ms');
      expect(best, lessThan(50));
    });
  });

  group('FoldersViewModel', () {
    test('만들기·이름 검사·이름 바꾸기·앨범 넣고 빼기·삭제', () async {
      final vm = FoldersViewModel(
        folderStore(),
        now: () => DateTime(2026, 11, 28),
      );
      expect(vm.validateName('  '), '폴더 이름을 적어 주세요');

      final folder = await vm.create('한정판 모음', ['a', 'a', 'b']);
      expect(folder.albumIds, ['a', 'b']);
      expect(vm.validateName('한정판 모음'), '같은 이름의 폴더가 있어요');
      expect(vm.validateName('한정판 모음', exceptId: folder.id), isNull);

      await vm.rename(folder.id, '선물 받은 것');
      await vm.addAlbums(folder.id, ['b', 'c']);
      await vm.removeAlbum(folder.id, 'a');
      expect(vm.byId(folder.id)!.name, '선물 받은 것');
      expect(vm.byId(folder.id)!.albumIds, ['b', 'c']);

      await vm.delete(folder.id);
      expect(vm.folders, isEmpty);
    });

    test('지워진 앨범은 폴더 목록에서 보이지 않는다', () {
      final folder = UserFolder(
        id: 'f',
        name: 'x',
        albumIds: const ['a', 'gone', 'b'],
        createdAt: DateTime(2026),
      );
      expect(
        FoldersViewModel.albumsOf(folder, [
          album('b'),
          album('a'),
        ]).map((a) => a.id),
        ['a', 'b'],
      );
    });
  });

  group('카테고리 화면', () {
    Future<FoldersViewModel> pump(
      WidgetTester tester,
      List<Album> albums, {
      RecordStore<UserFolder>? store,
    }) async {
      final repo = FakeAlbumRepository(albums: albums);
      final home = HomeViewModel(repo);
      final folders = FoldersViewModel(store ?? folderStore());
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repo),
            ChangeNotifierProvider.value(value: home),
            ChangeNotifierProvider.value(value: folders),
            ...songProviders(),
          ],
          child: MaterialApp(
            theme: AppDesign.light,
            home: const CategoriesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return folders;
    }

    testWidgets('그 기준 정보가 있는 앨범이 없으면 줄을 누를 수 없게 두고 이유를 적는다', (tester) async {
      await pump(tester, [
        album('1', genres: ['Rock']),
        album('2'),
      ]);
      // 기준 줄은 첫 화면 아래에 있어 내려서 본다
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('axis-style')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final genre = tester.widget<ListTile>(
        find.byKey(const ValueKey('axis-genre')),
      );
      expect(genre.enabled, isTrue);
      expect(find.text('묶음 1개'), findsWidgets);

      final style = tester.widget<ListTile>(
        find.byKey(const ValueKey('axis-style')),
      );
      expect(style.enabled, isFalse);
      expect(style.onTap, isNull);
      expect(find.text('스타일 정보가 있는 앨범이 아직 없어요'), findsOneWidget);
    });

    testWidgets('포맷 묶음과 요약 줄(위시리스트 제외)이 보인다', (tester) async {
      await pump(tester, [
        album('1', formats: ['LP']),
        album('2', formats: ['LP', 'CD']),
        album('3', formats: ['CD'], wish: true),
      ]);
      expect(find.text('2장 · 포맷 2가지 · 내 폴더 0개 · 아티스트 1명'), findsOneWidget);
      expect(find.byKey(const ValueKey('format-LP')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('format-LP')));
      await tester.pumpAndSettle();
      expect(find.text('LP · 2장'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 아티스트 묶음: 원형 줄 + 모두 보기 → 아티스트 목록
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('artists-all')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('artist-A')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('artists-all')));
      await tester.pumpAndSettle();
      expect(find.byType(ArtistsScreen), findsOneWidget);
    });

    testWidgets('글자 2배 확대·폰 너비에서도 포맷 칸이 넘치지 않는다(회귀)', (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final folders = await pump(tester, [
        album('1', formats: ['LP']),
        album('2', formats: ['CD']),
        album('3', formats: ['DVD']),
        album('4', formats: ['Blu-ray']),
      ]);
      // 장수 줄이 있는 폴더도 확대에서 넘치지 않아야 한다
      await folders.create('한정판 모음', ['1']);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('4장 · 포맷 4가지 · 내 폴더 1개 · 아티스트 1명'), findsOneWidget);
    });

    testWidgets('새 폴더: 빈 이름·중복 이름을 같은 칸에서 알리고 만들면 목록에 보인다', (tester) async {
      final folders = await pump(tester, [album('1')]);
      await folders.create('선물 받은 것', const []);
      await tester.pumpAndSettle();

      // 화면 아래쪽 '내 폴더' 줄까지 스크롤한다
      await tester.ensureVisible(find.byKey(const ValueKey('folder-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('folder-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('folder-create')));
      await tester.pumpAndSettle();
      expect(find.text('폴더 이름을 적어 주세요'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('folder-name')),
        '선물 받은 것',
      );
      await tester.tap(find.byKey(const ValueKey('folder-create')));
      await tester.pumpAndSettle();
      expect(find.text('같은 이름의 폴더가 있어요'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('folder-name')),
        '일본 공연 굿즈반',
      );
      await tester.tap(find.byKey(const ValueKey('folder-create')));
      await tester.pumpAndSettle();
      expect(find.text('일본 공연 굿즈반 폴더를 만들었어요 · 0장'), findsOneWidget);
      expect(find.byKey(const ValueKey('folder-일본 공연 굿즈반')), findsOneWidget);
    });

    testWidgets('폴더 삭제는 확인을 받고, 지워도 앨범은 남는다', (tester) async {
      // 시안 category-detail--confirm
      final folders = await pump(tester, [album('1'), album('2')]);
      await folders.create('한정판 모음', const ['1', '2']);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('folder-한정판 모음')));
      await tester.tap(find.byKey(const ValueKey('folder-한정판 모음')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('폴더 메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('폴더 삭제'));
      await tester.pumpAndSettle();
      expect(find.text('폴더만 지우고 앨범은 그대로 남아요.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '삭제'));
      await tester.pumpAndSettle();

      expect(folders.folders, isEmpty);
      expect(find.textContaining('2장'), findsWidgets, reason: '앨범은 그대로');
    });

    testWidgets('폴더 저장이 실패하면 시트를 닫지 않고 같은 칸에서 알린다', (tester) async {
      // 시안 folder-new--error: 고른 이름은 남고 다시 시도할 수 있다
      final store = _FailingFolderStore();
      await pump(tester, [album('1')], store: store);
      await tester.ensureVisible(find.byKey(const ValueKey('folder-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('folder-new')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('folder-name')), '굿즈반');
      await tester.tap(find.byKey(const ValueKey('folder-create')));
      await tester.pumpAndSettle();
      expect(find.text('폴더를 저장하지 못했어요. 다시 시도해 주세요'), findsOneWidget);
      expect(find.text('굿즈반'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('folder-create')));
      await tester.pumpAndSettle();
      expect(store.all().single.name, '굿즈반');
    });
  });
}

/// 첫 저장만 실패하는 폴더 저장소(저장 실패 → 다시 시도 경로)
class _FailingFolderStore extends MemoryRecordStore<UserFolder> {
  _FailingFolderStore()
    : super(
        fromMap: UserFolder.fromMap,
        toMap: (f) => f.toMap(),
        idOf: (f) => f.id,
      );

  var _failed = false;

  @override
  Future<void> put(UserFolder record) async {
    if (!_failed) {
      _failed = true;
      throw const FileSystemException('저장 공간 부족(테스트)');
    }
    return super.put(record);
  }
}
