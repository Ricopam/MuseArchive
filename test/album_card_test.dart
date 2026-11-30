import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';
import 'package:my_album_app/widgets/album/album_grid.dart';

import 'fakes.dart';

void main() {
  Future<void> pumpGrid(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final albums = [
      for (var i = 0; i < 4; i++)
        Album(
          id: '$i',
          title: 'THE BOOK $i',
          artists: const ['YOASOBI'],
          formats: const ['CD'],
        ),
    ];
    final repo = FakeAlbumRepository(albums: albums);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: HomeViewModel(repo),
        child: MaterialApp(
          theme: AppDesign.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AlbumGrid(albums: albums),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('격자 카드의 제목·아티스트는 커버 사진 아래에 있다(커버 인쇄 글자와 겹치지 않음)', (tester) async {
    await pumpGrid(tester);

    final cover = tester.getRect(find.byType(Card).first);
    final title = tester.getRect(find.text('THE BOOK 0'));
    final artist = tester.getRect(find.text('YOASOBI').first);
    expect(title.top, greaterThanOrEqualTo(cover.bottom));
    expect(artist.top, greaterThanOrEqualTo(title.bottom - 1));
  });

  testWidgets('글자 200%에서도 격자 칸이 넘치지 않는다', (tester) async {
    await pumpGrid(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('THE BOOK 3'), findsOneWidget);
  });
}
