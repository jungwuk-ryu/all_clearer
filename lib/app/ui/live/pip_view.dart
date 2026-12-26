import 'package:flutter/widgets.dart';

import '../../live/live_session.dart';
import '../design/tokens.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/horizon.dart';
import '../widgets/stage.dart';
import 'live_horizon.dart';

/// 안드로이드의 작은 창에 보이는 화면. 숫자와 해, 제목만 남깁니다.
class PipView extends StatefulWidget {
  const PipView({super.key, required this.session});

  final LiveSession session;

  @override
  State<PipView> createState() => _PipViewState();
}

class _PipViewState extends State<PipView>
    with TickerProviderStateMixin, FrameClockMixin {
  final _digits = DigitCanvas();
  late final LiveHorizon _horizon = LiveHorizon(widget.session, frame);

  @override
  get frameSource => widget.session.services.clock;

  @override
  void dispose() {
    _horizon.dispose();
    _digits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final lineY = h * .80;
          final r = h * .034;
          final bounce = h * .15;
          return Horizon(
            state: _horizon,
            line: .80,
            animate: false,
            child: CustomPaint(
              painter: StagePainter(
                frame: frame,
                countdown: widget.session,
                canvasDigits: _digits,
                maxDigits: h * .74,
                flash: widget.session.services.store.settings.flash,
                geometry: StageGeometry(
                  digits: Rect.fromLTRB(w * .06, h * .10, w * .94, h * .74),
                  counting: Rect.fromLTRB(
                      w * .06, h * .04, w * .94, lineY - bounce - r * 2),
                  lineY: lineY,
                  sunX: w / 2,
                  sunRadius: r,
                  bounce: bounce,
                ),
              ),
              child: Align(
                alignment: const Alignment(0, .93),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: w * .06),
                  child: Text(
                    widget.session.ticket.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: AppText.tiny.copyWith(
                        fontSize: h * .078, color: const Color(0xB3FFFFFF)),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
