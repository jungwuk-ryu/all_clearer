/// 스토어와 README에 쓰는 사진. 진짜 앱을 띄우고 찍습니다.
///
///     SHOT_DIR=<폴더> SHOT_RATIO=3 flutter test --enable-impeller test/store
///
/// 찍은 사진은 tool/store/build.js가 한 장씩 꾸밉니다.
library;

import 'dart:io';

import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/live/live_session.dart';
import 'package:allclearer/app/services/services.dart';
import 'package:allclearer/app/ui/live/live_panel.dart';
import 'package:allclearer/app/ui/live/pip_view.dart';
import 'package:allclearer/app/ui/widgets/stub_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';
import '../support/samples.dart';
import '../support/stage.dart';

const _phone = Device('store-phone', Size(440, 956),
    padding: EdgeInsets.only(top: 62, bottom: 34));
const _pad = Device('store-pad', Size(1032, 1376),
    padding: EdgeInsets.only(top: 32, bottom: 25));
const _pip = Device('store-pip', Size(320, 180));
const _stub = Device('store-stub', Size(360, 480));

const _notice = '''
[티켓 오픈 안내]
2027 별빛밴드 단독 콘서트 〈첫눈〉

■ 공연 일시: 2027년 2월 20일(토) 오후 6시
■ 공연 장소: 올림픽공원 체조경기장
■ 팬클럽 선예매: 2027년 1월 13일(수) 오후 8시
■ 일반 예매: 2027년 1월 15일(금) 오후 8시
■ 예매처: 멜론티켓
''';

void main() {
  final skip = Platform.environment['SHOT_DIR'] == null;
  final open = kst(2027, 1, 5, 20);

  Future<Stage> before(WidgetTester tester, Device device, Duration left) async {
    final world = await FakeWorld.create(now: open.subtract(left));
    return Stage.open(tester, device, world: world, setUp: (w) {
      fillPractice(w);
      w.store.saveTicket(concertTicket(open.epochUs));
    });
  }

  int openAt(Stage stage) => open.epochUs - stage.world.backend.offsetUs;

  testWidgets('오픈 직전부터 뜯을 때까지', (tester) async {
    final stage = await before(tester, _phone, const Duration(seconds: 48));
    await stage.openFirstTicket();
    await stage.shoot('near');
    await tester.tap(await stage.reveal(find.byType(SyncGauge)));
    await stage.run(const Duration(milliseconds: 700));
    await stage.shoot('sync');
    await stage.tapLabel('닫기');
    await stage.tapGauge('골든 타이밍');
    await stage.shoot('golden');
    await stage.tapLabel('닫기');
    await stage.runUntil(openAt(stage) - 3450000);
    await stage.shoot('count-4');
    await stage.runUntil(openAt(stage) - 2740000);
    await stage.shoot('count-3');
    await stage.runUntil(openAt(stage) + 150000);
    await stage.shoot('go');
    await stage.runUntil(openAt(stage) + 5000000);
    await stage.tapText('잡았어요');
    await stage.run(const Duration(milliseconds: 1800));
    await stage.shoot('caught');
    await stage.close();
  }, skip: skip);

  testWidgets('홈과 티켓북과 연습', (tester) async {
    final stage = await Stage.open(tester, _phone, setUp: fillWorld);
    await stage.shoot('home');
    await stage.tapText('티켓북');
    await stage.shoot('book');
    await stage.tapText('연습');
    await stage.shoot('practice');
    await stage.tapText('좌석 잡기');
    await tester.tap(await stage.reveal(find.text('시작하기')));
    await stage.run(const Duration(milliseconds: 400));
    await stage.shoot('seat');
    await stage.close();
  }, skip: skip);

  testWidgets('공지 붙여넣기', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': _notice},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    final stage = await Stage.open(tester, _phone);
    await stage.tapText('공지 붙여넣기');
    await stage.shoot('paste');
    await stage.close();
  }, skip: skip);

  testWidgets('작은 창', (tester) async {
    final stage = await before(tester, _pip, const Duration(seconds: 20));
    final session = LiveSession(
        stage.world.services, stage.world.store.tickets.first)
      ..start();
    await tester.pumpWidget(stage.frame(AppScope(
      services: stage.world.services,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: PipView(session: session),
      ),
    )));
    await stage.runUntil(openAt(stage) - 18500000);
    await stage.shoot('far');
    await stage.runUntil(openAt(stage) - 4450000);
    await stage.shoot('count-5');
    session.dispose();
    await stage.close();
  }, skip: skip);

  testWidgets('낱장 티켓', (tester) async {
    final stage = await Stage.open(tester, _stub, setUp: fillWorld);
    for (final (id, tear) in [('s1', 0.0), ('s1', 1.0), ('s2', 0.0), ('s5', 0.0), ('s3', 0.0)]) {
      final stub = stage.world.store.stubs.firstWhere((s) => s.id == id);
      await tester.pumpWidget(stage.frame(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: StubCard(stub: stub, width: 300, tear: tear)),
      )));
      await stage.shoot(tear > 0 ? '$id-torn' : id);
    }
    await stage.close();
  }, skip: skip);

  testWidgets('넓은 화면', (tester) async {
    final stage = await Stage.open(tester, _pad, setUp: fillWorld);
    await stage.shoot('home');
    await stage.close();
  }, skip: skip);

  for (final (device, left) in [
    (Device.tablet, 3450000),
    (Device.duoOpen, 3450000),
    (Device.duoHalf, 46300000),
    (Device.foldOpen, 46300000),
    (Device.foldTent, 46300000),
    (Device.duoClosed, 2740000),
    (Device.flipTent, 3450000),
  ]) {
    testWidgets(device.name, (tester) async {
      final stage = await before(tester, device, const Duration(seconds: 52));
      await stage.openFirstTicket();
      await stage.runUntil(openAt(stage) - left);
      await stage.shoot('stage');
      await stage.close();
    }, skip: skip);
  }
}
