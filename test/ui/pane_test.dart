import 'package:allclearer/app/ui/live/live_screen.dart';
import 'package:allclearer/app/ui/live/live_view.dart';
import 'package:allclearer/app/ui/live/pip_view.dart';
import 'package:allclearer/app/ui/live/result_scene.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

/// 넓은 화면에서 목록 옆에 펼친 카운트다운. 창의 크기가 바뀌고 다른 화면이 위에
/// 열려도, 지금 보고 있는 카운트다운이 소리와 진동을 잃으면 안 됩니다.
void main() {
  const tab = Device('tab', Size(1280, 800),
      padding: EdgeInsets.only(top: 24, bottom: 48),
      platform: TargetPlatform.android);
  const upright = Size(800, 1280);

  /// 마지막 순간에는 버튼이 모두 숨으므로 기기의 뒤로가기로 나갑니다.
  Future<void> back(Stage stage) async {
    await stage.tester.binding.handlePopRoute();
    await stage.run(const Duration(seconds: 1));
  }

  /// 앱 화면이 그대로 작은 창이 되는 안드로이드.
  Future<FakeWorld> android() => FakeWorld.create(pip: FakePip(showsApp: true));

  testWidgets('작은 창으로 줄어도 신호가 이어진다', (tester) async {
    final world = await android();
    late int openAt;
    final stage = await Stage.open(tester, tab, world: world, setUp: (w) {
      w.store.saveTicket(concertTicket(w.nowUs + 30000000));
      openAt = w.clock.us + 30000000;
    });
    // 한 칸에서 바로 예매 페이지로 떠나면 카운트다운만 남아 작은 창이 됩니다.
    await stage.tapText('예매 페이지 열기');
    expect(find.byType(LiveScreen), findsOneWidget);
    world.pip.active.value = true;
    await stage.resize(const Size(260, 130));
    expect(find.byType(PipView), findsOneWidget);

    await stage.runUntil(openAt - 6000000);
    expect(world.sound.cues, isNotEmpty, reason: '소리');
    expect((world.services.cues.haptics as FakeHaptics).cues, isNotEmpty,
        reason: '진동');
    expect(world.awake, isTrue, reason: '화면을 켜 둔다');

    // 다시 크게 열면 결과를 묻습니다.
    await stage.runUntil(openAt + 5000000);
    world.pip.active.value = false;
    await stage.resize(tab.size, padding: tab.padding);
    expect(find.text('놓쳤어요').hitTestable(), findsOneWidget);
    await stage.close();
  });

  testWidgets('크게 키운 채 돌려도 신호가 이어지고, 닫으면 끝난다', (tester) async {
    late int openAt;
    final stage = await Stage.open(tester, tab, setUp: (w) {
      w.store.saveTicket(concertTicket(w.nowUs + 40000000));
      openAt = w.clock.us + 40000000;
    });
    final world = stage.world;
    await stage.tapLabel('크게 보기');
    await stage.resize(upright);
    await stage.runUntil(openAt - 9000000);
    expect(world.sound.cues, isNotEmpty);
    expect(world.awake, isTrue);
    await back(stage);
    expect(find.byType(LiveView), findsNothing);
    expect(world.sound.cues, isEmpty, reason: '볼 화면이 없으면 조용하다');
    expect(world.awake, isFalse);
    await stage.close();
  });

  testWidgets('뒤에서 새로 펼쳐진 칸이 앞 화면의 신호를 가로채지 않는다', (tester) async {
    late int soon, later;
    final stage = await Stage.open(
        tester, const Device('tab-upright', upright), setUp: (w) {
      w.store
        ..saveTicket(concertTicket(w.nowUs + 60000000))
        ..saveTicket(concertTicket(w.nowUs + 63000000,
            id: 't2', title: '새벽라디오 단독 공연'));
      soon = w.clock.us + 60000000;
      later = w.clock.us + 63000000;
    });
    final sound = stage.world.sound;
    await stage.tap(findWords('새벽라디오 단독 공연'));
    await stage.resize(tab.size);
    expect(find.byType(LiveScreen), findsOneWidget);
    expect(find.byType(LiveView, skipOffstage: false), findsNWidgets(2));
    await stage.runUntil(later - 10000000);
    expect(sound.cues.last.atUs, closeTo(later, 1000000));
    // 닫으면 그제야 목록 옆의 카운트다운이 신호를 이어받습니다.
    await back(stage);
    expect(sound.cues.last.atUs, closeTo(soon, 1000000));
    await stage.close();
  });

  testWidgets('목록 옆에서 결과를 답해도 목록으로 돌아온다', (tester) async {
    late int openAt;
    final stage = await Stage.open(tester, tab, setUp: (w) {
      w.store.saveTicket(concertTicket(w.nowUs + 15000000));
      openAt = w.clock.us + 15000000;
    });
    await stage.runUntil(openAt + 5000000);
    await stage.tapText('놓쳤어요');
    await stage.run(const Duration(seconds: 3));
    expect(find.byType(ResultScene), findsOneWidget);
    await stage.tapText('닫기');
    await stage.run(const Duration(seconds: 1));
    expect(find.byType(ResultScene), findsNothing);
    expect(find.text('올클러').hitTestable(), findsOneWidget);
    await stage.close();
  });
}
