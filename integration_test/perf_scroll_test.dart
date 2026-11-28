// 홈 격자 스크롤 프레임 시간 측정(변경 전·후 같은 조건 비교용).
// 실행: flutter test integration_test/perf_scroll_test.dart -d <에뮬레이터>
// 결과는 로그의 'PERF ' 줄(빌드·래스터 90/99퍼센타일 ms, RSS MB)에 남는다.
// debug 빌드 값이라 절대값보다 같은 조건의 변경 전·후 비교에만 쓴다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:my_album_app/main.dart' as app;
import 'package:my_album_app/models/album.dart';
import 'package:my_album_app/screens/home_screen.dart';
import 'package:my_album_app/services/i_album_repository.dart';
import 'package:my_album_app/viewmodels/home_viewmodel.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const seedPrefix = 'perf-seed-';
  const seedCount = 200;

  testWidgets('홈 격자 스크롤 프레임 시간', (tester) async {
    app.main();
    // 첫 실행은 저장소 초기화가 끝나야 홈이 그려진다
    for (
      var i = 0;
      i < 180 && find.byType(HomeScreen).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    final context = tester.element(find.byType(HomeScreen));
    final repository = context.read<IAlbumRepository>();
    final viewModel = context.read<HomeViewModel>();

    for (var i = 0; i < seedCount; i++) {
      await repository.delete('$seedPrefix$i');
      await repository.add(
        Album(
          id: '$seedPrefix$i',
          title: 'Perf Album $i',
          artists: ['Perf Artist ${i % 20}'],
          formats: [i.isEven ? 'CD' : 'LP'],
        ),
      );
    }
    viewModel.setViewMode(ViewMode.grid2);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    final scrollable = find.byType(Scrollable).last;
    // 엔진 프레임 타이밍을 직접 모은다(VM 서비스 연결 없이 동작)
    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> t) => timings.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(collect);
    for (var round = 0; round < 3; round++) {
      await tester.fling(scrollable, const Offset(0, -1200), 2500);
      await tester.pumpAndSettle();
      await tester.fling(scrollable, const Offset(0, 1200), 2500);
      await tester.pumpAndSettle();
    }
    // 마지막 프레임 타이밍이 전달되도록 잠시 기다린다
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    SchedulerBinding.instance.removeTimingsCallback(collect);

    double pct(List<double> values, double p) {
      final sorted = [...values]..sort();
      if (sorted.isEmpty) return 0;
      return sorted[((sorted.length - 1) * p).round()];
    }

    final build = [
      for (final t in timings) t.buildDuration.inMicroseconds / 1000,
    ];
    final raster = [
      for (final t in timings) t.rasterDuration.inMicroseconds / 1000,
    ];
    String f(double v) => v.toStringAsFixed(1);
    debugPrint(
      'PERF frames=${timings.length} '
      'build90=${f(pct(build, .9))} build99=${f(pct(build, .99))} '
      'raster90=${f(pct(raster, .9))} raster99=${f(pct(raster, .99))} '
      // 스크롤 직후 앱 프로세스 메모리(RSS, MB)
      'rssMB=${(ProcessInfo.currentRss / 1048576).toStringAsFixed(1)}',
    );

    // 측정용으로 심은 앨범은 지운다(에뮬레이터 데이터 원상 복구)
    for (var i = 0; i < seedCount; i++) {
      await repository.delete('$seedPrefix$i');
    }
  });
}
