import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/screens/concerts/concert_new_screen.dart';
import 'package:my_album_app/screens/concerts/concerts_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/concert_groups_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

/// 3버튼 내비게이션 바 높이(dp)
const double navBar = 48;
const Size screen = Size(393, 852);

/// 휴대폰처럼 화면 아래에 시스템 내비게이션 바가 있는 상태로 만든다
void useNavBar(WidgetTester tester) {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(bottom: navBar);
  tester.view.viewPadding = const FakeViewPadding(bottom: navBar);
  addTearDown(tester.view.reset);
}

/// 버튼 아래끝이 내비게이션 바 위에 있어야 누를 수 있다
void expectAboveNavBar(WidgetTester tester, Finder button) {
  final bottom = tester.getRect(button).bottom;
  expect(
    bottom,
    lessThanOrEqualTo(screen.height - navBar),
    reason: '버튼 아래끝 $bottom이 내비게이션 바(${screen.height - navBar}~)에 걸림',
  );
}

Widget app({required Widget home}) {
  final repo = FakeAlbumRepository();
  return MultiProvider(
    providers: [
      Provider<IAlbumRepository>.value(value: repo),
      ChangeNotifierProvider(create: (_) => HomeViewModel(repo)),
      ChangeNotifierProvider(
        create: (_) {
          // 공연이 하나 있어야 새 그룹 입구가 보인다(공연이 없으면 그룹 줄을 숨긴다)
          final store = MemoryRecordStore<Concert>(
            fromMap: Concert.fromMap,
            toMap: (c) => c.toMap(),
            idOf: (c) => c.id,
          );
          store.put(
            Concert(
              id: 'c1',
              name: '공연',
              artist: 'A',
              date: '2025-08-01',
              venue: '',
              songs: const [],
              source: ConcertSource.manual,
              createdAt: DateTime(2025),
            ),
          );
          return ConcertsViewModel(store);
        },
      ),
      ChangeNotifierProvider(
        create: (_) => ConcertGroupsViewModel(
          MemoryRecordStore<ConcertGroup>(
            fromMap: ConcertGroup.fromMap,
            toMap: (g) => g.toMap(),
            idOf: (g) => g.id,
          ),
        ),
      ),
    ],
    child: MaterialApp(theme: AppDesign.light, home: home),
  );
}

// 휴대폰 공연 > 새 그룹에서 '그룹 만들기'가 내비게이션 바 밑에 깔리던 결함(회귀)
void main() {
  testWidgets('새 그룹 시트의 만들기 버튼이 내비게이션 바 위에 있다', (tester) async {
    useNavBar(tester);
    await tester.pumpWidget(app(home: const ConcertsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-new')));
    await tester.pumpAndSettle();
    expectAboveNavBar(tester, find.byKey(const ValueKey('group-save')));
  });

  testWidgets('곡 직접 입력 시트의 완료 버튼이 내비게이션 바 위에 있다', (tester) async {
    useNavBar(tester);
    await tester.pumpWidget(app(home: const ConcertNewScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('concert-name')), '공연');
    await tester.ensureVisible(find.byKey(const ValueKey('concert-manual')));
    await tester.tap(find.byKey(const ValueKey('concert-manual')));
    await tester.pumpAndSettle();
    expectAboveNavBar(tester, find.byKey(const ValueKey('manual-songs-done')));
  });
}
