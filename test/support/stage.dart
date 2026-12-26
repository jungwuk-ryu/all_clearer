import 'dart:io';
import 'dart:ui' as ui;

import 'package:allclearer/app/app.dart';
import 'package:allclearer/app/ui/design/shaders.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_services.dart';
import 'fonts.dart';

/// 화면을 띄워 볼 기기.
class Device {
  const Device(
    this.name,
    this.size, {
    this.padding = EdgeInsets.zero,
    this.fold,
    this.platform = TargetPlatform.iOS,
  });

  final String name;
  final Size size;
  final EdgeInsets padding;

  /// 반쯤 접힌 자리.
  final Rect? fold;
  final TargetPlatform platform;

  static const phone = Device('phone', Size(393, 852),
      padding: EdgeInsets.only(top: 59, bottom: 34));

  /// 가장 작은 축에 드는 휴대폰.
  static const small = Device('small', Size(360, 640),
      padding: EdgeInsets.only(top: 24), platform: TargetPlatform.android);
  static const landscape = Device('landscape', Size(852, 393),
      padding: EdgeInsets.fromLTRB(59, 0, 59, 21));
  static const tablet = Device('tablet', Size(1194, 834),
      padding: EdgeInsets.only(top: 24, bottom: 20));
  static const tabletTall = Device('tablet-tall', Size(834, 1194),
      padding: EdgeInsets.only(top: 24, bottom: 20));

  /// iPhone Duo를 닫았을 때와 폈을 때, 반쯤 접었을 때.
  static const duoClosed = Device('duo-closed', Size(466, 678),
      padding: EdgeInsets.fromLTRB(0, 20, 62, 21));
  static const duoOpen = Device('duo-open', Size(951, 669),
      padding: EdgeInsets.fromLTRB(0, 24, 68, 21));
  static const duoHalf = Device('duo-half', Size(951, 669),
      padding: EdgeInsets.fromLTRB(0, 24, 68, 21),
      fold: Rect.fromLTWH(455.5, 0, 40, 669));

  /// 갤럭시 폴드를 폈을 때와 노트북처럼 세웠을 때.
  static const foldOpen = Device('fold-open', Size(832, 750),
      padding: EdgeInsets.only(top: 30, bottom: 16),
      platform: TargetPlatform.android);
  static const foldTent = Device('fold-tent', Size(750, 832),
      padding: EdgeInsets.only(top: 30, bottom: 16),
      fold: Rect.fromLTWH(0, 416, 750, 0),
      platform: TargetPlatform.android);
  static const flipTent = Device('flip-tent', Size(393, 930),
      padding: EdgeInsets.only(top: 40, bottom: 16),
      fold: Rect.fromLTWH(0, 465, 393, 0),
      platform: TargetPlatform.android);

  /// 살펴볼 기기. `DEVICE=tablet`처럼 고릅니다.
  static final current = all.firstWhere(
      (d) => d.name == Platform.environment['DEVICE'],
      orElse: () => phone);

  static const all = [
    phone,
    small,
    landscape,
    tablet,
    tabletTall,
    duoClosed,
    duoOpen,
    duoHalf,
    foldOpen,
    foldTent,
    flipTent,
  ];
}

/// 가짜 세상 위에 앱을 띄우고, 시간을 흘리고, 사진을 찍습니다.
class Stage {
  Stage._(this.tester, this.world, this.device);

  final WidgetTester tester;
  final FakeWorld world;
  final Device device;
  final _boundary = GlobalKey();

  static const _ratio = 2.0;

  /// 사진을 남길 폴더. 비어 있으면 그려지는지만 확인합니다.
  static final String? _out = Platform.environment['SHOT_DIR'];

  static Future<Stage> open(
    WidgetTester tester,
    Device device, {
    FakeWorld? world,
    bool dark = false,
    void Function(FakeWorld world)? setUp,
  }) async {
    await tester.runAsync(() async {
      await loadAppFonts();
      await AppShaders.load();
    });
    // 테스트는 그림자를 단색으로 그리므로, 사진에는 진짜 그림자를 씁니다.
    debugDisableShadows = false;
    final fake = world ?? await FakeWorld.create();
    setUp?.call(fake);
    final view = tester.view
      ..devicePixelRatio = _ratio
      ..physicalSize = device.size * _ratio
      ..padding = _padding(device.padding)
      ..viewPadding = _padding(device.padding)
      ..displayFeatures = [
        if (device.fold case final fold?)
          ui.DisplayFeature(
            bounds: Rect.fromLTRB(fold.left * _ratio, fold.top * _ratio,
                fold.right * _ratio, fold.bottom * _ratio),
            type: ui.DisplayFeatureType.fold,
            state: ui.DisplayFeatureState.postureHalfOpened,
          ),
      ];
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final stage = Stage._(tester, fake, device);
    await tester.pumpWidget(RepaintBoundary(
      key: stage._boundary,
      child: AllClearApp(services: fake.services),
    ));
    await stage.run(const Duration(milliseconds: 900));
    return stage;
  }

  static FakeViewPadding _padding(EdgeInsets e) => FakeViewPadding(
        left: e.left * _ratio,
        top: e.top * _ratio,
        right: e.right * _ratio,
        bottom: e.bottom * _ratio,
      );

  BuildContext get context =>
      tester.element(find.byType(Navigator).first);

  /// 가짜 시계와 화면을 함께 흘려보냅니다.
  Future<void> run(Duration duration) async {
    const step = Duration(milliseconds: 20);
    var left = duration;
    while (left > Duration.zero) {
      final d = left < step ? left : step;
      world.clock.advance(d);
      await tester.pump(d);
      left -= d;
    }
  }

  /// [target]의 순간이 화면에 켜지도록 흘려보냅니다. 화면은 두 프레임 앞서 그립니다.
  Future<void> runUntil(int targetUs, {int leadUs = 33333}) async {
    final wait = targetUs - leadUs - world.clock.us;
    if (wait > 0) await run(Duration(microseconds: wait));
  }

  Future<void> tap(Finder finder) async {
    await tester.tap(finder);
    await run(const Duration(milliseconds: 700));
  }

  /// 첫 티켓의 카운트다운을 엽니다. 넓은 화면에서는 크게 보기를 누릅니다.
  Future<void> openFirstTicket() async {
    final expand = find.bySemanticsLabel('크게 보기');
    if (expand.evaluate().isNotEmpty) return tap(expand.last);
    await tapText(world.store.tickets.first.displayTitle);
  }

  Future<void> tapText(String text) => tap(find.text(text).last);

  Future<void> tapLabel(String label) =>
      tap(find.bySemanticsLabel(label).last);

  /// 그리다가 넘치거나 던진 오류가 없는지 보고, 필요하면 사진을 남깁니다.
  Future<void> shoot(String name) async {
    expect(tester.takeException(), isNull, reason: '$name @ ${device.name}');
    final out = _out;
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary = _boundary.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: _ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('$out/${device.name}/$name.png')
        ..parent.createSync(recursive: true);
      file.writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  /// 남은 타이머까지 정리합니다.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 12));
    debugDisableShadows = true;
  }
}
