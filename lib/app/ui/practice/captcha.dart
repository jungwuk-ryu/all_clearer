import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';

/// 보안문자 한 판. 키보드 위에 남는 자리에 맞춰 놓습니다.
class CaptchaRound extends StatelessWidget {
  const CaptchaRound({super.key, required this.onSolved, this.timed = false});

  final ValueChanged<int> onSolved;

  /// 걸린 시간을 위에 보여줄지.
  final bool timed;

  static const _picture = 128.0;

  @override
  Widget build(BuildContext context) {
    final low = CaptchaPad.isLow(context);
    return LayoutBuilder(builder: (context, box) {
      final timer = timed && !low ? 52.0 : 0.0;
      // 그림을 뺀 나머지: 시계, 입력 칸, 틀렸을 때의 안내.
      final rest = timer + CaptchaPad.entryHeight + 8;
      // 작은 휴대폰에서는 입력 칸이 키보드에 가리지 않도록 그림을 낮춥니다.
      final tight = box.maxHeight < rest + _picture + 40;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, low || tight ? 6 : 24, 20, low || tight ? 0 : 24),
        child: Center(
          child: Column(
            children: [
              if (timer > 0)
                SizedBox(
                  height: timer,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ElapsedText(
                      style: AppText.digits(34,
                          weight: 640,
                          width: 100,
                          height: 1.1,
                          color: AppColors.dark.text),
                    ),
                  ),
                ),
              CaptchaPad(
                onSolved: onSolved,
                pictureHeight: low
                    ? (box.maxHeight - 6).clamp(60.0, 104.0)
                    : (box.maxHeight - rest).clamp(84.0, _picture),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// 보안문자 한 문제.
///
/// 여섯 글자를 다 적으면 확인 버튼을 누르지 않아도 바로 채점합니다.
class CaptchaPad extends StatefulWidget {
  const CaptchaPad({
    super.key,
    required this.onSolved,
    required this.pictureHeight,
    this.random,
  });

  /// 걸린 시간(µs).
  final ValueChanged<int> onSolved;
  final double pictureHeight;
  final math.Random? random;

  static const length = 6;

  /// 그림 아래에 필요한 높이.
  static const entryHeight = _gap + _field + _notice;
  static const _gap = 14.0;
  static const _field = 60.0;
  static const _notice = 32.0;

  /// 가로로 든 휴대폰처럼 키보드 위에 남는 높이가 아주 낮은지. 이때는 그림과 입력
  /// 칸을 나란히 놓습니다.
  static bool isLow(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width > 560 &&
        size.height - MediaQuery.viewInsetsOf(context).bottom < 360;
  }

  @override
  State<CaptchaPad> createState() => _CaptchaPadState();
}

class _CaptchaPadState extends State<CaptchaPad>
    with SingleTickerProviderStateMixin {
  /// 헷갈리는 I, O, Q는 뺍니다.
  static const _letters = 'ABCDEFGHJKLMNPRSTUVWXYZ';

  late final math.Random _random = widget.random ?? math.Random();
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _entry = GlobalKey();
  final _watch = Stopwatch()..start();
  late String _answer = _next();
  late int _seed = _random.nextInt(1 << 30);
  bool _wrong = false;
  bool _solved = false;

  String _next() => String.fromCharCodes([
        for (var i = 0; i < CaptchaPad.length; i++)
          _letters.codeUnitAt(_random.nextInt(_letters.length)),
      ]);

  @override
  void initState() {
    super.initState();
    // 앞 문제의 칸이 초점을 쥔 채 사라지므로 autofocus로는 이어받지 못합니다.
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _shake.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _renew() => setState(() {
        _answer = _next();
        _seed = _random.nextInt(1 << 30);
        _input.clear();
        _focus.requestFocus();
      });

  void _typed(String text) {
    if (_solved) return;
    if (_wrong) setState(() => _wrong = false);
    if (text.length < CaptchaPad.length) return;
    if (text.toUpperCase() == _answer) {
      _solved = true;
      HapticFeedback.lightImpact();
      widget.onSolved(_watch.elapsedMicroseconds);
      return;
    }
    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
    _renew();
    setState(() => _wrong = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final low = CaptchaPad.isLow(context);
    final picture = AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(
            math.sin(_shake.value * math.pi * 5) * 10 * (1 - _shake.value), 0),
        child: child,
      ),
      child: Semantics(
        label: '보안문자 그림',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: widget.pictureHeight,
            width: double.infinity,
            child: CustomPaint(
                painter: CaptchaPainter(text: _answer, seed: _seed)),
          ),
        ),
      ),
    );
    final entry = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                height: CaptchaPad._field,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: ShapeDecoration(
                  color: const Color(0x17FFFFFF),
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                        color: _wrong
                            ? colors.danger
                            : const Color(0x1FFFFFFF),
                        width: 1.4),
                  ),
                ),
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardAppearance: Brightness.dark,
                  keyboardType: TextInputType.visiblePassword,
                  textCapitalization: TextCapitalization.characters,
                  textAlign: TextAlign.center,
                  cursorColor: colors.accent,
                  onChanged: _typed,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
                    LengthLimitingTextInputFormatter(CaptchaPad.length),
                    _UpperCase(),
                  ],
                  style: AppText.digits(26,
                          weight: 700, width: 110, color: colors.text)
                      .copyWith(letterSpacing: 6),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    // 낮은 창에는 안내를 따로 둘 높이가 없어 빈 칸에 적습니다.
                    hintText: low && _wrong ? '달라요. 다시 적어 주세요' : '여섯 글자',
                    hintStyle:
                        AppText.body.copyWith(color: colors.textFaint),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            GlassIconButton(AppIcons.refresh,
                size: 58, label: '다른 문자로 바꾸기', onTap: _renew),
          ],
        ),
        if (!low)
          SizedBox(
            height: CaptchaPad._notice,
            child: Center(
              child: Text(
                _wrong ? '달라요. 새 문자를 적어 주세요.' : '',
                style: AppText.caption.copyWith(color: colors.danger),
              ),
            ),
          ),
      ],
    );
    // 배치가 바뀌어도 입력 칸과 키보드를 그대로 둡니다.
    final field = KeyedSubtree(key: _entry, child: entry);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: low ? 720 : 420),
      child: low
          ? Row(
              spacing: 18,
              children: [Expanded(child: picture), Expanded(child: field)],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              spacing: CaptchaPad._gap,
              children: [picture, field],
            ),
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
          TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// 비틀린 글자와 방해선.
