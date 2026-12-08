import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';

import 'memory_record_store.dart';

Concert _concert(List<ConcertSong> songs) => Concert(
  id: 'c',
  name: '공연',
  artist: '初音ミク',
  date: '2025-08-01',
  venue: '',
  songs: songs,
  source: ConcertSource.manual,
  createdAt: DateTime(2026),
);

const _info = SongInfo(
  album: 'UNDEAD',
  artist: 'YOASOBI',
  year: '2024',
  cover: 'https://img.example/undead.jpg',
  from: 'VocaDB',
);

void main() {
  group('곡 정보 저장 형식', () {
    test('곡 정보는 저장했다 읽어도 같다', () {
      const song = ConcertSong(id: 's', title: 'UNDEAD', info: _info);
      final read = ConcertSong.fromMap(song.toMap());
      expect(read.info, _info);
    });

    test('옛 기록(info 없음)은 곡 정보 없이 읽고 저장할 때도 키를 만들지 않는다', () {
      final read = ConcertSong.fromMap({'id': 's', 'title': 'UNDEAD'});
      expect(read.info, isNull);
      expect(read.toMap().containsKey('info'), isFalse);
    });

    test('앨범 이름이 비었거나 형식이 틀리면 곡 정보 없음으로 본다', () {
      expect(SongInfo.fromMap({'album': '  ', 'cover': 'x'}), isNull);
      expect(SongInfo.fromMap('UNDEAD'), isNull);
      expect(SongInfo.fromMap({'album': 'A', 'year': 2024})?.year, '2024');
    });

    test('발매일에서 네 자리 연도만 뽑는다', () {
      expect(SongInfo.yearOf('2017.5.24'), '2017');
      expect(SongInfo.yearOf('2021-03-01'), '2021');
      expect(SongInfo.yearOf(''), '');
    });

    test('곡을 앨범에 연결해도 붙인 곡 정보는 남는다', () {
      const song = ConcertSong(id: 's', title: 'UNDEAD', info: _info);
      final linked = song.withLink(
        const SongLink(albumId: 'a', trackId: 't', trackTitle: 'UNDEAD'),
      );
      expect(linked.info, _info);
    });
  });

  group('곡 정보 붙이기·빼기', () {
    late List<String> removed;
    late ConcertsViewModel vm;

    setUp(() async {
      removed = [];
      vm = ConcertsViewModel(
        MemoryRecordStore<Concert>(
          fromMap: Concert.fromMap,
          toMap: (c) => c.toMap(),
          idOf: (c) => c.id,
        ),
        persistSongCover: (path) async => 'saved/$path',
        removePhoto: (path) async => removed.add(path),
      );
      await vm.update(
        _concert(const [
          ConcertSong(id: 's1', title: 'UNDEAD'),
          ConcertSong(id: 's2', title: 'アイドル'),
        ]),
      );
    });

    test('붙이면 그 곡에만 저장되고 이전 값(없음)을 돌려준다', () async {
      final previous = await vm.setSongInfo('c', 's1', _info);
      expect(previous, isNull);
      expect(vm.byId('c')!.songs[0].info, _info);
      expect(vm.byId('c')!.songs[1].info, isNull);
      // 곡 정보는 연결(해금)을 만들지 않는다
      expect(vm.byId('c')!.songs[0].link, isNull);
    });

    test('빼면 이전 곡 정보를 돌려주고 파일은 바로 지우지 않는다', () async {
      const local = SongInfo(album: 'A', cover: 'concert_song_covers/a.jpg');
      await vm.setSongInfo('c', 's1', local);
      final previous = await vm.setSongInfo('c', 's1', null);
      expect(previous, local);
      expect(vm.byId('c')!.songs[0].info, isNull);
      expect(removed, isEmpty);
    });

    test('표지 정리: 이미지 주소·지금도 쓰는 표지는 남기고 앱 폴더 표지만 지운다', () async {
      const local = SongInfo(album: 'A', cover: 'concert_song_covers/a.jpg');
      await vm.discardSongCover(_info);
      await vm.discardSongCover(local, current: local.withCover(local.cover));
      expect(removed, isEmpty);
      await vm.discardSongCover(local, current: _info);
      expect(removed, ['concert_song_covers/a.jpg']);
    });

    test('공연을 지우면 곡별 앱 폴더 표지도 지운다', () async {
      await vm.setSongInfo(
        'c',
        's1',
        const SongInfo(album: 'A', cover: 'concert_song_covers/a.jpg'),
      );
      await vm.setSongInfo('c', 's2', _info);
      await vm.delete('c');
      expect(removed, ['concert_song_covers/a.jpg']);
    });

    test('없는 공연·곡이면 아무것도 바꾸지 않는다', () async {
      expect(await vm.setSongInfo('x', 's1', _info), isNull);
      expect(await vm.setSongInfo('c', 'x', _info), isNull);
      expect(vm.byId('c')!.songs.every((s) => s.info == null), isTrue);
    });

    test('사진 보관함 표지는 주입한 저장 함수로 복사한다', () async {
      expect(await vm.persistSongCover('pick.jpg'), 'saved/pick.jpg');
    });
  });
}
