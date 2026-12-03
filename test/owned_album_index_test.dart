import 'package:flutter_test/flutter_test.dart';
import 'package:my_album_app/domain/song_album_candidates.dart';
import 'package:my_album_app/models/album.dart';

void main() {
  group('Discogs 제목 나누기', () {
    test("'아티스트 - 제목'을 둘로 나눈다", () {
      final r = splitDiscogsTitle('YOASOBI - THE BOOK', '');
      expect(r.title, 'THE BOOK');
      expect(r.artist, 'YOASOBI');
    });

    test('아티스트를 이미 알거나 구분자가 없으면 그대로 둔다', () {
      expect(splitDiscogsTitle('A - B', 'X'), (title: 'A - B', artist: 'X'));
      expect(splitDiscogsTitle('THE BOOK', ''), (
        title: 'THE BOOK',
        artist: '',
      ));
    });
  });

  group('가진 앨범 색인', () {
    final index = OwnedAlbumIndex([
      Album(title: 'THE BOOK', artists: ['YOASOBI']),
      Album(title: '', artists: ['누군가']),
    ]);

    test('제목·아티스트가 모두 맞으면 가진 앨범으로 본다', () {
      expect(index.match('the book', 'YOASOBI, ikura'), isNotNull);
    });

    test('다른 아티스트의 같은 이름 앨범은 막지 않는다', () {
      expect(index.match('THE BOOK', 'Other Band'), isNull);
    });

    test('아티스트를 모르면 막지 않는다', () {
      expect(index.match('THE BOOK', ''), isNull);
    });

    test('빈 제목은 일치로 보지 않는다', () {
      expect(index.match('', '누군가'), isNull);
    });
  });
}
