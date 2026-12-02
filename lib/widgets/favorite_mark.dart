import 'package:flutter/cupertino.dart';

import '../utils/design_system.dart';

/// 즐겨찾은 곡 표시: 줄 오른쪽(꺾쇠 앞)의 작은 채운 별. 누르는 버튼이 아니라 상태 표시다.
/// 화면 읽기에는 '즐겨찾기'로 읽혀 줄 이름 뒤에 붙는다.
class FavoriteMark extends StatelessWidget {
  const FavoriteMark({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '즐겨찾기',
    child: Icon(
      CupertinoIcons.star_fill,
      key: const ValueKey('favorite-mark'),
      size: 16,
      color: context.tokens.brand,
    ),
  );
}
