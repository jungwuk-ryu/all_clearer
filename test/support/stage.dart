import 'dart:io';
import 'dart:ui' as ui;

import 'package:allclearer/app/app.dart';
import 'package:allclearer/app/ui/design/shaders.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foldable/foldable.dart';

import 'fake_services.dart';
import 'fonts.dart';

/// 화면을 띄워 볼 기기.
class Device {
  const Device(
    this.name,
    this.size, {
    this.padding = EdgeInsets.zero,
    this.fold,
    this.hinge,
    this.platform = TargetPlatform.iOS,
  });

  final String name;
  final Size size;
  final EdgeInsets padding;

  /// 반쯤 접힌 자리.
  final Rect? fold;

  /// iPhone Duo의 접힘. 안드로이드는 Flutter가 [fold]를 직접 알려줍니다.
  final HingeStatus? hinge;
  final TargetPlatform platform;

  static const phone = Device('phone', Size(393, 852),
      padding: EdgeInsets.only(top: 59, bottom: 34));

  /// 가장 작은 축에 드는 휴대폰.
  static const small = Device('small', Size(360, 640),
      padding: EdgeInsets.only(top: 24), platform: TargetPlatform.android);

  /// 내비게이션 버튼 셋을 쓰는 갤럭시. 눕히면 버튼이 옆으로 갑니다.
  static const buttons = Device('buttons', Size(360, 780),
      padding: EdgeInsets.only(top: 32, bottom: 48),
      platform: TargetPlatform.android);
  static const buttonsSide = Device('buttons-side', Size(780, 360),
      padding: EdgeInsets.fromLTRB(0, 24, 48, 0),
      platform: TargetPlatform.android);
  static const landscape = Device('landscape', Size(852, 393),
      padding: EdgeInsets.fromLTRB(59, 0, 59, 21));
  static const tablet = Device('tablet', Size(1194, 834),
      padding: EdgeInsets.only(top: 24, bottom: 20));
  static const tabletTall = Device('tablet-tall', Size(834, 1194),
      padding: EdgeInsets.only(top: 24, bottom: 20));

  /// iPhone Duo를 닫았을 때와 폈을 때, 반쯤 접었을 때.
  static const duoClosed = Device('duo-closed', Size(466, 678),
      padding: EdgeInsets.fromLTRB(0, 20, 62, 21),
      hinge: HingeStatus.closed);
  static const duoOpen = Device('duo-open', Size(951, 669),
      padding: EdgeInsets.fromLTRB(0, 24, 68, 21),
      hinge: HingeStatus.fullyOpen);
  static const duoHalf = Device('duo-half', Size(951, 669),
      padding: EdgeInsets.fromLTRB(0, 24, 68, 21),
      fold: Rect.fromLTWH(455.5, 0, 40, 669),
      hinge: HingeStatus.partiallyOpen);

  /// 갤럭시 폴드를 폈을 때와 노트북처럼 세웠을 때, 책처럼 반쯤 접었을 때.
  static const foldOpen = Device('fold-open', Size(832, 750),
      padding: EdgeInsets.only(top: 30, bottom: 16),
      platform: TargetPlatform.android);
  static const foldTent = Device('fold-tent', Size(750, 832),
      padding: EdgeInsets.only(top: 30, bottom: 16),
      fold: Rect.fromLTWH(0, 416, 750, 0),
      platform: TargetPlatform.android);
  static const foldBook = Device('fold-book', Size(750, 832),
      padding: EdgeInsets.only(top: 30, bottom: 16),
      fold: Rect.fromLTWH(375, 0, 0, 832),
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
    buttons,
    buttonsSide,
    landscape,
    tablet,
    tabletTall,
    duoClosed,
    duoOpen,
    duoHalf,
    foldOpen,
    foldTent,
    foldBook,
    flipTent,
  ];
}

/// iPhone Duo의 경첩을 흉내 냅니다.
class _Hinge extends FoldablePlatform {
  _Hinge(this.device);

  final Device device;

