import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:my_album_app/screens/barcode_scanner_screen.dart';

// 카메라 권한 거부 시 라이브러리 기본 영어 문구가 보이던 결함(회귀)
void main() {
  test('권한 거부는 설정에서 카메라를 허용하라고 안내한다', () {
    final text = scannerErrorMessage(MobileScannerErrorCode.permissionDenied);
    expect(text, contains('카메라 권한'));
    expect(text, contains('설정'));
  });

  test('모든 오류 코드가 한국어 문구를 가진다', () {
    for (final code in MobileScannerErrorCode.values) {
      expect(
        scannerErrorMessage(code),
        isNot(contains('unexpected')),
        reason: '$code',
      );
      expect(scannerErrorMessage(code), matches(RegExp('[가-힣]')));
    }
  });
}
