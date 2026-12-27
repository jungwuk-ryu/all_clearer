import 'package:allclearer/app/ui/practice/captcha.dart';
import 'package:allclearer/app/ui/widgets/controls.dart';
import 'package:allclearer/app/ui/practice/seat_map.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

void main() {
  testWidgets('손끝 맞추기', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapText('연습');
    await stage.tapText('손끝 맞추기');
    await stage.shoot('60-timing-intro');
    final start = stage.world.clock.us;
    await tester.tap(await stage.reveal(find.text('시작하기')));
    var beat = start + 3400000;
    for (var round = 0; round < 8; round++) {
      // 매번 조금씩 다르게, 신호보다 30ms 일찍 눌러 45ms 늦게 뗍니다.
      final wobble = [0, 9000, -7000, 14000, -12000, 4000, -3000, 8000][round];
      await stage.runUntil(beat - 30000 + wobble, leadUs: 0);
      final gesture = await tester.startGesture(
          tester.getCenter(find.byType(EditableText).evaluate().isEmpty
              ? find.text('손끝 맞추기').last
              : find.byType(EditableText)) +
              const Offset(0, 260));
      await stage.runUntil(beat + 45000 + wobble, leadUs: 0);
      await gesture.up();
      if (round == 4) await stage.shoot('61-timing-running');
      beat += 3000000;
    }
    await stage.run(const Duration(seconds: 2));
    await stage.shoot('62-timing-result');
    await stage.close();
  });

  testWidgets('보안문자', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapText('연습');
    await stage.tapText('보안문자');
    await stage.shoot('63-captcha-intro');
    await stage.tapText('시작하기');
    final keyboard = stage.device.size.height < 480 ? 200.0 : 300.0;
    await stage.keyboard(keyboard);
    for (var i = 0; i < 5; i++) {
      if (i == 1) {
        await stage.shoot('64-captcha');
        expect(tester.getRect(find.byType(EditableText)).bottom,
            lessThan(stage.device.size.height - keyboard - 12),
            reason: '입력 칸이 키보드에 가리면 안 됩니다');
      }
      expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
          reason: '${i + 1}번째 문제도 칸을 누르지 않고 바로 적을 수 있어야 합니다');
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<CaptchaPainter>()
          .last;
      await tester.enterText(find.byType(EditableText).last, painter.text);
      await stage.run(const Duration(milliseconds: 900));
    }
    await stage.shoot('65-captcha-result');
    await stage.close();
  });

  testWidgets('좌석 잡기', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapText('연습');
    await stage.tapText('좌석 잡기');
    await stage.shoot('66-seat-intro');
    await tester.tap(await stage.reveal(find.text('시작하기')));
    await stage.run(const Duration(milliseconds: 400));
    await stage.shoot('67-seat');
    expect(find.byType(SeatPad), findsOneWidget);
    await stage.close();
  });

  testWidgets('실전 리허설', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapText('연습');
    await stage.tapText('실전 리허설');
    await stage.shoot('68-rehearsal-intro');
    // 보안문자는 일부 공연에만 있으므로 켜야 나옵니다.
    await tester.tap(await stage.reveal(find.byType(AppSwitch)));
    await stage.run(const Duration(milliseconds: 500));
    await stage.shoot('68-rehearsal-intro-captcha');
    final begin = await stage.reveal(find.text('13초 뒤 오픈'));
    final start = stage.world.clock.us;
    await tester.tap(begin);
    await stage.runUntil(start + 13000000 - 3200000);
    await stage.shoot('69-rehearsal-count');
    await tester.tap(await stage.reveal(find.text('예매하기')));
    await stage.run(const Duration(milliseconds: 200));
    await stage.shoot('70-rehearsal-early');
    await stage.runUntil(start + 13000000 + 160000);
    await tester.tap(await stage.reveal(find.text('예매하기')));
    await stage.run(const Duration(milliseconds: 700));
    await stage.shoot('71-rehearsal-queue');
    await stage.run(const Duration(seconds: 8));
    await stage.shoot('72-rehearsal-captcha');
    expect(find.byType(CaptchaPad), findsOneWidget);
    await stage.close();
  });

  testWidgets('리허설은 보안문자 없이 좌석으로 간다', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapText('연습');
    await stage.tapText('실전 리허설');
    final begin = await stage.reveal(find.text('13초 뒤 오픈'));
    final start = stage.world.clock.us;
    await tester.tap(begin);
    await stage.runUntil(start + 13000000 + 160000);
    await tester.tap(await stage.reveal(find.text('예매하기')));
    await stage.run(const Duration(seconds: 9));
    expect(find.byType(CaptchaPad), findsNothing);
    expect(find.byType(SeatPad), findsOneWidget);
    tester.widget<SeatPad>(find.byType(SeatPad)).onSecured(0, '2열 3번');
    await stage.run(const Duration(milliseconds: 900));
    await stage.shoot('73-rehearsal-result');
    expect(findWords('대기열 '), findsOneWidget);
    expect(findWords('보안문자'), findsNothing);
    await stage.close();
  });
}
