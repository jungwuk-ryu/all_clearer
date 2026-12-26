import 'package:allclearer/app/ui/live/live_screen.dart';
import 'package:allclearer/app/ui/live/live_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

/// 카운트다운에서 예매 페이지로 넘어가는 길.
void main() {
  const tab = Device('tab', Size(1280, 800),
      padding: EdgeInsets.only(top: 24, bottom: 48),
      platform: TargetPlatform.android);
  const beside = '예매 페이지를 옆에 나란히 열기';

  /// 앱 화면이 그대로 작은 창이 되는 안드로이드.
  Future<FakeWorld> android() => FakeWorld.create(pip: FakePip(showsApp: true));

  void ticket(FakeWorld w) =>
      w.store.saveTicket(concertTicket(w.nowUs + 600000000));

  testWidgets('안드로이드에서는 페이지를 열고 나서 작은 창이 된다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons,
        world: await android(), setUp: ticket);
    await stage.openFirstTicket();
    expect(find.bySemanticsLabel(beside), findsNothing);
    await stage.tapText('예매 페이지 열기');
    final call = stage.world.pages.opened.single;
    expect(call.link.host, 'ticket.melon.com');
    expect(call.follow, isTrue);
    expect(call.beside, isFalse);
    // 여기서 먼저 작은 창이 되면 페이지가 그 안에서 열립니다.
    expect(stage.world.pip.scene, isNot(isNull));
    expect(stage.world.pip.active.value, isFalse);
    await stage.close();
  });

  testWidgets('작은 창을 껐으면 페이지만 연다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons,
        world: await android(), setUp: (w) {
      ticket(w);
      w.store.settings = w.store.settings.copyWith(autoPip: false);
    });
    await stage.openFirstTicket();
    await stage.tapText('예매 페이지 열기');
    expect(stage.world.pages.opened.single.follow, isFalse);
    await stage.close();
  });

  testWidgets('아이폰에서는 작은 창을 띄우고 나서 페이지를 연다', (tester) async {
    final stage = await Stage.open(tester, Device.phone, setUp: ticket);
    await stage.openFirstTicket();
    var floating = false;
    stage.world.pages.onOpen = () => floating = stage.world.pip.active.value;
    await stage.tapText('예매 페이지 열기');
    expect(floating, isTrue);
    expect(stage.world.pages.opened.single.follow, isFalse);
    await stage.close();
  });

  testWidgets('목록 옆 한 칸에 있으면 카운트다운만 남기고 떠난다', (tester) async {
    final world = await android();
    final stage = await Stage.open(tester, tab, world: world, setUp: ticket);
    expect(find.byType(LiveView), findsOneWidget);
    expect(find.byType(LiveScreen), findsNothing);
    var alone = false;
    world.pages.onOpen =
        () => alone = find.byType(LiveScreen).evaluate().isNotEmpty;

    await stage.tapText('예매 페이지 열기');
    expect(alone, isTrue);
    expect(world.pages.opened.last.follow, isTrue);

    await stage.tapLabel('돌아가기');
    alone = false;
    await stage.tapLabel(beside);
    expect(alone, isTrue);
    expect(world.pages.opened.last.beside, isTrue);
    expect(world.pages.opened.last.follow, isFalse);
    await stage.close();
  });

  testWidgets('작은 창으로 줄어들 자리를 물리 픽셀로 알려 둔다', (tester) async {
    final world = await android();
    final stage =
        await Stage.open(tester, tab, world: world, setUp: ticket);
    // 목록 옆 한 칸일 때는 화면의 일부라 알리지 않습니다.
    expect(world.pip.source, isNull);
    await stage.tapLabel('크게 보기');
    final ratio = tester.view.devicePixelRatio;
    final source = world.pip.source!;
    expect(source.width / source.height, closeTo(2, .001));
    expect(source.width, greaterThan(500 * ratio));
    expect(source.right, lessThanOrEqualTo(tab.size.width * ratio));
    expect(source.bottom, lessThanOrEqualTo(tab.size.height * ratio));
    await stage.close();
  });

  testWidgets('열 수 있는 앱이 없으면 알려 준다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons,
        world: await android(), setUp: ticket);
    stage.world.pages.works = false;
    await stage.openFirstTicket();
    await stage.tapText('예매 페이지 열기');
    expect(findWords('페이지를 열지 못했어요'), findsOneWidget);
    await stage.close();
  });
}
