import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:my_album_app/models/concert.dart';
import 'package:my_album_app/models/song_decision.dart';
import 'package:my_album_app/viewmodels/album_links_viewmodel.dart';
import 'package:my_album_app/viewmodels/concerts_viewmodel.dart';
import 'package:my_album_app/viewmodels/song_decisions_viewmodel.dart';

import 'memory_record_store.dart';

/// 모든 곡·곡 상세가 읽는 뷰모델(같은 곡 결정·같은 앨범 묶음·공연)을 메모리 저장소로 제공한다
List<SingleChildWidget> songProviders({List<Concert> concerts = const []}) {
  final concertStore = MemoryRecordStore<Concert>(
    fromMap: Concert.fromMap,
    toMap: (c) => c.toMap(),
    idOf: (c) => c.id,
  );
  for (final c in concerts) {
    concertStore.put(c);
  }
  return [
    ChangeNotifierProvider(
      create: (_) => SongDecisionsViewModel(
        MemoryRecordStore<SongDecision>(
          fromMap: SongDecision.fromMap,
          toMap: (d) => d.toMap(),
          idOf: (d) => d.id,
        ),
      ),
    ),
    ChangeNotifierProvider(
      create: (_) => AlbumLinksViewModel(
        MemoryRecordStore<AlbumLink>(
          fromMap: AlbumLink.fromMap,
          toMap: (l) => l.toMap(),
          idOf: (l) => l.id,
        ),
      ),
    ),
    ChangeNotifierProvider(create: (_) => ConcertsViewModel(concertStore)),
  ];
}
