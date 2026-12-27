import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/ramp.dart';
import '../design/system_bars.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/horizon.dart';
import '../widgets/prose.dart';

/// 연습 화면의 자리. 라이브 화면과 마찬가지로 선 위에는 볼 것, 아래에는 읽고 누를
/// 것을 놓습니다.
@immutable
class DrillGeometry {
  const DrillGeometry._({
    required this.size,
    required this.lineY,
    required this.scene,
    required this.words,
    required this.beside,
  });

  final Size size;
  final double lineY;

  /// 선 위의 칸. 아래 변이 선입니다.
  final Rect scene;

  /// 글과 버튼이 놓일 칸.
  final Rect words;

  /// 글이 선 아래가 아니라 오른쪽에 있는지.
  final bool beside;

  double get line => lineY / size.height;

  /// 글자를 어디까지 키울지. 낮은 창에서 더 키우면 읽을 글보다 밀어야 할 글이
  /// 많아집니다.
  static double textOf(BuildContext context) => math.min(
      MediaQuery.textScalerOf(context).scale(1),
      AppLayout.of(context).isShort ? 1.2 : 1.5);

  /// 선 아래에 글과 버튼이 다 들어가는 선의 높이. [words]는 글이, [rest]는 버튼과
  /// 여백이 차지하는 높이입니다.
  static double lineFor(
    BuildContext context, {
    required double words,
    required double rest,
    required double most,
  }) {
    // 글자를 키우면 줄 수도 함께 늘어나서, 글은 배율보다 가파르게 길어집니다.
    final need = rest + words * math.pow(textOf(context), 1.5);
    return (1 - need / MediaQuery.sizeOf(context).height)
        .clamp(.30, most)
        .toDouble();
  }

  /// 제목 줄 아래, 직접 해 보는 내용이 놓일 칸.
  ///
  /// 반쯤 접힌 화면에서는 접힌 자리를 피합니다. [hands]면 손이 닿는 면에 놓고, 책처럼
  /// 접었을 때는 두 면을 다 내줍니다.
  static Rect bodyOf(BuildContext context, {required bool hands}) {
    final layout = AppLayout.of(context);
    final size = layout.size;
    final pad = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final fold = layout.fold;
    final body = Rect.fromLTRB(
      pad.left,
      pad.top + 60,
      size.width - pad.right,
      size.height - math.max(keyboard, math.max(pad.bottom, 12)),
    );
    if (layout.isTabletop) {
      return hands
          ? Rect.fromLTRB(body.left, fold!.bottom, body.right, body.bottom)
          : Rect.fromLTRB(body.left, body.top, body.right,
              math.min(fold!.top, body.bottom));
    }
    if (layout.isBook && !hands) {
      return Rect.fromLTRB(body.left, body.top, fold!.left, body.bottom);
    }
    return body;
  }

  /// [line]은 접히지 않은 화면에서 선의 높이(0~1)입니다. 글과 버튼이 없는 장면이면
  /// [panel]을 꺼서 폭을 다 씁니다.
  static DrillGeometry of(
    BuildContext context,
    double line, {
    bool panel = true,
  }) {
    final layout = AppLayout.of(context);
    final size = layout.size;
    final pad = MediaQuery.paddingOf(context);
    final fold = layout.fold;
    final left = pad.left + 24;
    final right = size.width - pad.right - 24;
    final top = pad.top + 68;
    final bottom = size.height - math.max(pad.bottom, 12) - 12;

    final flat = size.height < 480 && size.width > size.height * 1.3;
    if (layout.isBook || (panel && flat)) {
      final end = layout.isBook ? fold!.left : size.width * .52;
      final start = layout.isBook ? fold!.right : end;
      final lineY = size.height * .70;
      return DrillGeometry._(
        size: size,
        lineY: lineY,
        scene: Rect.fromLTRB(left, top, end - 24, lineY),
        // 눕힌 휴대폰은 높이가 빠듯하므로 글을 위아래 끝까지 놓습니다.
        words: layout.isBook
            ? Rect.fromLTRB(start + 24, pad.top + 20, right, bottom)
            : Rect.fromLTRB(start + 24, pad.top + 10, right,
                size.height - math.max(pad.bottom, 12)),
        beside: true,
      );
    }
    final lineY = layout.isTabletop ? fold!.top : size.height * line;
    final under = (layout.isTabletop ? fold!.bottom : lineY) + 30;
    final width = math.min(right - left, 440.0);
    final x = left + (right - left - width) / 2;
    return DrillGeometry._(
      size: size,
      lineY: lineY,
      scene: Rect.fromLTRB(left, top, right, lineY),
      words: Rect.fromLTRB(x, under, x + width,
          math.min(bottom, under + 260 + 160 * textOf(context))),
      beside: false,
    );
  }
}

