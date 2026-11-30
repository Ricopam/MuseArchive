import 'package:flutter/material.dart';

/// Discogs 토큰 발급 방법 안내(설정 화면과 앨범 추가의 토큰 넣기 시트가 함께 쓴다)
void showDiscogsTokenHelp(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('API 토큰 발급'),
      content: const Text(
        '1. discogs.com에 로그인\n'
        '2. Settings > Developers\n'
        '3. Generate new token\n'
        '4. 생성된 토큰 복사',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('확인'),
        ),
      ],
    ),
  );
}