class CaptchaPainter extends CustomPainter {
  const CaptchaPainter({required this.text, required this.seed});

  final String text;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    double between(double a, double b) => a + (b - a) * random.nextDouble();
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFFEDEFF6));

    void scribble(Color color, double width) {
      final path = Path()..moveTo(-10, between(0, size.height));
      var x = -10.0;
      while (x < size.width + 10) {
        final step = between(40, 90);
        path.quadraticBezierTo(x + step / 2, between(0, size.height), x + step,
            between(size.height * .1, size.height * .9));
        x += step;
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width);
    }

    for (var i = 0; i < 90; i++) {
      canvas.drawCircle(
          Offset(between(0, size.width), between(0, size.height)),
          between(.6, 1.8),
          Paint()..color = Color.fromRGBO(60, 70, 110, between(.12, .4)));
    }
    scribble(const Color(0x594A5CA8), 2);

    final scale = (size.height / 116).clamp(.6, 1.0);
    final slot = (size.width - 40) / text.length;
    for (var i = 0; i < text.length; i++) {
      final hue = between(200, 300);
      final painter = TextPainter(
        text: TextSpan(
          text: text[i],
          style: AppText.digits(
            between(50, 62) * scale,
            weight: between(420, 900),
            width: between(70, 140),
            height: 1,
            color: HSLColor.fromAHSL(1, hue, .55, between(.24, .42)).toColor(),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final center = Offset(20 + slot * (i + .5) + between(-4, 4),
              size.height / 2 + between(-14, 14) * scale);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(between(-.38, .38))
        ..skew(between(-.28, .28), between(-.1, .1));
      painter
        ..paint(canvas, Offset(-painter.width / 2, -painter.height / 2))
        ..dispose();
      canvas.restore();
    }
    scribble(const Color(0x803B4A8F), 2.4);
    scribble(const Color(0x666B4A9F), 1.6);
  }

  @override
  bool shouldRepaint(CaptchaPainter old) =>
      old.text != text || old.seed != seed;
}

/// 매 순간 늘어나는 경과 시간.
class ElapsedText extends StatefulWidget {
  const ElapsedText({super.key, required this.style});

  final TextStyle style;

  @override
  State<ElapsedText> createState() => _ElapsedTextState();
}

class _ElapsedTextState extends State<ElapsedText> {
  final _watch = Stopwatch()..start();
  late final Timer _timer = Timer.periodic(
      const Duration(milliseconds: 100), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        (_watch.elapsedMilliseconds / 1000).toStringAsFixed(1),
        style: widget.style,
      );
}
