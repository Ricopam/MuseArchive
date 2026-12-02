import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';

/// 공연 사진을 칸에 꽉 채워(BoxFit.cover) 보인다.
///
/// 사진의 가로·세로 비율은 미리 모르므로, 가로 2:1까지의 사진도 짧은 변이 칸을 채우도록
/// 화면 밀도(devicePixelRatio)와 칸 비율에 맞춰 넉넉히 디코드한다.
/// (예전처럼 너비 192px로 고정하면 고밀도 폰에서 가로 사진의 높이가 108px로 줄어 흐려졌다)
class ConcertPhoto extends StatelessWidget {
  const ConcertPhoto({super.key, required this.path, this.semanticLabel});

  final String path;
  final String? semanticLabel;

  /// 칸을 채워야 하는 가장 넓은 사진 비율(가로:세로). 이보다 넓으면 조금 흐려질 수 있다.
  static const double _widestPhoto = 2;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final width = box.maxWidth.isFinite ? box.maxWidth : 64.0;
        final height = box.maxHeight.isFinite ? box.maxHeight : width;
        final boxAspect = width / height;
        final factor = math.max(1.0, _widestPhoto / boxAspect);
        return Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: (width * dpr * factor).round(),
          semanticLabel: semanticLabel,
          excludeFromSemantics: semanticLabel == null,
          errorBuilder: (context, _, _) => ColoredBox(
            color: context.tokens.line,
            child: Icon(CupertinoIcons.photo, color: context.tokens.text2),
          ),
        );
      },
    );
  }
}

/// 공연 줄·카드의 정사각 썸네일: 사진이 있으면 사진, 없으면 마이크 아이콘
/// (공연 목록 카드와 그룹 상세 공연 줄이 같은 모양을 쓴다)
class ConcertThumb extends StatelessWidget {
  const ConcertThumb({super.key, required this.photoPath, this.size = 48});

  final String? photoPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final path = photoPath;
    final hasPhoto = path != null && fileExistsSync(path);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: SizedBox.square(
        dimension: size,
        child: hasPhoto
            ? ConcertPhoto(path: path)
            : ColoredBox(
                color: t.brandTint,
                child: Icon(CupertinoIcons.music_mic, color: t.brandText),
              ),
      ),
    );
  }
}
