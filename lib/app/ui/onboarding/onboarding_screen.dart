import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../services/services.dart';
import '../design/layout.dart';
import '../design/system_bars.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/horizon.dart';
import '../widgets/pressable.dart';
import 'onboarding_art.dart';
import '../widgets/prose.dart';

/// 처음 켰을 때 한 번 보는 세 장.
///
/// 허락을 구하지도, 가입을 시키지도 않습니다. 그림은 지평선에서 떠오르고, 넘기면
/// 다시 가라앉습니다.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Page {
  const _Page(this.headline, this.detail, this.art);

  final String headline;
  final String detail;
  final Widget art;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  final _horizon = HorizonState(energy: .5);
  int _index = 0;

  late final List<_Page> _pages = [
    const _Page(
      '해가 선에 닿는 순간,\n누르세요',
      '소리와 진동, 화면이 한 박자로 움직여요. 서버 시계에 내 네트워크와 손끝까지 '
          '계산해서 누를 때를 알려드려요.',
      BeatArt(),
    ),
    const _Page(
      '공지를 붙여넣으면\n티켓이 돼요',
      '날짜와 시각, 예매처를 알아서 찾아 채워요. 오픈 전에는 준비할 것까지 챙겨 드려요.',
      NoticeArt(),
    ),
    if (AppScope.of(context).pip.isSupported)
      const _Page(
        '예매 페이지 위에\n작은 창으로',
        '다른 앱으로 넘어가도 카운트다운이 따라가요. 박자도 끊기지 않아요.',
        FloatingArt(),
      ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    _horizon.dispose();
    super.dispose();
  }

  double get _position =>
      _controller.hasClients && _controller.position.hasContentDimensions
          ? _controller.page ?? 0
          : _index.toDouble();

  void _next() {
    HapticFeedback.selectionClick();
    if (_index == _pages.length - 1) return widget.onDone();
    _controller.nextPage(duration: Motion.slow, curve: Motion.ease);
  }

  @override
  Widget build(BuildContext context) => AppColorsScope(
        colors: AppColors.dark,
        child: SystemBars(
          over: Beam.ink,
          child: ColoredBox(
            color: Beam.ink,
            child: LayoutBuilder(builder: (context, box) {
              final size = box.biggest;
              final pad = MediaQuery.paddingOf(context);
              final layout = AppLayout.of(context);
              final book = layout.isBook ? layout.fold : null;
              final tent = layout.isTabletop ? layout.fold : null;
              // 책처럼 접었거나 낮고 넓은 창에서는 그림과 글을 나란히 놓습니다.
              final wide = book != null ||
                  tent == null && size.width > size.height * 1.15;
              final right = size.width - pad.right;
              final artEnd = book?.left ?? (wide ? size.width * .52 : right);
              // 작은 휴대폰이나 글자를 키운 기기에서는 글이 들어갈 만큼 선을 올립니다.
              // 노트북처럼 세웠으면 접힌 자리가 선입니다.
              final lineY = tent?.top ??
                  (wide
                      ? size.height * .74
                      : math.max(
                          size.height * .36,
                          math.min(
                              size.height * .54,
                              size.height -
                                  _pages
                                      .map((p) => _Words.heightOf(
                                          context, p, right - pad.left))
                                      .reduce(math.max))));
              final art =
                  Rect.fromLTRB(pad.left, pad.top + 48, artEnd, lineY);
              final words = wide
                  ? Rect.fromLTRB(
                      book?.right ?? artEnd, pad.top, right, size.height)
                  : Rect.fromLTRB(pad.left, tent?.bottom ?? lineY, right,
                      size.height);
              return Stack(
                children: [
                  Positioned.fill(
                    child: Horizon(
                        state: _horizon, line: lineY / size.height),
                  ),
                  Positioned.fromRect(
                    rect: art,
                    child: ExcludeSemantics(
                      child: ClipRect(
                        clipper: const _AboveLine(),
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, _) => Stack(
                            children: [
                              for (final (i, page) in _pages.indexed)
                                _rising(i, art.height, page.art),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: PageView(
                      controller: _controller,
                      onPageChanged: (i) => setState(() => _index = i),
                      children: [
                        for (final page in _pages)
                          MediaQuery.withClampedTextScaling(
                            // 눕힌 휴대폰에서는 이보다 키우면 글이 다 들어가지 않습니다.
                            maxScaleFactor:
                                wide && layout.isShort ? 1.15 : 1.5,
                            child: _Words(page: page, box: words, wide: wide),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: words.left,
                    right: size.width - words.right,
                    bottom: math.max(pad.bottom, 14) + 14,
                    child: _footer(),
                  ),
                  Positioned(
                    right: pad.right + 8,
                    top: pad.top + 6,
                    child: AnimatedOpacity(
                      duration: Motion.normal,
                      opacity: _index == _pages.length - 1 ? 0 : 1,
                      child: IgnorePointer(
                        ignoring: _index == _pages.length - 1,
                        child: PlainTextButton('건너뛰기', onTap: widget.onDone),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
      );

  Widget _rising(int index, double height, Widget art) {
    // 절반을 넘기 전에 가라앉고, 넘은 다음에 떠오릅니다.
    final up = (1 - (_position - index).abs() * 2).clamp(0.0, 1.0);
    return Positioned.fill(
      child: Offstage(
        offstage: up == 0,
        child: TickerMode(
          enabled: up > 0,
          child: Transform.translate(
            offset: Offset(0, (1 - Curves.easeOut.transform(up)) * height),
            // 그림 속의 글자는 그림입니다. 기기에서 키워도 그대로 둡니다.
            child: MediaQuery.withNoTextScaling(child: art),
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    final last = _index == _pages.length - 1;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: '${_pages.length}장 중 ${_index + 1}장',
                  child: Row(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        AnimatedContainer(
                          duration: Motion.normal,
                          curve: Motion.ease,
                          width: i == _index ? 22 : 7,
                          height: 7,
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: i == _index
                                ? const Color(0xFFFFFFFF)
                                : const Color(0x40FFFFFF),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Pressable(
                onTap: _next,
                label: last ? '시작하기' : '다음',
                child: AnimatedContainer(
                  duration: Motion.normal,
                  curve: Motion.ease,
                  height: 56,
                  width: last ? 148 : 104,
                  alignment: Alignment.center,
                  decoration: const ShapeDecoration(
                      shape: StadiumBorder(), color: Color(0xFFFFFFFF)),
                  child: Text(
                    last ? '시작하기' : '다음',
                    maxLines: 1,
                    softWrap: false,
                    style: AppText.bodyStrong.copyWith(color: Beam.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 선 아래로 가라앉은 부분만 가립니다. 위와 옆은 그대로 둡니다.
class _AboveLine extends CustomClipper<Rect> {
  const _AboveLine();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, -200, size.width * 2, size.height);

  @override
  bool shouldReclip(_AboveLine old) => false;
}

class _Words extends StatelessWidget {
  const _Words({required this.page, required this.box, required this.wide});

  final _Page page;
  final Rect box;
  final bool wide;

  static const _maxWidth = 432.0;
  static const _side = 24.0;
  static const _top = 30.0;
  static const _gap = 12.0;

  /// 아래쪽 단추가 차지하는 자리.
  static double _bottom(BuildContext context) =>
      math.max(MediaQuery.paddingOf(context).bottom, 14.0) + 84;

  /// 선 아래에 글을 모두 보여 주는 데 필요한 높이.
  static double heightOf(BuildContext context, _Page page, double width) {
    final room = math.min(_maxWidth, width - _side * 2);
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: keepWords(text), style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: room);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    return _top +
        measure(page.headline, AppText.display) +
        _gap +
        measure(page.detail, AppText.body) +
        _bottom(context);
  }

  @override
  Widget build(BuildContext context) {
    const colors = AppColors.dark;
    final bottom = _bottom(context);
    return Stack(
      children: [
        Positioned.fromRect(
          rect: box,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                _side, wide ? 48 : _top, _side, bottom),
            child: Align(
              alignment: wide ? Alignment.center : Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TitleText(page.headline,
                          style: AppText.display
                              .copyWith(color: colors.text)),
                      const SizedBox(height: _gap),
                      Prose(page.detail,
                          style:
                              AppText.body.copyWith(color: colors.textDim)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