/// 연습 화면의 공통 뼈대: 지평선, 닫기, 제목, 진행 점.
class DrillScaffold extends StatefulWidget {
  const DrillScaffold({
    super.key,
    required this.title,
    this.page,
    this.child,
    this.hands = false,
    this.sky,
    this.line,
    this.horizon,
    this.steps = 0,
    this.step = 0,
  });

  final String title;

  /// 화면 전체에 깔고 [DrillGeometry]로 스스로 자리를 잡는 내용.
  final Widget? page;

  /// 제목 아래, 안전 영역 안에 놓는 내용.
  final Widget? child;

  /// [child]가 손으로 누르는 내용인지.
  final bool hands;

  /// 세워 둔 화면에서 [child]가 아래쪽 면에 있을 때 위쪽 면에 놓을 것.
  final Widget? sky;

  /// 선의 높이(0~1). 비우면 선이 화면 아래로 가라앉습니다.
  final double? line;

  /// 빛을 직접 다룰 때.
  final HorizonState? horizon;

  /// 모두 몇 판인지. 0이면 점을 그리지 않습니다.
  final int steps;

  /// 끝낸 판 수.
  final int step;

  @override
  State<DrillScaffold> createState() => _DrillScaffoldState();
}

class _DrillScaffoldState extends State<DrillScaffold> {
  final _rest = HorizonState(energy: .42);

  @override
  void dispose() {
    _rest.dispose();
    super.dispose();
  }

  static Widget _fill(Widget? current, List<Widget> previous) =>
      Stack(fit: StackFit.expand, children: [...previous, ?current]);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final layout = AppLayout.of(context);
    final standing = layout.isTabletop && widget.child != null;
    final line =
        standing ? layout.fold!.top / layout.size.height : widget.line ?? 1.14;
    return AppColorsScope(
      colors: AppColors.dark,
      child: SystemBars(
        over: Beam.ink,
        child: Stack(
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: line),
                duration: still ? Duration.zero : Motion.slow,
                curve: Motion.ease,
                builder: (context, line, _) => Horizon(
                  state: widget.horizon ?? _rest,
                  line: line,
                ),
              ),
            ),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Motion.normal,
                layoutBuilder: _fill,
                child: widget.page ?? const SizedBox.shrink(),
              ),
            ),
            if (standing && widget.hands && widget.sky != null)
              Positioned.fromRect(
                rect: DrillGeometry.bodyOf(context, hands: false),
                child: widget.sky!,
              ),
            Positioned.fromRect(
              rect: DrillGeometry.bodyOf(context, hands: widget.hands),
              child: AnimatedSwitcher(
                duration: Motion.normal,
                layoutBuilder: _fill,
                child: widget.child ?? const SizedBox.shrink(),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      GlassIconButton(AppIcons.close,
                          label: '연습 끝내기',
                          onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 14),
                      // 글자를 눌러도 아래 화면이 눌린 것으로 칩니다.
                      Expanded(
                        child: IgnorePointer(
                          child: Semantics(
                            header: true,
                            child: Text(widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.heading
                                    .copyWith(color: AppColors.dark.text)),
                          ),
                        ),
                      ),
                      if (widget.steps > 0)
                        IgnorePointer(
                          child:
                              StepDots(steps: widget.steps, step: widget.step),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.steps, required this.step});

  final int steps;
  final int step;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$steps번 중 $step번 끝',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            for (var i = 0; i < steps; i++)
              AnimatedContainer(
                duration: Motion.normal,
                curve: Motion.ease,
                width: i == step ? 16 : 6,
                height: 6,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: i < step
                      ? const Color(0xFFFFFFFF)
                      : i == step
                          ? Beam.colors[0]
                          : const Color(0x33FFFFFF),
                ),
              ),
          ],
        ),
      );
}

/// 선 위에 그림이나 숫자, 선 아래에 글과 버튼을 놓은 한 장.
class DrillPage extends StatelessWidget {
  const DrillPage({
    super.key,
    required this.geometry,
    required this.scene,
    required this.words,
    required this.actions,
    this.onLine,
    this.lift = 0,
  });

  final DrillGeometry geometry;

  /// 선 위에 놓을 것.
  final Widget scene;

  /// 선에서 띄울 거리.
  final double lift;

