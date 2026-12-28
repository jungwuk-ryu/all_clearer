@TestOn('vm')
library;

import 'dart:io';

import 'package:allclearer/app/ui/design/system_bars.dart';
import 'package:allclearer/app/ui/design/tokens.dart';
import 'package:allclearer/app/ui/editor/ticket_editor.dart';
import 'package:allclearer/app/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

void main() {
  test('막대는 비우고 아이콘은 화면 색의 반대로 그린다', () {
    const inset = EdgeInsets.only(top: 24, bottom: 48);
    final light = SystemBars.styleOver(AppColors.light.background, inset);
    expect(light.statusBarColor!.a, 0);
    expect(light.systemNavigationBarColor!.a, 0);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);
    // 켜 두면 안드로이드가 바 뒤에 화면과 색이 다른 판을 깝니다.
    expect(light.systemNavigationBarContrastEnforced, isFalse);
    // iOS는 막대가 놓인 바탕의 밝기를 받습니다.
    expect(light.statusBarBrightness, Brightness.light);

    final dark = SystemBars.styleOver(Beam.ink, inset);
    expect(dark.systemNavigationBarColor!.a, 0);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(dark.statusBarBrightness, Brightness.dark);
  });

  test('화면이 막대 밑으로 들어가지 않으면 화면과 같은 색으로 칠한다', () {
    final page = AppColors.light.background;
    final style = SystemBars.styleOver(page, const EdgeInsets.only(top: 24));
    expect(style.systemNavigationBarColor, page);
  });

  test('내비게이션 바를 검게 칠하는 Flutter의 기본 모양을 쓰지 않는다', () {
    final users = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => RegExp(r'SystemUiOverlayStyle\.(light|dark)\b')
            .hasMatch(f.readAsStringSync().replaceAll(RegExp('///.*'), '')))
        .map((f) => f.path);
    expect(users, isEmpty);
  });

  testWidgets('화면을 옮겨 다녀도 막대가 그 화면을 따른다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons, setUp: fillWorld);
    SystemUiOverlayStyle now() => SystemChrome.latestStyle!;
    expect(now().systemNavigationBarColor!.a, 0);
    expect(now().systemNavigationBarIconBrightness, Brightness.dark);
    await stage.openFirstTicket();
    expect(now().systemNavigationBarColor!.a, 0);
    expect(now().systemNavigationBarIconBrightness, Brightness.light);
    await stage.tapLabel('돌아가기');
    expect(now().systemNavigationBarIconBrightness, Brightness.dark);
    await stage.close();
  });

  testWidgets('어두운 화면 위로 밝은 시트가 올라오면 버튼을 어둡게 그린다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons, setUp: fillWorld);
    SystemUiOverlayStyle now() => SystemChrome.latestStyle!;
    await stage.openFirstTicket();
    stage.world.services.inbox.text.value = '티켓오픈: 1월 8일(금) 20:00 YES24';
    await stage.run(const Duration(milliseconds: 900));
    expect(find.byType(TicketEditor), findsOneWidget);
    // 위쪽 상태 막대는 아직 어두운 카운트다운 위에 있습니다.
    expect(now().statusBarIconBrightness, Brightness.light);
    expect(now().systemNavigationBarIconBrightness, Brightness.dark);
    expect(now().systemNavigationBarColor!.a, 0);
    await stage.tapLabel('닫기');
    expect(now().systemNavigationBarIconBrightness, Brightness.light);
    await stage.close();
  });

  testWidgets('내용은 내비게이션 버튼 자리에서만 지운다', (tester) async {
    final stage = await Stage.open(tester, Device.buttons, setUp: fillWorld);
    final screen = Offset.zero & Device.buttons.size;
    final fade = tester.getRect(find.byType(ButtonFade));
    expect(fade, Rect.fromLTRB(0, screen.bottom - 48, screen.right, screen.bottom));
    expect(tester.getRect(find.byType(TabCapsule)).overlaps(fade), isFalse);
    // 카운트다운에는 버튼 밑을 지나가는 내용이 없습니다.
    await stage.openFirstTicket();
    expect(find.byType(ButtonFade), findsNothing);
    await stage.close();
  });

  testWidgets('홈 막대만 있으면 아무것도 지우지 않는다', (tester) async {
    final stage = await Stage.open(tester, Device.phone, setUp: fillWorld);
    expect(find.byType(ButtonFade), findsNothing);
    await stage.close();
  });

  for (final device in [Device.buttons, Device.buttonsSide]) {
    testWidgets('탭 막대는 내비게이션 버튼을 덮지 않는다: ${device.name}',
        (tester) async {
      final stage = await Stage.open(tester, device, setUp: fillWorld);
      final free = device.padding.deflateRect(Offset.zero & device.size);
      for (final part in [find.byType(TabCapsule), find.bySemanticsLabel('새 티켓')]) {
        final box = tester.getRect(part);
        expect(box.bottom, lessThanOrEqualTo(free.bottom - 4));
        expect(box.right, lessThanOrEqualTo(free.right - 4));
        expect(box.left, greaterThanOrEqualTo(free.left + 4));
        expect(box.top, greaterThanOrEqualTo(free.top));
      }
      await stage.close();
    });
  }
}
