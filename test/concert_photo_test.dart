import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/utils/design_system.dart';
import 'package:my_album_app/widgets/concert/concert_photo.dart';

void main() {
  Future<int?> decodedWidth(
    WidgetTester tester, {
    required double dpr,
    required Size box,
  }) async {
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppDesign.light,
        home: Center(
          child: SizedBox.fromSize(
            size: box,
            child: const ConcertPhoto(path: 'missing.jpg'),
          ),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image)).image;
    return (image as ResizeImage).width;
  }

  testWidgets('정사각 썸네일은 가로 2:1 사진도 높이가 칸을 채우도록 화면 밀도의 2배로 디코드한다', (
    tester,
  ) async {
    // 예전 고정값(192px)이면 고밀도(3.75배) 폰에서 가로 사진 높이가 108px로 흐려졌다
    expect(await decodedWidth(tester, dpr: 3.75, box: const Size(64, 64)), 480);
  });

  testWidgets('16:9 큰 사진은 칸 비율만큼만 넉넉히 디코드한다', (tester) async {
    expect(await decodedWidth(tester, dpr: 3, box: const Size(320, 180)), 1080);
  });
}
