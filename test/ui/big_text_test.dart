import 'package:allclearer/app/ui/design/app_icons.dart';
import 'package:allclearer/app/ui/design/tokens.dart';
import 'package:allclearer/app/ui/editor/site_picker.dart';
import 'package:allclearer/app/ui/live/live_screen.dart';
import 'package:allclearer/app/ui/live/result_scene.dart';
import 'package:allclearer/app/ui/widgets/buttons.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fonts.dart';
import '../support/samples.dart';
import '../support/stage.dart';

/// 기기에서 글자를 키워 쓰는 사람에게도 잘리는 글이 없어야 합니다.
void main() {
  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject<RenderParagraph>(find.text(text));

  Future<void> narrow(WidgetTester tester, double width, Widget child) =>
      tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: AppColorsScope(
            colors: AppColors.light,
            child: Center(child: SizedBox(width: width, child: child)),
          ),
        ),
      ));

  testWidgets('버튼 이름은 잘리지 않고 작아진다', (tester) async {
    await tester.runAsync(loadAppFonts);
    await narrow(tester, 128,
        AppButton('잡았어요', icon: AppIcons.confetti, onTap: () {}));
    expect(paragraph(tester, '잡았어요').didExceedMaxLines, isFalse);
    final button = tester.getRect(find.byType(AppButton));
    final label = tester.getRect(find.text('잡았어요'));
    expect(button.expandToInclude(label), button);
    expect(tester.getRect(find.byIcon(AppIcons.confetti)).right,
        lessThan(label.left));
  });

  testWidgets('예매처 이름은 조금 작아지고, 아주 길 때만 잘린다', (tester) async {
    await tester.runAsync(loadAppFonts);
    const mark = SizedBox.square(dimension: 54);
    await narrow(tester, 64, const TileLabel(mark: mark, text: 'YES24 티켓'));
    expect(paragraph(tester, 'YES24 티켓').didExceedMaxLines, isFalse);
    expect(tester.getSize(find.byType(TileLabel)).width, 64);
    const long = '올리브영 온라인몰 블랙 프라이데이 선착순';
    await narrow(tester, 64, const TileLabel(mark: mark, text: long));
    expect(paragraph(tester, long).didExceedMaxLines, isTrue);
    expect(tester.getRect(find.text(long)).height, greaterThan(11));
  });

  for (final (device, text) in [
    (Device.small, 1.0),
    (Device.small, 1.5),
    (Device.buttons, 1.3),
    (Device.landscape, 1.0),
    (Device.foldBook, 1.0),
  ]) {
    testWidgets('긴 공연 이름도 끝까지 보인다: ${device.name} ×$text', (tester) async {
      const name = '별빛밴드 〈첫눈〉 앙코르 콘서트 - 서울 2일차';
      final stage = await Stage.open(tester, device, text: text, setUp: (w) {
        for (final (i, id) in const ['a', 'b'].indexed) {
          w.store.saveTicket(concertTicket(w.nowUs + 600000000 + i * 3600000000,
              id: id, title: name));
        }
      });
      void whole(String where) {
        final titles = tester.renderObjectList<RenderParagraph>(find.descendant(
            of: findWords(name), matching: find.byType(RichText)));
        expect(titles, isNotEmpty);
        for (final title in titles) {
          expect(title.didExceedMaxLines, isFalse, reason: where);
        }
      }

      whole('홈');
      await stage.shoot('80-long-home');
      await stage.openFirstTicket();
      whole('카운트다운');
      await stage.shoot('81-long-live');
      await stage.close();
    });
  }

  for (final device in Device.all) {
    testWidgets('글이 넘쳐도 연습을 시작하는 버튼은 보인다: ${device.name}', (tester) async {
      final stage =
          await Stage.open(tester, device, text: 1.5, setUp: fillWorld);
      await stage.tapText('연습');
      await stage.tapText('실전 리허설');
      expect(find.text('13초 뒤 오픈').hitTestable(), findsOneWidget);
      await stage.close();
    });
  }

  for (final device in Device.all) {
    for (final text in [1.0, 1.3, 1.5]) {
      testWidgets('카운트다운부터 결과까지 글과 버튼이 다 보인다: ${device.name} ×$text',
          (tester) async {
        late int openAt;
        final stage = await Stage.open(tester, device, text: text, setUp: (w) {
          w.store.saveTicket(concertTicket(w.nowUs + 15000000));
          openAt = w.clock.us + 15000000;
        });
        await stage.openFirstTicket();
        // 머리글과 조작 영역은 넘치면 밀리도록 만들어 두었습니다. 밀 것이 남아
        // 있다면 어딘가 잘려 보인다는 뜻입니다.
        void whole(Type screen, int parts, String button) {
          expect(find.text(button).hitTestable(), findsOneWidget,
              reason: button);
          final scrolls = tester.stateList<ScrollableState>(find.descendant(
              of: find.byType(screen), matching: find.byType(Scrollable)));
          expect(scrolls, hasLength(parts));
          for (final part in scrolls) {
            expect(part.position.maxScrollExtent, 0, reason: button);
          }
        }

        whole(LiveScreen, 2, '예매 페이지 열기');
        await stage.runUntil(openAt + 4500000);
        whole(LiveScreen, 2, '놓쳤어요');
        await stage.tapText('놓쳤어요');
        await stage.run(const Duration(seconds: 3));
        whole(ResultScene, 1, '취소표에 다시 도전');
        whole(ResultScene, 1, '닫기');
        await stage.close();
      });
    }
  }
}
