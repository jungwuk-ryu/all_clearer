import 'dart:io';
import 'dart:ui' as ui;

import 'package:allclearer/app/ui/design/app_icons.dart';
import 'package:allclearer/app/ui/design/glass.dart';
import 'package:allclearer/app/ui/design/shaders.dart';
import 'package:allclearer/app/ui/design/tokens.dart';
import 'package:allclearer/app/ui/widgets/horizon.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fonts.dart';

void main() {
  testWidgets('유리와 지평선 셰이더가 그려진다', (tester) async {
    await tester.runAsync(() async {
      await loadAppFonts();
      await AppShaders.load();
    });
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1000);
    addTearDown(tester.view.reset);
    final key = GlobalKey();

    Widget bar(AppColors colors) => AppColorsScope(
          colors: colors,
          child: Glass(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final icon in [AppIcons.ticketFill, AppIcons.metronome, AppIcons.book])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Icon(icon, size: 26, color: colors.text),
                  ),
              ],
            ),
          ),
        );

    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(390, 500), devicePixelRatio: 2),
        child: RepaintBoundary(
          key: key,
          child: Column(
            children: [
              Expanded(
                child: Horizon(
                  state: HorizonState(energy: .7),
                  line: .5,
                  animate: false,
                  child: Stack(alignment: Alignment.center, children: [
                    Text('07.4', style: AppText.digits(120, width: 120, weight: 800, color: const Color(0xFFFFFFFF))),
                    bar(AppColors.dark),
                  ]),
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: AppColors.light.background,
                  child: Stack(alignment: Alignment.center, children: [
                    Text('오픈의 순간을\n손끝으로 맞춰요\n2027년 1월 8일',
                        textAlign: TextAlign.center,
                        style: AppText.display.copyWith(color: AppColors.light.text)),
                    bar(AppColors.light),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final out = Platform.environment['SHOT_DIR'];
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/glass.png').writeAsBytesSync(data!.buffer.asUint8List());
      // ignore: avoid_print
      print('shader filter: ${ui.ImageFilter.isShaderFilterSupported}');
    });
  });
}
