import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/domain/edition.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/widgets/album/album_preview.dart';
import 'package:my_album_app/widgets/album/edition_widgets.dart';

void main() {
  testWidgets('판 종류 칩은 여러 개를 고르고 다시 눌러 뺄 수 있다', (tester) async {
    var selected = <Edition>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => EditionChips(
              selected: selected,
              onChanged: (v) => setState(() => selected = v),
            ),
          ),
        ),
      ),
    );
    expect(find.text('고르지 않으면 통상판'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edition-signed')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('edition-firstPress')));
    await tester.pump();
    expect(selected, [Edition.firstPress, Edition.signed]);
    expect(find.text('초회판·사인반'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edition-signed')));
    await tester.pump();
    expect(selected, [Edition.firstPress]);
  });

  testWidgets('테두리는 우선순위가 가장 높은 판 종류 색 하나만 쓴다', (tester) async {
    late BorderSide border;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Builder(
          builder: (context) {
            border = editionBorder(context, const [
              Edition.limited,
              Edition.signed,
            ]);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(border.color, AppTokens.light.danger);
  });

  testWidgets('보관함 목록 커버도 판 종류 테두리를 그린다', (tester) async {
    Color? borderOf(List<Edition> editions) {
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(AlbumPreviewCover),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        ),
      );
      final border = (box.decoration as BoxDecoration).border as Border;
      return border.top == BorderSide.none ? null : border.top.color;
    }

    for (final (editions, expected) in [
      (const [Edition.limited], AppTokens.light.editionGold),
      (const <Edition>[], null),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppDesign.light,
          home: AlbumPreviewCover(
            album: Album(title: 't', artists: const ['a'], editions: editions),
            size: 42,
          ),
        ),
      );
      expect(borderOf(editions), expected);
    }
  });

  test('한정판 테두리는 경고색(황토)이 아닌 금색이다', () {
    for (final tokens in [AppTokens.light, AppTokens.dark]) {
      final color = editionColor(Edition.limited, tokens);
      expect(color, tokens.editionGold);
      expect(color, isNot(tokens.warning));
    }
  });

  test('한정판 금색은 두 테마 카드색 위에서 그래픽 대비 3:1 이상이다', () {
    double contrast(Color a, Color b) {
      final l = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (l.last + 0.05) / (l.first + 0.05);
    }

    for (final t in [AppTokens.light, AppTokens.dark]) {
      expect(contrast(t.editionGold, t.surface), greaterThanOrEqualTo(3));
    }
  });
}
