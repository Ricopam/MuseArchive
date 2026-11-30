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
  });
}
