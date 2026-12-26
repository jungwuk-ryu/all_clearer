import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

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
  testWidgets('공지를 붙여넣어 티켓을 만든다', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': _notice},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    final stage = await Stage.open(tester, Device.current);
    await stage.tapText('공지 붙여넣기');
    await stage.shoot('50-editor-pasted');
    await tester.drag(find.byType(ListView).last, const Offset(0, -520));
    await stage.run(const Duration(milliseconds: 900));
    await stage.shoot('51-editor-pasted-more');
    await stage.close();
  });

  testWidgets('직접 티켓을 만든다', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await stage.tapLabel('새 티켓');
    await stage.shoot('52-editor-new');
    await stage.close();
  });

  testWidgets('예매처를 찾는다', (tester) async {
    final stage =
        await Stage.open(tester, Device.current, setUp: fillWorld);
    await tester.scrollUntilVisible(find.text('더 찾기'), 200,
        scrollable: find.byType(Scrollable).first);
    await stage.run(const Duration(milliseconds: 300));
    await tester.drag(find.byType(ListView).first, const Offset(0, -140));
    await stage.run(const Duration(milliseconds: 600));
    await stage.tapText('더 찾기');
    await stage.shoot('53-site-picker');
    await tester.enterText(find.byType(EditableText).last, 'ㅅㄱㅅㅊ');
    await stage.run(const Duration(milliseconds: 400));
    await stage.shoot('54-site-search');
    await stage.close();
  });
}
