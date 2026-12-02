import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/widgets/app_sheet.dart';

void main() {
  testWidgets('공통 시트는 아래 내비게이션 바 높이만큼 내용을 띄운다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(onPressed: () {}, child: const Text('저장')),
                  ],
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text('저장')).bottom, lessThanOrEqualTo(852 - 48));
  });

  test('바텀시트는 모두 showAppSheet로 연다(직접 호출하면 내비게이션 바 여백이 빠진다)', () {
    final direct = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.replaceAll(r'\', '/').endsWith('widgets/app_sheet.dart')) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains('showModalBottomSheet')) {
          direct.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(direct, isEmpty);
  });
}
