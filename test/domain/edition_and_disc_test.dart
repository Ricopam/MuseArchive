import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/domain/disc_layout.dart';
import 'package:my_album_app/domain/edition.dart';
import 'package:my_album_app/domain/media.dart';
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/models/track.dart';
import 'package:my_album_app/services/album_backup_utils.dart';

Track t(String title) => Track(title: title);
Track header(String title) => Track(title: title, isHeader: true);

void main() {
  group('판 종류 이전 규칙', () {
    test('한정판 → 한정판, 특이사항 → 기타, 둘 다, 둘 다 아님', () {
      List<Edition> legacy(bool l, bool s) => Album.fromMap({
        'title': 'x',
        'artists': ['a'],
        'isLimited': l,
        'isSpecial': s,
      }).editions;

      expect(legacy(true, false), [Edition.limited]);
      expect(legacy(false, true), [Edition.other]);
      expect(legacy(true, true), [Edition.limited, Edition.other]);
      expect(legacy(false, false), isEmpty);
    });

    test('새 형식은 판 종류 목록을 그대로 읽고 구버전 두 스위치도 함께 쓴다', () {
      final album = Album(
        title: 'THE BOOK',
        artists: const ['YOASOBI'],
        editions: const [Edition.signed, Edition.firstPress],
      );
      final map = album.toMap();

      expect(map['editions'], ['firstPress', 'signed']);
      expect(map['isLimited'], isFalse);
      expect(map['isSpecial'], isTrue);
      expect(Album.fromMap(map).editions, [Edition.firstPress, Edition.signed]);
    });

    test('모르는 판 종류 코드는 버린다', () {
      final album = Album.fromMap({
        'title': 'x',
        'artists': ['a'],
        'editions': ['signed', 'unknown-code'],
        'isLimited': true,
      });
      expect(album.editions, [Edition.signed]);
    });

    test('구버전 스위치로 바꾸면 해당 판 종류만 넣고 뺀다', () {
      final album = Album(
        title: 'x',
        artists: const ['a'],
        editions: const [Edition.signed],
      );
      expect(album.copyWith(isLimited: true).editions, [
        Edition.limited,
        Edition.signed,
      ]);
      expect(album.copyWith(isSpecial: false).editions, isEmpty);
    });

    test('구버전 백업 항목도 같은 규칙으로 정규화된다', () {
      final normalized = normalizeBackupAlbumMap({
        'title': 'x',
        'artist': 'a',
        'isLimited': 'true',
        'isSpecial': 0,
      });
      expect(Album.fromMap(normalized).editions, [Edition.limited]);
    });

    test('테두리 우선순위: 사인반 > 한정판 > 초회판 > 기타', () {
      expect(
        Edition.borderOf([Edition.other, Edition.limited, Edition.signed]),
        Edition.signed,
      );
      expect(
        Edition.borderOf([Edition.other, Edition.firstPress]),
        Edition.firstPress,
      );
      expect(Edition.borderOf(const []), isNull);
      expect(Edition.describe([Edition.signed, Edition.firstPress]), '초회판·사인반');
    });
  });

  group('매체 판정', () {
    test('원문 표기를 네 매체로 맞추고 한 원문의 여러 매체를 모두 센다', () {
      expect(Medium.of('Vinyl'), Medium.lp);
      expect(Medium.of('2xCD'), Medium.cd);
      expect(Medium.of('Cassette'), isNull);
      expect(Medium.allOf(['CD+Blu-ray', 'LP']), [
        Medium.lp,
        Medium.cd,
        Medium.bluray,
      ]);
    });
  });

  group('디스크·면 구성', () {
    test('머리 행이 없으면 디스크 1장, 번호는 1부터', () {
      final layout = layoutDiscs([t('a'), t('b')], ['CD']);
      expect(layout.sections, hasLength(1));
      expect(layout.sections.single.tracks.map((n) => n.number), ['1', '2']);
      expect(layout.composition, 'CD 1장');
      expect(layout.hasMultipleDiscs, isFalse);
    });

    test('CD + Blu-ray: 디스크마다 번호를 다시 세고 머리 행 매체를 쓴다', () {
      final layout = layoutDiscs(
        [
          header('Disc 1'),
          t('夜に駆ける'),
          t('群青'),
          header('Disc 2 Blu-ray'),
          t('夜に駆ける (Live)'),
        ],
        ['CD', 'Blu-ray'],
      );

      expect(layout.sections.map((s) => s.title), [
        'Disc 1 · CD',
        'Disc 2 · Blu-ray',
      ]);
      expect(layout.sections[1].tracks.single.number, '1');
      expect(layout.composition, 'CD 1장 + Blu-ray 1장');
    });

    test('LP 2장: 면 정보가 없으면 앞뒤로 나눠 A1·B1, 두 번째 장은 C·D', () {
      final layout = layoutDiscs(
        [
          header('Disc 1'),
          t('1'),
          t('2'),
          t('3'),
          header('Disc 2'),
          t('4'),
          t('5'),
        ],
        ['LP'],
      );

      expect(layout.sections.map((s) => s.side), ['A', 'B', 'C', 'D']);
      expect(layout.sections.expand((s) => s.tracks).map((n) => n.number), [
        'A1',
        'A2',
        'B1',
        'C1',
        'D1',
      ]);
      expect(layout.composition, 'LP 2장');
      expect(layout.sections.first.title, 'Disc 1 · LP Side A');
    });

    test('Side B처럼 면만 적힌 머리 행은 앞 LP 디스크에 이어진다', () {
      final layout = layoutDiscs(
        [header('LP Side A'), t('1'), header('Side B'), t('2')],
        ['Vinyl'],
      );
      expect(layout.sections.map((s) => s.discNumber), [1, 1]);
      expect(layout.sections.expand((s) => s.tracks).map((n) => n.number), [
        'A1',
        'B1',
      ]);
      expect(layout.composition, 'LP 1장');
    });

    test('매체를 알 수 없으면 장수만 적는다', () {
      final layout = layoutDiscs(
        [header('Disc 1'), t('a'), header('Disc 2'), t('b')],
        ['CD', 'DVD', 'Blu-ray'],
      );
      expect(layout.composition, '2장');
    });
  });
}
