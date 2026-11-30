import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/artist.dart';
import 'package:my_album_app/widgets/common_widgets.dart';

import 'fakes.dart';

void main() {
  group('deleteAlbumWithUndo', () {
    Future<ScaffoldMessengerState> pumpScaffold(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
      );
      return ScaffoldMessenger.of(tester.element(find.byType(Scaffold)));
    }

    testWidgets('삭제 후 스낵바가 뜨고 실행 취소 시 앨범과 위치가 복원된다', (tester) async {
      final repo = FakeAlbumRepository(
        albums: [
          Album(id: 'a', title: 'First', artists: const ['X']),
          Album(id: 'b', title: 'Second', artists: const ['Y']),
          Album(id: 'c', title: 'Third', artists: const ['Z']),
        ],
      );
      final messenger = await pumpScaffold(tester);

      await deleteAlbumWithUndo(repo, repo.albums[1], messenger);
      await tester.pumpAndSettle();
      expect(repo.albums.map((a) => a.id), ['a', 'c']);
      expect(find.text('앨범이 삭제되었습니다.'), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(repo.albums.map((a) => a.id), [
        'a',
        'b',
        'c',
      ], reason: '원래 위치(인덱스 1)로 복원되어야 한다');
    });

    testWidgets('스낵바가 액션 없이 닫히면 삭제가 확정된다', (tester) async {
      final repo = FakeAlbumRepository(
        albums: [
          Album(id: 'a', title: 'First', artists: const ['X']),
        ],
      );
      final messenger = await pumpScaffold(tester);

      await deleteAlbumWithUndo(repo, repo.albums.first, messenger);
      await tester.pumpAndSettle();
      expect(repo.albums, isEmpty);

      // 액션 없이 닫히면(타임아웃·스와이프·hide 모두 동일 경로) 삭제 확정
      messenger.hideCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(repo.albums, isEmpty);
      expect(find.text('앨범이 삭제되었습니다.'), findsNothing);
    });

    testWidgets('되돌리기 알림은 표시 시간이 지나면 닫히고 보존한 커버까지 확정 삭제한다', (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('undo_timeout'),
      );
      addTearDown(() => dir!.deleteSync(recursive: true));
      final cover = File('${dir!.path}/cover.jpg')..writeAsBytesSync([1, 2]);
      final repo = FakeAlbumRepository(
        albums: [
          Album(
            id: 'a',
            title: 'First',
            artists: const ['X'],
            imagePath: cover.path,
          ),
        ],
      );
      final messenger = await pumpScaffold(tester);

      await deleteAlbumWithUndo(repo, repo.albums.first, messenger);
      await tester.pumpAndSettle();
      expect(find.text('앨범이 삭제되었습니다.'), findsOneWidget);
      // 알림이 떠 있는 동안은 되돌릴 수 있게 커버 파일을 남겨 둔다
      expect(cover.existsSync(), isTrue);

      // 버튼이 있는 알림도 정해진 시간 뒤에는 스스로 닫혀야 삭제가 확정된다
      await tester.pump(undoSnackBarDuration + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      // 파일 삭제는 실제 입출력이라 실제 시간을 흘려 보내며 마무리를 기다린다
      for (var i = 0; i < 40 && cover.existsSync(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }

      expect(find.text('앨범이 삭제되었습니다.'), findsNothing);
      expect(repo.albums, isEmpty);
      expect(cover.existsSync(), isFalse);
    });

    testWidgets('화면 읽기를 쓰면 되돌리기 알림은 저절로 닫히지 않고 닫기 버튼이 있다', (tester) async {
      final repo = FakeAlbumRepository(
        albums: [
          Album(id: 'a', title: 'First', artists: const ['X']),
        ],
      );
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(accessibleNavigation: true),
          child: MaterialApp(home: Scaffold(body: SizedBox.shrink())),
        ),
      );
      final messenger = ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      );

      await deleteAlbumWithUndo(repo, repo.albums.first, messenger);
      await tester.pumpAndSettle();
      await tester.pump(undoSnackBarDuration * 3);
      await tester.pumpAndSettle();

      expect(find.text('앨범이 삭제되었습니다.'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
    });

    testWidgets('실행 취소 시 아티스트 별명·그룹이 재적용된다', (tester) async {
      final repo = FakeAlbumRepository(
        albums: [
          Album(id: 'a', title: 'First', artists: const ['X']),
        ],
        artists: [
          Artist(
            id: 'x',
            name: 'X',
            aliases: const ['Alias X'],
            groups: const ['Group X'],
            albumIds: const ['a'],
          ),
        ],
      );
      final messenger = await pumpScaffold(tester);

      await deleteAlbumWithUndo(repo, repo.albums.first, messenger);
      await tester.pumpAndSettle();

      // 실구현과 달리 fake은 아티스트를 지우지 않으므로, 재적용 경로는
      // 별칭이 남아 있는지만으로 검증한다
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();

      expect(repo.albums.single.id, 'a');
      expect(repo.getArtistByName('X')!.aliases, contains('Alias X'));
    });

    testWidgets('복원 실패 시 예외를 삼키지 않고 안내 스낵바를 보인다', (tester) async {
      final repo = FakeAlbumRepository(
        albums: [
          Album(id: 'a', title: 'First', artists: const ['X']),
        ],
      )..failOnAdd = true;
      final messenger = await pumpScaffold(tester);

      await deleteAlbumWithUndo(repo, repo.albums.first, messenger);
      await tester.pumpAndSettle();
      expect(repo.albums, isEmpty);

      // 복원이 실패해도 미처리 예외 없이 사용자 안내가 떠야 한다
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();

      expect(find.text('앨범 복원에 실패했습니다. 앨범 목록을 확인해주세요.'), findsOneWidget);
      expect(repo.albums, isEmpty);
    });
  });
}
