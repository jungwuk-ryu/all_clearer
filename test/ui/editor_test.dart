import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/sites.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:allclearer/app/ui/editor/ticket_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

/// 공지로 채운 칸을 손으로 고치고, 다른 오픈으로 바꾸는 일.
void main() {
  const first = 'https://ticket.melon.com/performance/index.htm?prodId=210';
  const second = 'https://ticket.melon.com/performance/index.htm?prodId=211';
  const mine = 'https://ticket.melon.com/performance/index.htm?prodId=999';

  /// 선예매와 일반예매를 [at]과 [then]에서 파는 공지.
  String notice(String at, String then) => '''
[티켓 오픈 안내]
2027 별빛밴드 단독 콘서트 〈첫눈〉

■ 선예매: 2027년 1월 13일(수) 오후 8시 / $at
■ 일반 예매: 2027년 1월 15일(금) 오후 8시 / $then
''';

  late Stage stage;

  /// 편집기의 목록을 밀어 찾습니다. 시각을 고르는 바퀴는 밀지 않습니다.
  Future<Finder> look(Finder finder) async {
    final list = tester(stage)
        .stateList<ScrollableState>(find.descendant(
            of: find.byType(TicketEditor),
            matching: find.byWidgetPredicate((w) =>
                w is Scrollable && w.axisDirection == AxisDirection.down)))
        .first
        .position;
    for (var at = 0.0; finder.hitTestable().evaluate().isEmpty; at += 120) {
      expect(at, lessThan(list.maxScrollExtent + 120), reason: '$finder');
      list.jumpTo(at.clamp(0, list.maxScrollExtent));
      await stage.run(const Duration(milliseconds: 60));
    }
    return finder.hitTestable().last;
  }

  Future<void> press(Finder finder) async {
    await tester(stage).tap(await look(finder));
    await stage.run(const Duration(milliseconds: 700));
  }

  Future<void> paste(WidgetTester tester, String text) async {
    stage = await Stage.open(tester, Device.phone);
    stage.copy(text);
    await stage.tapText('공지 붙여넣기');
  }

  Future<void> pickStyle(OpenStyle style) async {
    await press(findWords('여는 방식'));
    await stage.tap(findWords(style.label));
  }

  Future<void> typeUrl(String url) async {
    await press(findWords('예매 페이지'));
    await tester(stage).enterText(find.byType(EditableText).last, url);
    await stage.tapText('완료');
  }

  Future<Ticket> save([String button = '티켓 만들기']) async {
    await press(find.text(button));
    final ticket = stage.world.store.tickets.single;
    await stage.close();
    return ticket;
  }

  testWidgets('다른 오픈으로 바꾸면 그 오픈의 페이지로 바뀐다', (tester) async {
    await paste(tester, notice(first, second));
    await press(findWords('일반예매'));
    final ticket = await save();
    expect(ticket.opening, OnceOpening.at(kst(2027, 1, 15, 20)));
    expect(ticket.source, SiteSource('ticket.melon.com'));
    expect(ticket.style, OpenStyle.button);
    expect(ticket.url, second);
  });

  testWidgets('같은 곳에서 여는 다른 오픈으로 바꿔도 손으로 고친 것은 그대로 둔다', (tester) async {
    await paste(tester, notice(first, second));
    await pickStyle(OpenStyle.strict);
    await typeUrl(mine);
    await press(findWords('일반예매'));
    var ticket = await save();
    expect(ticket.style, OpenStyle.strict);
    expect(ticket.url, mine);

    // 지운 것도 고친 것입니다.
    await paste(tester, notice(first, second));
    await typeUrl('');
    await press(findWords('일반예매'));
    ticket = await save();
    expect(ticket.url, isNull);
  });

  testWidgets('다른 곳에서 여는 오픈으로 바꾸면 방식과 페이지도 그곳을 따른다', (tester) async {
    const shop = 'https://shop.example.com/show/7';
    await paste(tester, notice('멜론티켓', '예매처 $shop'));
    await pickStyle(OpenStyle.strict);
    await typeUrl(mine);
    await press(findWords('일반예매'));
    final ticket = await save();
    expect(ticket.source, SiteSource('shop.example.com'));
    expect(ticket.style, Ticket.defaultStyle);
    expect(ticket.url, shop);
    expect(ticket.category, TicketCategory.show, reason: '공연은 그대로다');
  });

  testWidgets('저장한 티켓의 예매처를 바꾸면 화면에 보이는 방식으로 저장된다', (tester) async {
    final school = SiteSource('sugang.snu.ac.kr');
    final other = SiteSource('shop.example.com');
    stage = await Stage.open(tester, Device.phone,
        setUp: (w) => w.store
          ..saveTicket(concertTicket(kst(2027, 1, 8, 20).epochUs)
              .copyWith(source: school, style: OpenStyle.strict))
          ..touchSite(other));
    TicketEditor.open(stage.context, ticket: stage.world.store.tickets.single)
        .ignore();
    await stage.run(const Duration(milliseconds: 900));
    await press(find.text('shop.example.com'));
    await look(findWords('여는 방식'));
    expect(findWords(Ticket.defaultStyle.label), findsOneWidget);
    final ticket = await save('고친 내용 저장');
    expect(ticket.source, other);
    expect(ticket.style, Ticket.defaultStyle);
  });
}

WidgetTester tester(Stage stage) => stage.tester;
