import 'package:allclearer/app/data/settings.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

void main() {
  testWidgets('처음 켰을 때', (tester) async {
    final world = await FakeWorld.create(settings: const Settings());
    final stage = await Stage.open(tester, Device.current, world: world);
    // 해가 두 번째 박에서 선에 닿는 순간.
    await stage.runUntil(6400000 * ((world.clock.us ~/ 6400000) + 1) + 2300000);
    await stage.shoot('01-onboarding-beat');
    await stage.tapText('다음');
    await stage.shoot('02-onboarding-notice');
    await stage.tapText('다음');
    await stage.shoot('03-onboarding-pip');
    await stage.tapText('시작하기');
    expect(world.store.settings.onboarded, isTrue);
    await stage.shoot('04-home-empty');
    await stage.tapText('티켓북');
    await stage.shoot('05-book-empty');
    await stage.tapText('연습');
    await stage.shoot('06-practice-new');
    await stage.close();
  });

  for (final dark in [false, true]) {
    final tone = dark ? 'dark' : 'light';
    testWidgets('탭 화면 $tone', (tester) async {
      final stage = await Stage.open(tester, Device.current,
          dark: dark, setUp: fillWorld);
      await stage.shoot('10-home-$tone');
      await tester.longPress(await stage.reveal(findWords('1학기 수강신청')));
      await stage.run(const Duration(milliseconds: 600));
      await stage.shoot('11-ticket-menu-$tone');
      await stage.tapLabel('닫기');
      await stage.tapText('연습');
      await stage.shoot('12-practice-$tone');
      await stage.tapText('티켓북');
      await stage.shoot('13-book-$tone');
      await stage.tapLabel('새벽라디오 단독 공연 자세히 보기');
      await stage.shoot('14-stub-$tone');
      await stage.tapLabel('닫기');
      await stage.tapText('티켓');
      await stage.tapLabel('설정');
      await stage.shoot('15-settings-$tone');
      await tester.drag(find.byType(ListView).last, const Offset(0, -560));
      await stage.run(const Duration(milliseconds: 900));
      await stage.shoot('16-settings-more-$tone');
      await stage.close();
    });
  }

  testWidgets('연결 점검', (tester) async {
    final link = FakeLink(ConnectivityResult.wifi);
    ConnectivityPlatform.instance = link;
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapLabel('설정');
    await stage.tapText('연결 점검');
    await stage.shoot('17-connection');
    await stage.tapText('재기');
    expect(find.text('와이파이'), findsOneWidget);
    link.type = ConnectivityResult.mobile;
    stage.world.backend
      ..rttUs = 58000
      ..jitterUs = 14000;
    await stage.tapText('한 번 더 재기');
    expect(find.text('셀룰러'), findsOneWidget);
    await stage.shoot('18-connection-done');
    await stage.close();
  });
}