  @override
  Future<FoldableData> getSnapshot() async {
    final status = device.hinge;
    if (status == null) return FoldableData.unsupported;
    return FoldableData(
      capabilities: const FoldableCapabilities(
        supportLevel: FoldableSupportLevel.available,
        isFoldable: true,
        hingeApiPresent: true,
        regionApiPresent: true,
        angleUnitVerified: true,
        strategy: 'test',
      ),
      status: status,
      angleDegrees: null,
      regions: [
        if (device.fold case final fold?)
          ReservedRegion(
              kind: ReservedRegionKind.division, bounds: fold, isActive: true),
      ],
      displayFeatures: const [],
    );
  }

  @override
  Stream<FoldableData> get events => const Stream.empty();
}

/// 이음표를 걷어내고 글을 찾습니다. 여러 줄이 될 수 있는 글에는 낱말마다 이음표가
/// 들어 있어서 `find.text`로는 보이지 않습니다.
Finder findWords(String words) => find.byWidgetPredicate(
    (w) => w is Text && (w.data ?? '').replaceAll('\u2060', '').contains(words));

/// 가짜 세상 위에 앱을 띄우고, 시간을 흘리고, 사진을 찍습니다.
class Stage {
  Stage._(this.tester, this.world, this.device);

  final WidgetTester tester;
  final FakeWorld world;
  final Device device;
  final _boundary = GlobalKey();

  /// 사진의 배율.
  static final _ratio =
      double.parse(Platform.environment['SHOT_RATIO'] ?? '2');

  /// 사진을 남길 폴더. 비어 있으면 그려지는지만 확인합니다.
  static final String? _out = Platform.environment['SHOT_DIR'];

  /// 기기에서 키운 글자의 배율. `TEXT=1.5`처럼 고릅니다.
  static final _text = double.parse(Platform.environment['TEXT'] ?? '1');

