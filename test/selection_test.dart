import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/screens/home_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';
import 'package:my_album_app/viewmodels/selection_viewmodel.dart';

import 'fakes.dart';

Album album(String id, {bool wish = false}) =>
    Album(id: id, title: 'Album $id', artists: const ['A'], isWishlist: wish);

void main() {
  group('SelectionViewModel 상태 전이', () {
    test('보기 → 선택 → 이동 → 보기, 되돌리기로 원래 위치 복원', () async {
      final repo = FakeAlbumRepository(
        albums: [album('w1', wish: true), album('w2', wish: true), album('c1')],
      );
      final vm = SelectionViewModel(repo);
      expect(vm.isSelecting, isFalse);

      vm.begin(initialId: 'w1');
      vm.toggle('w2');
      expect(vm.count, 2);

      final moved = await vm.moveSelected(repo.albums, toWishlist: false);
      expect(moved, 2);
      expect(vm.isSelecting, isFalse);
      expect(repo.albums.where((a) => a.isWishlist), isEmpty);

      await vm.undoMove();
      expect(repo.albums.where((a) => a.isWishlist).map((a) => a.id), [
        'w1',
        'w2',
      ]);
      expect(vm.canUndoMove, isFalse);
    });

    test('이미 목적지에 있는 앨범은 건너뛴다', () async {
      final repo = FakeAlbumRepository(
        albums: [album('c1'), album('w1', wish: true)],
      );
      final vm = SelectionViewModel(repo)
        ..begin()
        ..toggleAll(['c1', 'w1']);
      expect(await vm.moveSelected(repo.albums, toWishlist: true), 1);
    });

    test('전체 선택은 다시 누르면 모두 푼다', () {
      final vm = SelectionViewModel(FakeAlbumRepository())..begin();
      vm.toggleAll(['a', 'b']);
      expect(vm.isAllSelected(['a', 'b']), isTrue);
      vm.toggleAll(['a', 'b']);
      expect(vm.count, 0);
    });
  });

  group('홈 여러 장 선택 화면', () {
    late FakeAlbumRepository repo;
    late HomeViewModel viewModel;

    Future<void> openHome(WidgetTester tester) async {
      viewModel = HomeViewModel(repo);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repo),
            ChangeNotifierProvider<HomeViewModel>.value(value: viewModel),
          ],
          child: MaterialApp(theme: AppDesign.light, home: const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('선택 → 두 장 고르기 → 위시리스트로 옮기기 → 되돌리기', (tester) async {
      repo = FakeAlbumRepository(
        albums: [album('c1'), album('c2'), album('c3')],
      );
      await openHome(tester);

      await tester.tap(find.byKey(const ValueKey('home-select')));
      await tester.pumpAndSettle();
      expect(find.text('0장 선택'), findsWidgets);
      final moveButton = find.byKey(const ValueKey('select-move'));
      expect(tester.widget<FilledButton>(moveButton).onPressed, isNull);

      await tester.tap(find.text('Album c1'));
      await tester.tap(find.text('Album c2'));
      await tester.pumpAndSettle();
      expect(find.text('위시리스트로 옮기기 · 2장'), findsOneWidget);

      await tester.tap(moveButton);
      await tester.pumpAndSettle();
      expect(repo.albums.where((a) => a.isWishlist).length, 2);
      expect(find.byKey(const ValueKey('home-select')), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(repo.albums.where((a) => a.isWishlist), isEmpty);
    });

    testWidgets('선택 삭제는 확인 뒤 지우고 실행 취소로 모두 복원한다', (tester) async {
      repo = FakeAlbumRepository(
        albums: [album('c1'), album('c2'), album('c3')],
      );
      await openHome(tester);

      await tester.tap(find.byKey(const ValueKey('home-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-all')));
      await tester.pumpAndSettle();
      expect(find.text('3장 선택'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('select-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      expect(repo.albums, isEmpty);

      await tester.tap(find.text('실행 취소'));
      await tester.pumpAndSettle();
      expect(repo.albums.map((a) => a.id), ['c1', 'c2', 'c3']);
    });

    testWidgets('길게 누르기 메뉴: 미리보기와 항목, 삭제는 맨 끝', (tester) async {
      repo = FakeAlbumRepository(albums: [album('c1'), album('c2')]);
      await openHome(tester);

      await tester.longPress(find.text('Album c2'));
      await tester.pumpAndSettle();
      final labels = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => ((tile.title as Text).data))
          .where((label) => label != null)
          .toList();
      expect(labels.first, '위시리스트로 옮기기');
      expect(labels.last, '삭제');
      expect(labels, contains('여러 장 선택'));

      await tester.tap(find.text('여러 장 선택'));
      await tester.pumpAndSettle();
      expect(find.text('1장 선택'), findsWidgets);
    });
  });
}
