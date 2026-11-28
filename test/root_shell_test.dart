import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/screens/root_shell.dart';
import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/widgets/floating_tab_bar.dart';

/// 탭 상태 유지 확인용: 누를 때마다 숫자가 오르는 화면
class _CounterTab extends StatefulWidget {
  const _CounterTab(this.name);
  final String name;

  @override
  State<_CounterTab> createState() => _CounterTabState();
}

class _CounterTabState extends State<_CounterTab> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        TextButton(
          onPressed: () => setState(() => _count++),
          child: Text('${widget.name} $_count'),
        ),
        for (var i = 0; i < 60; i++) SizedBox(height: 40, child: Text('$i')),
      ],
    ),
  );
}

void main() {
  final tabs = <RootTab>[
    RootTab(
      item: const TabBarItem(
        label: '첫째',
        icon: CupertinoIcons.square,
        selectedIcon: CupertinoIcons.square_fill,
      ),
      builder: (_) => const _CounterTab('첫째'),
    ),
    RootTab(
      item: const TabBarItem(
        label: '둘째',
        icon: CupertinoIcons.circle,
        selectedIcon: CupertinoIcons.circle_fill,
      ),
      builder: (_) => const _CounterTab('둘째'),
    ),
  ];

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: RootShell(tabs: tabs),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('탭을 바꿔도 이전 탭 상태가 유지된다', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('첫째 0'));
    await tester.pump();
    expect(find.text('첫째 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-둘째')));
    await tester.pumpAndSettle();
    expect(find.text('둘째 0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-첫째')));
    await tester.pumpAndSettle();
    expect(find.text('첫째 1'), findsOneWidget);
  });

  testWidgets('첫 탭이 아니면 뒤로 가기가 첫 탭으로 돌아간다', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const ValueKey('tab-둘째')));
    await tester.pumpAndSettle();
    expect(find.text('둘째 0'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('첫째 0'), findsOneWidget);
  });

  testWidgets('아래로 스크롤하면 탭바가 작아지고 위로 올리면 돌아온다', (tester) async {
    await pumpShell(tester);
    double barHeight() =>
        tester.getSize(find.byKey(const ValueKey('floating-tab-bar'))).height;
    final fullHeight = barHeight();
    expect(find.text('첫째'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(), lessThan(fullHeight));
    expect(find.text('첫째'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(barHeight(), fullHeight);
    expect(find.text('첫째'), findsOneWidget);
  });

  testWidgets('탭마다 스크롤 컨트롤러가 따로라 스크롤 막대 오류가 없다(회귀)', (tester) async {
    // 실기기 e2e에서 잡힌 결함: 숨겨 둔 탭의 목록까지 기본 컨트롤러 하나를 함께 써
    // 'ScrollController attached to more than one ScrollPosition' 오류가 났다
    Widget plainList(BuildContext _) => Scaffold(
      body: ListView(children: [for (var i = 0; i < 80; i++) Text('$i')]),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        scrollBehavior: const AppScrollBehavior(),
        home: RootShell(
          tabs: [
            RootTab(item: tabs[0].item, builder: plainList),
            RootTab(item: tabs[1].item, builder: plainList),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('tab-둘째')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-첫째')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('탭바가 줄어드는 동안 탭 화면 여백이 바뀌지 않아 다시 빌드되지 않는다(회귀)', (tester) async {
    // 실측 결함: 탭바 높이 애니메이션이 매 프레임 MediaQuery 여백을 바꿔
    // 홈 전체가 다시 빌드됐다(스크롤 빌드 90퍼센타일 15ms → 40ms)
    var paddingBuilds = 0;
    Widget tab(BuildContext _) => Scaffold(
      body: Column(
        children: [
          Builder(
            builder: (context) {
              MediaQuery.paddingOf(context);
              paddingBuilds++;
              return const SizedBox.shrink();
            },
          ),
          Expanded(
            child: ListView(
              children: [for (var i = 0; i < 80; i++) Text('$i')],
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: RootShell(
          tabs: [
            RootTab(item: tabs[0].item, builder: tab),
            RootTab(item: tabs[1].item, builder: tab),
          ],
        ),
      ),
    );
    final before = paddingBuilds;
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(paddingBuilds - before, 0);
  });

  group('AppDesign', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    test('HIG 글자 크기 체계와 Pretendard 글꼴을 쓴다', () {
      final text = AppDesign.light.textTheme;
      expect(text.displayLarge?.fontSize, 34);
      expect(text.titleLarge?.fontSize, 22);
      expect(text.bodyLarge?.fontSize, 17);
      expect(text.bodyMedium?.fontSize, 15);
      expect(text.bodySmall?.fontSize, 13);
      expect(text.bodyLarge?.fontFamily, AppDesign.fontFamily);
    });

    test('밝은·어두운 테마의 본문·보조 글이 배경 대비 4.5:1 이상이다', () {
      for (final t in [AppTokens.light, AppTokens.dark]) {
        for (final bg in [t.bg, t.surface]) {
          expect(contrast(t.text1, bg), greaterThanOrEqualTo(4.5));
          expect(contrast(t.text2, bg), greaterThanOrEqualTo(4.5));
          expect(contrast(t.brandText, bg), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('스프링 곡선은 0에서 시작해 1에서 끝난다', () {
      expect(AppMotion.curve.transform(0), 0);
      expect(AppMotion.curve.transform(1), closeTo(1, 0.01));
    });
  });
}
