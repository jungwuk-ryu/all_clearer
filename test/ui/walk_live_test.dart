import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/ui/live/live_panel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

/// 그 글자가 실제로 보이는 정도.
double opacityOf(WidgetTester tester, Finder finder) => tester
    .widgetList<FadeTransition>(
        find.ancestor(of: finder, matching: find.byType(FadeTransition)))
    .fold(1, (value, fade) => value * fade.opacity.value);

void main() {
  testWidgets('카운트다운', (tester) async {
    late int openAt;
    final stage = await Stage.open(tester, Device.current, setUp: (w) {
      fillPractice(w);
      w.store.saveTicket(concertTicket(w.nowUs + 48000000));
      openAt = w.clock.us + 48000000;
    });
    await stage.openFirstTicket();
    await stage.shoot('30-live-near');
    await tester.tap(await stage.reveal(find.byType(SyncGauge)));
    await stage.run(const Duration(milliseconds: 700));
    await stage.shoot('31-sync');
    await stage.tapLabel('닫기');
    await stage.tapGauge('골든 타이밍');
    await stage.shoot('32-golden');
    await stage.tapLabel('닫기');
    await stage.tapGauge('오픈 준비');
    await stage.shoot('33-checklist');
    await stage.tapLabel('닫기');
    await stage.tapLabel('더 보기');
    await stage.shoot('34-options');
    await stage.tapLabel('닫기');
    // 숫자가 해의 자리를 비켜 움직이기 시작할 때는 다른 것이 모두 사라져 있어야 합니다.
    await stage.runUntil(openAt - 11900000);
    for (final part in [
      find.text('서버 시각'),
      find.byType(SyncGauge),
      find.text('예매 페이지 열기'),
    ]) {
      expect(opacityOf(tester, part), 0, reason: '$part');
    }
    await stage.runUntil(openAt - 11000000);
    await stage.shoot('35-live-count-11');
    await stage.runUntil(openAt - 6000000 + 330000);
    await stage.shoot('35-live-count-6');
    expect(findWords('켜지는 순간 누르세요'), findsOneWidget);
    await stage.runUntil(openAt - 2000000 + 20000);
    await stage.shoot('36-live-count-2');
    await stage.runUntil(openAt + 160000);
    await stage.shoot('37-live-go');
    await stage.runUntil(openAt + 5000000);
    await stage.shoot('38-live-after');
    await stage.tapText('잡았어요');
    await stage.run(const Duration(milliseconds: 1800));
    await stage.shoot('39-result-success');
    expect(stage.world.store.stubs.single.success, isTrue);
    expect(stage.world.store.tickets, isEmpty);
    await stage.close();
  });

  testWidgets('놓친 티켓', (tester) async {
    late int openAt;
    final stage = await Stage.open(tester, Device.current, setUp: (w) {
      w.store.saveTicket(concertTicket(w.nowUs + 41000000).copyWith(
        source: const SiteSource('ticket.yes24.com'),
        style: OpenStyle.reload,
      ));
      openAt = w.clock.us + 41000000;
    });
    await stage.openFirstTicket();
    await stage.tapGauge('골든 타이밍');
    await stage.shoot('32-golden-reload');
    await stage.tapLabel('닫기');
    // 새로고침해야 열리는 곳에서는 그렇게 알려 줍니다.
    await stage.runUntil(openAt - 5000000);
    await stage.shoot('35-live-count-reload');
    expect(findWords('켜지는 순간 새로고침하세요'), findsOneWidget);
    await stage.runUntil(openAt + 5000000);
    await stage.tapText('놓쳤어요');
    await stage.run(const Duration(milliseconds: 1800));
    await stage.shoot('40-result-miss');
    await stage.close();
  });

  testWidgets('멀리 남은 티켓과 서버 시계', (tester) async {
    final stage = await Stage.open(tester, Device.current, setUp: (w) {
      w.store.saveTicket(
          concertTicket(w.nowUs + 3 * 86400000000 + 7200000000));
    });
    await stage.openFirstTicket();
    await stage.shoot('41-live-far');
    await tester.tap(find.bySemanticsLabel(RegExp('^오픈까지')));
    await stage.run(const Duration(milliseconds: 600));
    await stage.shoot('42-live-clock-readout');
    await stage.tapLabel('돌아가기');
    await stage.tapText('NOL 티켓');
    await stage.shoot('43-live-site-clock');
    await stage.tapGauge('목표 시각');
    await stage.shoot('44-target');
    expect(RepeatOpening.onTheHour.repeats, isTrue);
    await stage.close();
  });
}
