import 'package:allclearer/app/ui/design/layout.dart';
import 'package:allclearer/app/ui/page_frame.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/samples.dart';
import '../support/stage.dart';

void main() {
  for (final device in Device.all) {
    testWidgets('탭을 옮겨도 제목이 옆으로 튀지 않는다: ${device.name}', (tester) async {
      final stage = await Stage.open(tester, device, setUp: fillWorld);
      final layout = AppLayout.of(tester.element(find.byType(PageFrame).first));
      final left = <String, double>{};
      for (final (tab, title) in const [
        ('티켓', '올클러'),
        ('연습', '연습'),
        ('티켓북', '티켓북'),
      ]) {
        await stage.tapLabel(tab);
        final heading = find.descendant(
            of: find.byType(PageFrame).hitTestable(at: Alignment.topLeft),
            matching: find.text(title));
        left[title] = tester.getTopLeft(heading.first).dx;
      }
      // 넓은 화면의 홈은 두 칸으로 나뉘어 목록이 왼쪽 칸에 있습니다.
      if (layout.twoPane && !layout.isBook) left.remove('올클러');
      expect(left.values.toSet(), hasLength(1), reason: '$left');
      await stage.close();
    });
  }
}
