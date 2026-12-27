import 'dart:async';

import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/ui/design/tokens.dart';
import 'package:allclearer/app/ui/editor/ticket_editor.dart';
import 'package:allclearer/app/ui/editor/time_wheel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

/// 바퀴가 가리키는 시각과 저장되는 시각은 언제나 같아야 합니다. 어긋나면 엉뚱한 시각을
/// 세고 있는데도 알 길이 없습니다.
void main() {
  /// 지금 바퀴들이 가리키는 값.
  List<int> shown(WidgetTester tester) => [
        for (final wheel in tester.widgetList<ListWheelScrollView>(
            find.byType(ListWheelScrollView)))
          (wheel.controller! as FixedExtentScrollController).selectedItem % 60,
      ];

  Finder wheel(int index) => find.byType(ListWheelScrollView).at(index);

  group('바퀴만', () {
    late int seconds;
    late StateSetter update;

    Future<void> open(WidgetTester tester, int start) async {
      seconds = start;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: AppColorsScope(
          colors: AppColors.light,
          child: Center(
            child: SizedBox(
              width: 360,
              child: StatefulBuilder(builder: (context, setState) {
                update = setState;
                return TimeWheel(
                  seconds: seconds,
                  parts: WheelPart.values,
                  onChanged: (s) => setState(() => seconds = s),
                );
              }),
            ),
          ),
        ),
      ));
    }

    void agree(WidgetTester tester, String reason) {
      final [h, m, s] = shown(tester);
      expect(seconds, h % 24 * 3600 + m * 60 + s, reason: reason);
    }

    testWidgets('두 바퀴를 한꺼번에 굴려도 하나도 놓치지 않는다', (tester) async {
      await open(tester, 20 * 3600);
      final fingers = [
        for (final i in [0, 1])
          await tester.startGesture(tester.getCenter(wheel(i))),
      ];
      for (var step = 0; step < 6; step++) {
        for (final finger in fingers) {
          await finger.moveBy(const Offset(0, -30));
        }
        await tester.pump(const Duration(milliseconds: 16));
        agree(tester, '굴리는 중 $step');
      }
      for (final finger in fingers) {
        await finger.up();
      }
      await tester.pumpAndSettle();
      agree(tester, '멈춘 뒤');
      expect(shown(tester), isNot([20, 0, 0]));
    });

    testWidgets('시각을 골라 바퀴가 도는 중에 하나를 붙잡아도 맞는다', (tester) async {
      await open(tester, 20 * 3600 + 30 * 60 + 15);
      update(() => seconds = 9 * 3600);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final finger = await tester.startGesture(tester.getCenter(wheel(0)));
      await tester.pump(const Duration(milliseconds: 40));
      await finger.up();
      await tester.pumpAndSettle();
      agree(tester, '붙잡은 바퀴는 멈춘 곳, 나머지는 고른 시각');
      expect(shown(tester).sublist(1), [0, 0]);
    });

    testWidgets('밖에서 고른 시각은 되묻지 않고 그대로 따른다', (tester) async {
      await open(tester, 20 * 3600);
      update(() => seconds = 10 * 3600 + 5 * 60);
      await tester.pumpAndSettle();
      expect(shown(tester), [10, 5, 0]);
      expect(seconds, 10 * 3600 + 5 * 60);
    });
  });

  testWidgets('한 번, 매시, 매분을 오가도 보이는 시각이 저장된다', (tester) async {
    final stage = await Stage.open(tester, Device.phone,
        setUp: (w) => w.store.saveTicket(concertTicket(w.nowUs + 600000000)
            .copyWith(opening: OnceOpening.at(kst(2027, 1, 8, 20)))));
    final ticket = stage.world.store.tickets.single;
    unawaited(TicketEditor.open(stage.context, ticket: ticket));
    await stage.run(const Duration(milliseconds: 700));
    for (final tab in ['매시', '매분', '한 번']) {
      await stage.tapText(tab);
      await stage.run(const Duration(milliseconds: 500));
    }
    expect(shown(tester), [20, 0, 0]);
    await stage.tapText('고친 내용 저장');
    expect(stage.world.store.ticket(ticket.id)!.opening,
        OnceOpening.at(kst(2027, 1, 8, 20)));
    await stage.close();
  });
}
