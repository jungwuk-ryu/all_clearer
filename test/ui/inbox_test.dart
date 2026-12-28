import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/settings.dart';
import 'package:allclearer/app/ui/editor/ticket_editor.dart';
import 'package:allclearer/app/ui/live/live_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

/// 다른 앱에서 보내온 글로 티켓을 만드는 길.
void main() {
  // 가짜 세상의 지금은 2027년 1월 5일 19시 42분입니다.
  const name = '새벽라디오 단독 공연';
  const notice = '$name 티켓오픈 안내\n예매처: YES24\n티켓오픈: 1월 8일(금) 20:00';
  final editor = find.byType(TicketEditor);

  void send(FakeWorld world, String text) =>
      world.services.inbox.text.value = text;

  testWidgets('보내온 글로 앱을 켜면 채워진 티켓이 기다린다', (tester) async {
    final stage =
        await Stage.open(tester, Device.phone, setUp: (w) => send(w, notice));
    expect(findWords('공지에서 찾은 내용으로 채웠어요'), findsOneWidget);
    expect(stage.world.services.inbox.text.value, isNull);
    expect((stage.world.services.ads as FakeAds).shown, 0, reason: '하던 일이 있다');

    await stage.tapText('티켓 만들기');
    final ticket = stage.world.store.tickets.single;
    expect(ticket.displayTitle, name);
    expect(ticket.source, SiteSource('ticket.yes24.com'));
    expect(ticket.opening, OnceOpening.at(kst(2027, 1, 8, 20)));
    expect(editor, findsNothing);
    await stage.close();
  });

  testWidgets('카운트다운 중에 보내면 그 위에 열고, 끝나면 돌아간다', (tester) async {
    final stage = await Stage.open(tester, Device.phone,
        setUp: (w) => w.store.saveTicket(
            concertTicket(kst(2027, 1, 5, 20).epochUs, title: '별빛밴드')));
    await stage.openFirstTicket();
    expect(find.byType(LiveScreen), findsOneWidget);

    send(stage.world, notice);
    await stage.run(const Duration(milliseconds: 900));
    expect(editor, findsOneWidget);
    await stage.tapText('티켓 만들기');
    expect(editor, findsNothing);
    expect(find.byType(LiveScreen).hitTestable(), findsOneWidget);
    expect(stage.world.store.tickets, hasLength(2));
    await stage.close();
  });

  testWidgets('작은 창 안에서는 열지 않고 펼쳐지기를 기다린다', (tester) async {
    final world = await FakeWorld.create(pip: FakePip(showsApp: true));
    final stage = await Stage.open(tester, Device.buttons,
        world: world,
        setUp: (w) =>
            w.store.saveTicket(concertTicket(kst(2027, 1, 5, 20).epochUs)));
    await stage.openFirstTicket();
    world.pip.active.value = true;
    await stage.run(const Duration(milliseconds: 300));
    send(world, notice);
    await stage.run(const Duration(milliseconds: 300));
    expect(editor, findsNothing);

    world.pip.active.value = false;
    await stage.run(const Duration(milliseconds: 900));
    expect(editor, findsOneWidget);
    await stage.close();
  });

  testWidgets('작은 창에서 나왔다는 소식이 창이 커지기보다 먼저 와도 제 크기로 연다', (tester) async {
    for (final device in [Device.buttons, Device.foldOpen]) {
      final world = await FakeWorld.create(pip: FakePip(showsApp: true));
      final stage = await Stage.open(tester, device,
          world: world,
          setUp: (w) =>
              w.store.saveTicket(concertTicket(kst(2027, 1, 5, 20).epochUs)));
      await stage.openFirstTicket();
      world.pip.active.value = true;
      await stage.resize(const Size(240, 120));
      send(world, notice);
      world.pip.active.value = false;
      await stage.run(const Duration(milliseconds: 100));
      expect(editor, findsNothing);

      await stage.resize(device.size, padding: device.padding);
      await stage.run(const Duration(milliseconds: 900));
      final sheet = tester.getSize(editor);
      expect(sheet.height, greaterThan(device.size.height * .8));
      expect(sheet.width, device == Device.buttons ? 360 : 520);
      expect(find.text('티켓 만들기').hitTestable(), findsOneWidget);
      await stage.close();
    }
  });

  testWidgets('처음 켠 사람은 소개를 마친 뒤에 본다', (tester) async {
    final world =
        await FakeWorld.create(settings: const Settings(onboarded: false));
    final stage = await Stage.open(tester, Device.phone,
        world: world, setUp: (w) => send(w, notice));
    expect(editor, findsNothing);
    world.store.settings = world.store.settings.copyWith(onboarded: true);
    await stage.run(const Duration(milliseconds: 1500));
    expect(editor, findsOneWidget);
    expect(findWords('공지에서 찾은 내용으로 채웠어요'), findsOneWidget);
    await stage.close();
  });

  testWidgets('공지가 아니면 보내온 글을 그대로 보여준다', (tester) async {
    final stage = await Stage.open(tester, Device.phone,
        setUp: (w) => send(w, '이따 저녁에 뭐 먹을래?'));
    expect(findWords('글에서 오픈 시각을 찾지 못했어요'), findsOneWidget);
    expect(find.text('이따 저녁에 뭐 먹을래?'), findsOneWidget);
    expect(find.text('이 글로 채우기'), findsOneWidget);
    await stage.close();
  });
}