  static Future<Stage> open(
    WidgetTester tester,
    Device device, {
    FakeWorld? world,
    bool dark = false,
    double? text,
    void Function(FakeWorld world)? setUp,
  }) async {
    await tester.runAsync(() async {
      await loadAppFonts();
      await AppShaders.load();
    });
    // 테스트는 그림자를 단색으로 그리므로, 사진에는 진짜 그림자를 씁니다.
    debugDisableShadows = false;
    debugDefaultTargetPlatformOverride = device.platform;
    FoldablePlatform.instance = _Hinge(device);
    final fake = world ?? await FakeWorld.create();
    fake.pages.canSplit = device.platform == TargetPlatform.android;
    setUp?.call(fake);
    final view = tester.view
      ..devicePixelRatio = _ratio
      ..physicalSize = device.size * _ratio
      ..padding = _padding(device.padding)
      ..viewPadding = _padding(device.padding)
      ..displayFeatures = [
        if ((device.fold, device.hinge) case (final fold?, null))
          ui.DisplayFeature(
            // 엔진은 접힌 자리를 논리 픽셀로 바꿔서 알려줍니다.
            bounds: fold,
            type: ui.DisplayFeatureType.fold,
            state: ui.DisplayFeatureState.postureHalfOpened,
          ),
      ];
    tester.platformDispatcher
      ..platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light
      ..textScaleFactorTestValue = text ?? _text;
    addTearDown(view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final stage = Stage._(tester, fake, device);
    await tester.pumpWidget(stage.frame(AllClearApp(services: fake.services)));
    await stage.run(const Duration(milliseconds: 900));
    return stage;
  }

  /// 켜 둔 채로 오래 지납니다. 화면은 다시 그리지 않고 타이머만 흘려보냅니다.
  Future<void> wait(Duration duration) async {
    world.clock.advance(duration);
    await tester.pump(duration);
    await run(const Duration(milliseconds: 400));
  }

  /// 클립보드에 글을 담아 둡니다.
  void copy(String text) =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          'Clipboard.getData' => {'text': text},
          'Clipboard.hasStrings' => {'value': true},
          _ => null,
        },
      );

  /// 창의 크기를 바꿉니다. 돌리거나, 접거나, 나누거나, 작은 창이 될 때처럼요.
  Future<void> resize(Size size, {EdgeInsets padding = EdgeInsets.zero}) async {
    tester.view
      ..physicalSize = size * _ratio
      ..padding = _padding(padding)
      ..viewPadding = _padding(padding);
    await run(const Duration(milliseconds: 400));
  }

  static FakeViewPadding _padding(EdgeInsets e) => FakeViewPadding(
        left: e.left * _ratio,
        top: e.top * _ratio,
        right: e.right * _ratio,
        bottom: e.bottom * _ratio,
      );

  /// 사진에 담길 화면.
  Widget frame(Widget child) => RepaintBoundary(key: _boundary, child: child);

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
    await tester.tap(await reveal(finder));
    await run(const Duration(milliseconds: 700));
  }

  static final _lists = find.byWidgetPredicate((w) =>
      w is Scrollable && w.axisDirection == AxisDirection.down);

  /// 화면 밖에 있으면 밀어서 보이게 합니다. 낮은 창에서는 목록 아래쪽이 아직
  /// 만들어지지도 않았습니다.
  Future<Finder> reveal(Finder finder) async {
    if (finder.hitTestable().evaluate().isNotEmpty) return finder.last;
    if (finder.evaluate().isEmpty) {
      // 이미 지나쳐 왔을 수도 있으니 맨 위에서부터 훑습니다.
      tester.state<ScrollableState>(_lists.last).position.jumpTo(0);
      await tester.pump();
    }
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 120, scrollable: _lists.last);
    }
    await tester.ensureVisible(finder.last);
    await run(const Duration(milliseconds: 300));
    return finder.last;
  }

  /// 키보드가 올라온 것처럼 창 아래를 가립니다.
  Future<void> keyboard(double height) async {
    tester.view
      ..viewInsets = FakeViewPadding(bottom: height * _ratio)
      ..padding = _padding(device.padding.copyWith(bottom: 0));
    await run(const Duration(milliseconds: 400));
  }

  /// 첫 티켓의 카운트다운을 엽니다. 넓은 화면에서는 크게 보기를 누릅니다.
  Future<void> openFirstTicket() async {
    final expand = find.bySemanticsLabel('크게 보기');
    if (expand.evaluate().isNotEmpty) return tap(expand);
    await tap(findWords(world.store.tickets.first.displayTitle));
  }

  Future<void> tapText(String text) => tap(find.text(text));

  Future<void> tapLabel(String label) => tap(find.bySemanticsLabel(label));

  /// 계기의 이름은 자리에 따라 한 줄도, 두 줄도 됩니다.
  Future<void> tapGauge(String label) =>
      tap(find.bySemanticsLabel(RegExp('^$label ')));

  /// 목록이 아닌 화면은 한 장에 다 들어와야 합니다. 밀 것이 남았다면 글이나 버튼이
  /// 숨었다는 뜻입니다. 기기에서 글자를 키웠을 때만 글을 밀어 읽게 둡니다.
  void _expectNothingHidden(String name) {
    if (tester.platformDispatcher.textScaleFactor > 1) return;
    for (final view in find.byType(SingleChildScrollView).evaluate()) {
      final part = tester.state<ScrollableState>(find
          .descendant(
              of: find.byElementPredicate((e) => e == view),
              matching: find.byType(Scrollable))
          .first);
      expect(part.position.maxScrollExtent, 0,
          reason: '$name @ ${device.name}: 화면 밖에 숨은 부분');
    }
  }

  /// 그리다가 넘치거나 던진 오류가 없는지 보고, 필요하면 사진을 남깁니다.
  Future<void> shoot(String name) async {
    expect(tester.takeException(), isNull, reason: '$name @ ${device.name}');
    _expectNothingHidden(name);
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
    await tester.pump(const Duration(seconds: 25));
    debugDisableShadows = true;
    debugDefaultTargetPlatformOverride = null;
  }
}
