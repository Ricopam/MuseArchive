import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/widgets/large_title_scaffold.dart';

void main() {
  testWidgets('구역 제목은 화면 읽기에 제목(heading)으로 따로 읽힌다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Scaffold(
          body: ListView(
            children: [
              SectionBlock(
                title: '아티스트',
                trailing: TextButton(
                  onPressed: () {},
                  child: const Text('모두 보기'),
                ),
                child: const Text('내용'),
              ),
            ],
          ),
        ),
      ),
    );

    final node = tester.getSemantics(find.text('아티스트'));
    expect(node.label, '아티스트');
    expect(node, isSemantics(isHeader: true));
    // 안드로이드는 isHeader가 아니라 headingLevel이 1 이상일 때만 제목(heading)으로 알린다
    expect(node.getSemanticsData().headingLevel, 2);
  });

  test('header: true를 쓰는 곳은 모두 headingLevel도 함께 지정한다(안드로이드 heading 누락 방지)', () {
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('header: true')) continue;
        // 같은 Semantics 인자 안(앞뒤 몇 줄)에 headingLevel이 있어야 한다
        final window = lines
            .sublist(
              (i - 3).clamp(0, lines.length),
              (i + 4).clamp(0, lines.length),
            )
            .join(' ');
        if (!window.contains('headingLevel')) {
          missing.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(missing, isEmpty);
  });
}
