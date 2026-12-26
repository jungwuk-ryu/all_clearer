import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/time/time_source.dart';
import '../../core/timing/countdown.dart';
import '../../services/services.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/site_mark.dart';
import '../widgets/stage.dart';
import '../widgets/ticket_shape.dart';

/// 넷부터 세고 잠깐 쉬었다가 다시 셉니다.
class _Loop implements Countdown {
  const _Loop();

  static const _countUs = 4300000;
  static const _periodUs = 6400000;

  @override
  int leftUs(int monoUs) => _countUs - monoUs % _periodUs;

  @override
  int beatLeftUs(int monoUs) => leftUs(monoUs);

  @override
  int clockUs(int monoUs) => monoUs;
}

/// 해가 선 위에서 박자를 셉니다.
class BeatArt extends StatefulWidget {
  const BeatArt({super.key});

  @override
  State<BeatArt> createState() => _BeatArtState();
}

class _BeatArtState extends State<BeatArt>
    with TickerProviderStateMixin, FrameClockMixin {
  final _digits = DigitCanvas();

  @override
  get frameSource => AppScope.of(context).clock;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        final bounce = math.min(104.0, size.height * .30);
        return CustomPaint(
          size: size,
          painter: StagePainter(
            frame: frame,
            countdown: const _Loop(),
            canvasDigits: _digits,
            flash: false,
            maxDigits: math.min(size.width * .5, 230),
            geometry: StageGeometry(
              digits: Rect.fromLTRB(
                  24, 0, size.width - 24, size.height - bounce - 30),
              lineY: size.height,
              sunX: size.width / 2,
              sunRadius: 11,
              bounce: bounce,
            ),
          ),
        );
      });
}

/// 공지에서 날짜와 예매처를 찾아 티켓으로 옮깁니다.
class NoticeArt extends StatelessWidget {
  const NoticeArt({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale =
            math.min(box.maxWidth / 390, box.maxHeight / 330).clamp(.5, 1.25);
        return Center(
          child: Transform.scale(
            scale: scale,
            child: SizedBox(
              width: 340,
              height: 300,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 18,
                    top: 6,
                    child: Transform.rotate(
                        angle: -.045, child: const _Notice()),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 14,
                    child: Transform.rotate(
                        angle: .035, child: const _MiniTicket()),
                  ),
                ],
              ),
            ),
          ),
        );
      });
}

class _Notice extends StatelessWidget {
  const _Notice();

  @override
  Widget build(BuildContext context) {
    const dim = Color(0xFF6B728B);
    TextStyle style(double size, Color color, [double weight = 520]) =>
        AppText.body.copyWith(
            fontSize: size,
            height: 1.5,
            color: color,
            fontVariations: [FontVariation.weight(weight)]);
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Row(
            children: [
              SizedBox(width: 58, child: Text(label, style: style(12.5, dim))),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: const RampGradient(
                      colors: [Color(0x4022D3F5), Color(0x408B6CF2)]),
                ),
                child: Text(value,
                    style: style(13.5, const Color(0xFF11131B), 660)),
              ),
            ],
          ),
        );
    return Container(
      width: 268,
      height: 196,
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
      decoration: ShapeDecoration(
        color: const Color(0xFFF7F8FC),
        shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(24)),
        shadows: const [
          BoxShadow(
              color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 16)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('겨울 콘서트 티켓 오픈 안내',
              style: style(16, const Color(0xFF11131B), 720)),
          const SizedBox(height: 2),
          line('일반예매', '1월 15일(금) 오후 8시'),
          line('예매처', '멜론티켓'),
          const SizedBox(height: 14),
          for (final width in const [206.0, 148.0])
            Container(
              width: width,
              height: 7,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: const ShapeDecoration(
                  shape: StadiumBorder(), color: Color(0x1A1B2340)),
            ),
        ],
      ),
    );
  }
}

class _MiniTicket extends StatelessWidget {
  const _MiniTicket();

