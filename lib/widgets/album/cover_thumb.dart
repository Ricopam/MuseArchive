import 'dart:io';

import 'package:flutter/cupertino.dart';

import '../../models/album.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import 'edition_widgets.dart';

/// 앨범 커버 썸네일 + 판 종류 테두리(사인반·한정판·초회판·기타). 커버가 없으면 회색 칸.
class CoverThumb extends StatelessWidget {
  const CoverThumb({super.key, required this.album, this.size = 48});

  final Album album;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final path = album.imagePath;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.fromBorderSide(
          editionBorder(context, album.editions, width: size >= 48 ? 2 : 1.5),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: path != null && fileExistsSync(path)
            ? Image.file(
                File(path),
                fit: BoxFit.cover,
                // 표시 크기에 맞춰 디코딩해 목록 스크롤 메모리를 줄인다
                cacheWidth: (size * dpr).round(),
              )
            : _EmptyCover(size: size),
      ),
    );
  }
}

/// 외부 검색 결과의 표지 썸네일(주소로 불러옴). 주소가 없거나 못 불러오면 [CoverThumb]과 같은 회색 칸.
class RemoteCoverThumb extends StatelessWidget {
  const RemoteCoverThumb({super.key, required this.url, this.size = 48});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final empty = _EmptyCover(size: size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: SizedBox.square(
        dimension: size,
        child: url.startsWith('http')
            ? Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: (size * dpr).round(),
                // 불러오는 동안·표지가 없을 때(404) 모두 회색 칸을 둬 줄 높이가 흔들리지 않게 한다
                frameBuilder: (_, child, frame, wasSynchronouslyLoaded) =>
                    frame == null && !wasSynchronouslyLoaded ? empty : child,
                errorBuilder: (_, _, _) => empty,
              )
            : empty,
      ),
    );
  }
}

/// 곡 정보 표지: 이미지 주소면 불러오고, 앱 폴더 사진이면 파일로 보인다(없으면 회색 칸).
/// [grayscale]이면 흑백으로 보여 곡이 아직 꺼져 있음을 나타낸다.
class InfoCoverThumb extends StatelessWidget {
  const InfoCoverThumb({
    super.key,
    required this.cover,
    this.size = 48,
    this.grayscale = false,
  });

  final String cover;
  final double size;
  final bool grayscale;

  /// 채도를 없애는 색 행렬(ITU-R BT.709 밝기 가중치)
  static const ColorFilter _grayscale = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final Widget image = cover.startsWith('http')
        ? RemoteCoverThumb(url: cover, size: size)
        : ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.small),
            child: SizedBox.square(
              dimension: size,
              child: cover.isNotEmpty && fileExistsSync(cover)
                  ? Image.file(
                      File(cover),
                      fit: BoxFit.cover,
                      cacheWidth: (size * dpr).round(),
                    )
                  : _EmptyCover(size: size),
            ),
          );
    if (!grayscale) return image;
    return Opacity(
      opacity: 0.55,
      child: ColorFiltered(colorFilter: _grayscale, child: image),
    );
  }
}

/// 표지가 없는 앨범의 회색 칸
class _EmptyCover extends StatelessWidget {
  const _EmptyCover({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ColoredBox(
      color: t.line,
      child: Center(
        child: Icon(
          CupertinoIcons.music_albums,
          color: t.text2,
          size: size / 2,
        ),
      ),
    );
  }
}

/// 여러 앨범에 실린 곡: 커버를 최대 3장 비켜 겹친다(시안 thumb-stack)
class CoverStack extends StatelessWidget {
  const CoverStack({super.key, required this.albums, this.size = 56});

  final List<Album> albums;
  final double size;

  static const double _step = 6;

  @override
  Widget build(BuildContext context) {
    final shown = albums.take(3).toList();
    if (shown.length <= 1) {
      return shown.isEmpty
          ? SizedBox(width: size, height: size)
          : CoverThumb(album: shown.single, size: size);
    }
    final thumb = size - _step * 2;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: _step * i,
              top: _step * i,
              child: DecoratedBox(
                // 겹친 커버 사이를 바탕색 선으로 나눈다
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.small + 2),
                  border: Border.all(color: context.tokens.surface, width: 2),
                ),
                child: CoverThumb(album: shown[i], size: thumb),
              ),
            ),
        ],
      ),
    );
  }
}
