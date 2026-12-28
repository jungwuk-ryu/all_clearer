import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/ui/live/live_panel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

/// 어느 시계로 세고 있는지, 왜 그런지 말해 주는 시트.
void main() {
  Future<Stage> open(
    WidgetTester tester, {
    required int aheadUs,
    int inUs = 900000000,
  }) async {
    final stage = await Stage.open(tester, Device.current, setUp: (w) {
      w.backend.serverAheadUs = aheadUs;
      w.store.saveTicket(concertTicket(w.nowUs + inUs));
    });
    await stage.openFirstTicket();
    await tester.tap(await stage.reveal(find.byType(SyncGauge)));
    await stage.run(const Duration(milliseconds: 700));
    return stage;
  }

  testWidgets('늘 같은 만큼 늦는 서버는 까닭을 밝히고 고를 수 있게 한다', (tester) async {
    final stage = await open(tester, aheadUs: -500000);
    expect(findWords('멜론티켓 서버가 알려주는 시각은 표준시보다 500ms 늦어요.'),
        findsOneWidget);
    expect(find.textContaining('기준'), findsWidgets);
    await stage.shoot('31-sync-behind');

    final world = stage.world;
    int beat() => world.pip.scene!.openAtUs;
    final before = beat();
    await stage.tapText('서버');
    expect(findWords('아래에서 고른 대로 서버 시계로 세고 있어요.'), findsOneWidget);
    expect(beat() - before, closeTo(500000, 1000));
    expect(world.store.tickets.single.basis.name, 'server');

    await stage.tapText('자동');
    expect(findWords('아래에서 고른 대로 서버 시계로 세고 있어요.'), findsNothing);
    expect(beat(), before);
    await stage.close();
  });

  testWidgets('다시 재지 못했으면 앞서 잰 값을 쓰고 있다고 말한다', (tester) async {
    final stage = await open(tester, aheadUs: 2310000);
    final headline = findWords('멜론티켓 서버는 표준시보다 2.3초 빨라요.');
    expect(headline, findsOneWidget);
    final world = stage.world;
    final before = world.pip.scene!.openAtUs;

    world.backend.failure = SyncFailure.timeout;
    await stage.tapText('다시 맞추기');
    await stage.run(const Duration(seconds: 1));
    expect(world.backend.siteCalls, 2);
    expect(headline, findsOneWidget);
    expect(findWords('이번에는 서버가 대답하지 않아, 앞서 잰 값을 그대로 쓰고 있어요.'),
        findsOneWidget);
    expect(world.pip.scene!.openAtUs, before);
    await stage.close();
  });

  testWidgets('오픈이 코앞이면 버튼이 이대로 센다고 말한다', (tester) async {
    final stage = await open(tester, aheadUs: 0, inUs: 30000000);
    final world = stage.world;
    int left() => world.pip.scene!.beatAtUs - world.clock.nowUs();
    while (left() > 16000000) {
      await stage.run(const Duration(milliseconds: 500));
    }
    final calls = world.backend.siteCalls;
    await stage.tapText('다시 맞추기');
    expect(find.text('곧 열려요. 이대로 셀게요'), findsOneWidget);
    expect(find.text('다시 맞추기'), findsNothing);
    expect(world.backend.siteCalls, calls);
    await stage.shoot('32-sync-too-late');

    while (left() > -4000000) {
      await stage.run(const Duration(milliseconds: 500));
    }
    await stage.tapText('다시 맞추기');
    await stage.run(const Duration(seconds: 1));
    expect(world.backend.siteCalls, calls + 1);
    await stage.close();
  });
}