  /// 선에 걸쳐 놓을 것.
  final Widget? onLine;
  final List<Widget> words;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final g = geometry;
    return Stack(
      children: [
        if (g.beside) DrillShade(geometry: g),
        Positioned.fromRect(
          rect: g.scene,
          child: Padding(
            padding: EdgeInsets.only(bottom: lift),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: scene,
            ),
          ),
        ),
        if (onLine != null)
          Positioned.fromRect(
            rect: Rect.fromCenter(
                center: Offset(g.scene.center.dx, g.lineY),
                width: math.min(g.scene.width, 440),
                height: 56),
            child: onLine!,
          ),
        Positioned.fromRect(
          rect: g.words,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: DrillGeometry.textOf(context),
            child: Column(
              mainAxisAlignment: g.beside
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                // 넘치면 글만 밀립니다. 버튼은 언제나 보입니다.
                Flexible(
                  child: SingleChildScrollView(
                    child:
                        Column(mainAxisSize: MainAxisSize.min, children: words),
                  ),
                ),
                const SizedBox(height: 24),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 글이 옆에 있을 때 지평선의 빛이 글 뒤까지 번지지 않게 가립니다.
class DrillShade extends StatelessWidget {
  const DrillShade({super.key, required this.geometry});

  final DrillGeometry geometry;

  @override
  Widget build(BuildContext context) => Positioned(
        left: geometry.scene.right - 40,
        right: 0,
        top: 0,
        bottom: 0,
        child: const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RampGradient(
                colors: [Color(0x000B0C12), Beam.ink],
                stops: [0, .22],
              ),
            ),
          ),
        ),
      );
}

/// 연습 시작 전의 설명.
class DrillIntro extends StatelessWidget {
  const DrillIntro({
    super.key,
    required this.art,
    required this.headline,
    required this.detail,
    required this.onStart,
    this.option,
    this.lift = 0,
    this.startLabel = '시작하기',
  });

  final Widget art;
  final double lift;
  final String headline;
  final String detail;
  final VoidCallback onStart;

  /// 시작하기 전에 고를 것. 버튼 위에 놓습니다.
  final Widget? option;
  final String startLabel;

  /// 고를 것이 하나 더 있으면([option]) 그 자리도 남깁니다.
  static DrillGeometry geometryOf(BuildContext context,
          {bool option = false}) =>
      DrillGeometry.of(
          context,
          DrillGeometry.lineFor(context,
              words: 157, rest: option ? 233 : 130, most: .46));

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return DrillPage(
      geometry: geometryOf(context, option: option != null),
      scene: art,
      lift: lift,
      words: [
        Prose(headline,
            textAlign: TextAlign.center,
            style: AppText.display.copyWith(color: colors.text)),
        const SizedBox(height: 10),
        Prose(detail,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: colors.textDim)),
      ],
      actions: [
        ?option,
        AppButton(startLabel, kind: ButtonKind.bright, onTap: onStart),
      ],
    );
  }
}

/// 연습 결과: 선 위에 큰 숫자 하나, 아래에 한마디와 버튼 둘.
class DrillResult extends StatelessWidget {
  const DrillResult({
    super.key,
    required this.value,
    required this.caption,
    required this.headline,
    required this.detail,
    required this.onAgain,
    this.onLine,
    this.extra,
  });

  final String value;
  final String caption;
  final String headline;
  final String detail;
  final VoidCallback onAgain;

  /// 선에 걸쳐 그릴 것.
  final Widget? onLine;

  /// 한마디 위에 놓을 것.
  final Widget? extra;

  static DrillGeometry geometryOf(BuildContext context) => DrillGeometry.of(
      context,
      DrillGeometry.lineFor(context, words: 165, rest: 208, most: .40));

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return DrillPage(
      geometry: geometryOf(context),
      lift: 26,
      onLine: onLine,
      scene: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(caption, style: AppText.label.copyWith(color: colors.textDim)),
          Text(
            value,
            style: AppText.digits(88,
                weight: 800, width: 118, color: colors.text),
          ),
        ],
      ),
      words: [
        if (extra != null) ...[extra!, const SizedBox(height: 26)],
        Prose(headline,
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: colors.text)),
        const SizedBox(height: 6),
        Prose(detail,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: colors.textDim)),
      ],
      actions: [
        AppButton('완료',
            kind: ButtonKind.bright,
            onTap: () => Navigator.of(context).maybePop()),
        AppButton('한 번 더',
            kind: ButtonKind.neutral, icon: AppIcons.repeat, onTap: onAgain),
      ],
    );
  }
}
