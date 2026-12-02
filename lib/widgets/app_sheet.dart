import 'package:flutter/material.dart';

/// 앱 공통 바텀시트. 모든 시트는 이 함수로 연다(test/app_sheet_test.dart가 직접 호출을 막는다).
///
/// Flutter 바텀시트는 아래쪽 시스템 영역(3버튼·제스처 내비게이션 바)을 비워 주지 않는다
/// (`useSafeArea: true`도 `SafeArea(bottom: false)`). 그래서 시트 내용 아래에 그 높이만큼 여백을 둬
/// 버튼이 바 밑에 깔리지 않게 한다. 키보드가 올라오면 아래 안전 여백은 0이 되므로
/// 시트가 따로 더하는 키보드 높이(viewInsets)와 겹치지 않는다.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    builder: (sheet) =>
        SafeArea(top: false, left: false, right: false, child: builder(sheet)),
  );
}
