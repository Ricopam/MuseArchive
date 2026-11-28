import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/domain/album_match.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/screens/detail_screen.dart';
import 'package:my_album_app/screens/home_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/album_links_viewmodel.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

import 'fakes.dart';
import 'memory_record_store.dart';

Album album(
  String id,
  String title, {
  List<String> artists = const ['YOASOBI'],
  List<String> formats = const ['CD'],
  List<Track> tracks = const [],
}) => Album(
  id: id,
  title: title,
  artists: artists,
  formats: formats,
  tracks: tracks,
);

AlbumLinksViewModel linksVm() => AlbumLinksViewModel(
  MemoryRecordStore<AlbumLink>(
    fromMap: AlbumLink.fromMap,
    toMap: (l) => l.toMap(),
    idOf: (l) => l.id,
  ),
);

void main() {
  group('같은 앨범 후보 찾기', () {
    test('괄호 속 판 표기·대소문자·기호를 무시하고 숫자는 구분한다', () {
      final cd = album('cd', 'THE BOOK');
      final all = [
        cd,
        album('lp', 'The Book (Limited Edition)', formats: ['LP']),
        album('jp', 'THE BOOK【初回限定盤】'),
        album('book3', 'THE BOOK 3'),
        album('other', 'THE BOOK', artists: ['King Gnu']),
      ];
      expect(findSameAlbumCandidates(cd, all).map((a) => a.id), ['lp', 'jp']);
    });

    test('묶음 연결대로 목록을 접고 첫 판 자리와 순서를 지킨다', () {
      final a = album('a', 'A'), b = album('b', 'B'), c = album('c', 'A');
      final link = {'a': 'L', 'c': 'L'};
      final stacks = stackLinkedAlbums([a, b, c], (id) => link[id]);
      expect(stacks.map((s) => s.representative.id), ['a', 'b']);
      expect(stacks.first.members.map((m) => m.id), ['a', 'c']);
      expect(
        stackSummary([
          a,
          album('x', 'A', formats: ['LP']),
        ]),
        'LP·CD 2장',
      );
    });

    test('같은 목록에 한 장만 남으면 접지 않는다', () {
      final stacks = stackLinkedAlbums([album('a', 'A')], (_) => 'L');
      expect(stacks.single.isStacked, isFalse);
    });
  });

  group('AlbumLinksViewModel', () {
    test('묶기·다른 묶음과 합치기·풀기', () async {
      final vm = linksVm();
      await vm.link(['a', 'b']);
      await vm.link(['c', 'd']);
      await vm.link(['b', 'c']);
      final linkId = vm.linkIdOf('a');
      expect(linkId, isNotNull);
      expect(['b', 'c', 'd'].map(vm.linkIdOf).toSet(), {linkId});

      await vm.unlink('d');
      expect(vm.linkIdOf('a'), isNull);
    });

    test('판이 지워져 한 장만 남으면 묶이지 않은 것으로 본다', () async {
      final vm = linksVm();
      await vm.link(['a', 'gone']);
      final a = album('a', 'A');
      expect(vm.membersOf(a, [a]).map((x) => x.id), ['a']);
    });
  });

  group('화면', () {
    Future<void> pump(
      WidgetTester tester,
      Widget home,
      List<Album> albums,
      AlbumLinksViewModel links,
    ) async {
      final repo = FakeAlbumRepository(albums: albums);
      final homeVm = HomeViewModel(repo);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IAlbumRepository>.value(value: repo),
            ChangeNotifierProvider.value(value: homeVm),
            ChangeNotifierProvider.value(value: links),
          ],
          child: MaterialApp(theme: AppDesign.light, home: home),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('상세: 후보 제안 → 승인한 것만 묶기 → 판별 수록곡 전환 → 묶음 풀기', (tester) async {
      final cd = album('cd', 'THE BOOK', tracks: [Track(title: '夜に駆ける')]);
      final lp = album(
        'lp',
        'THE BOOK (Limited Edition)',
        formats: ['LP'],
        tracks: [
          Track(title: 'Side A Song'),
          Track(title: 'Side B Song'),
        ],
      );
      final links = linksVm();
      await pump(tester, DetailScreen(album: cd), [cd, lp], links);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('same-album-suggest')),
        200,
      );
      expect(find.text('같은 앨범으로 보이는 LP가 1장 더 있어요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('same-album-suggest')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('same-album-link')));
      await tester.pumpAndSettle();
      expect(links.linkIdOf('cd'), links.linkIdOf('lp'));
      expect(find.text('LP·CD 2장'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tracklist-editions')),
        200,
      );
      // 묶기 알림이 아래 세그먼트를 가리므로 사라질 때까지 기다린다
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LP 1장'));
      await tester.pumpAndSettle();
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('same-album-unlink')),
        -200,
      );
      // 묶음 풀기는 확인을 받는다: 취소하면 그대로, 확인하면 풀린다
      await tester.tap(find.byKey(const ValueKey('same-album-unlink')));
      await tester.pumpAndSettle();
      expect(find.textContaining('묶음을 풀까요?'), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(links.linkIdOf('cd'), isNotNull);

      await tester.tap(find.byKey(const ValueKey('same-album-unlink')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '묶음 풀기'));
      await tester.pumpAndSettle();
      expect(links.linkIdOf('cd'), isNull);
    });

    testWidgets('보관함: 묶인 판은 카드 한 장과 판 구성 요약으로 보인다', (tester) async {
      final links = linksVm();
      await links.link(['cd', 'lp']);
      await pump(tester, const HomeScreen(), [
        album('cd', 'THE BOOK'),
        album('other', 'CEREMONY', artists: ['King Gnu']),
        album('lp', 'THE BOOK (LP)', formats: ['LP']),
      ], links);

      // 기본 미리보기: 첫 앨범은 큰 카드, 나머지는 줄 목록
      expect(find.text('King Gnu'), findsOneWidget);
      expect(find.text('THE BOOK (LP)'), findsNothing);
    });
  });
}