  @override
  Widget build(BuildContext context) {
    const colors = AppColors.dark;
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: TicketBorder(
            cut: 92, radius: 24, notch: 8, axis: Axis.vertical),
        shadows: [
          BoxShadow(
              color: Color(0x80000000), blurRadius: 36, offset: Offset(0, 14)),
        ],
      ),
      child: Container(
        width: 296,
        height: 96,
        clipBehavior: Clip.antiAlias,
        decoration: const ShapeDecoration(
          color: Color(0xFF1C1F2A),
          shape: TicketBorder(
              cut: 92, radius: 24, notch: 8, axis: Axis.vertical),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 91,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('1/15',
                      style: AppText.digits(25,
                          weight: 720, width: 98, color: colors.text)),
                  Text('금 20:00',
                      style: AppText.tiny.copyWith(color: colors.textDim)),
                ],
              ),
            ),
            const Perforation(
                color: Color(0x40FFFFFF), axis: Axis.vertical, inset: 14),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('겨울 콘서트',
                      style: AppText.heading.copyWith(color: colors.text)),
                  Text('멜론티켓',
                      style: AppText.caption.copyWith(color: colors.textDim)),
                ],
              ),
            ),
            SiteMark(SiteSource('ticket.melon.com'), size: 36),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }
}

/// 예매 페이지 위에 떠 있는 작은 창.
class FloatingArt extends StatelessWidget {
  const FloatingArt({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final height = box.maxHeight * .94;
        final width = math.min(height * .70, box.maxWidth * .62);
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Positioned(
              bottom: -height * .22,
              child: CustomPaint(
                size: Size(width, height * 1.16),
                painter: const _PagePainter(),
              ),
            ),
            Positioned(
              top: box.maxHeight * .20,
              left: box.maxWidth / 2 - width * .18,
              child: _Window(width: width * .82),
            ),
          ],
        );
      });
}

class _Window extends StatelessWidget {
  const _Window({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final clock = AppScope.of(context).clock;
    return Container(
      width: width,
      height: width * 9 / 16,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: Beam.ink,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        shadows: const [
          BoxShadow(
              color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 18)),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: FittedBox(
                child: TickingText(
                  () {
                    // 23초부터 14초까지 되풀이합니다.
                    final left = 23000000 - clock.nowUs() % 9000000;
                    final tenths = left ~/ 100000;
                    return '00:${tenths ~/ 10}.${tenths % 10}';
                  },
                  style: AppText.digits(60,
                      weight: 700, width: 104, color: const Color(0xFFFFFFFF)),
                ),
              ),
            ),
          ),
          Container(
            height: 3,
            decoration: const BoxDecoration(gradient: Beam.horizontal),
          ),
          SizedBox(height: width * .11),
        ],
      ),
    );
  }
}

/// 예매 페이지를 흉내 낸 그림: 주소창, 제목, 좌석.
class _PagePainter extends CustomPainter {
  const _PagePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 100;
    RRect box(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x * unit, y * unit, w * unit, h * unit),
            Radius.circular(r * unit));
    final frame = RSuperellipse.fromRectAndRadius(
        Offset.zero & size, Radius.circular(unit * 15));
    canvas
      ..drawRSuperellipse(frame, Paint()..color = const Color(0xFF1B1E2A))
      ..drawRSuperellipse(
          frame,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0x40FFFFFF));
    final soft = Paint()..color = const Color(0x1FFFFFFF);
    final faint = Paint()..color = const Color(0x12FFFFFF);
    canvas
      ..drawRRect(box(37, 5, 26, 5.5, 3), Paint()..color = Beam.ink)
      ..drawRRect(box(9, 15, 82, 10, 5), soft)
      ..drawRRect(box(9, 31, 52, 6, 3), soft)
      ..drawRRect(box(9, 40, 34, 4.5, 2.2), faint);
    final random = math.Random(7);
    for (var row = 0; row < 12; row++) {
      for (var column = 0; column < 12; column++) {
        if (column == 4 || column == 8) continue;
        final open = random.nextDouble() < .2;
        canvas.drawRRect(
          box(9 + column * 6.9, 52 + row * 6.9, 5.2, 5.2, 1.5),
          open
              ? (Paint()
                ..color = Color.lerp(
                    Beam.colors[0], Beam.colors[2], column / 12)!)
              : faint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) => false;
}
