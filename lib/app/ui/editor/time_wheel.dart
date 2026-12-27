import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';

enum WheelPart {
  hour(24, 3600, '시'),
  minute(60, 60, '분'),
  second(60, 1, '초');

  const WheelPart(this.count, this.seconds, this.label);

  /// 바퀴에 새겨진 눈금의 수.
  final int count;

  /// 눈금 하나가 몇 초인지.
  final int seconds;
  final String label;

  /// 0시부터 [time]초가 지난 시각에서 이 바퀴가 가리킬 눈금.
  int of(int time) => time ~/ seconds % count;
}

/// 시·분·초를 굴려서 고르는 바퀴.
///
/// 바퀴가 가리키는 시각과 [onChanged]로 알린 시각은 언제나 같습니다. 두 바퀴를 한꺼번에
/// 굴리거나, 저절로 도는 바퀴를 손으로 붙잡아도 그렇습니다.
class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.seconds,
    required this.parts,
    required this.onChanged,
  });

  /// 0시부터 센 초.
  final int seconds;
  final List<WheelPart> parts;
  final ValueChanged<int> onChanged;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  static const _extent = 42.0;

  /// 마지막으로 알았거나 알린 시각. 한 프레임에 두 바퀴가 넘어가면 [TimeWheel.seconds]는
  /// 아직 앞의 변화를 모릅니다.
  late int _time = widget.seconds;

  /// 밖에서 고른 시각을 따라 도는 바퀴. 멈출 때까지 되알리지 않습니다.
  final Set<WheelPart> _following = {};

  late final Map<WheelPart, FixedExtentScrollController> _controllers = {
    for (final part in WheelPart.values)
      part: FixedExtentScrollController(initialItem: part.of(_time)),
  };

  @override
  void didUpdateWidget(TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.seconds == _time) return;
    _time = widget.seconds;
    for (final part in widget.parts) {
      final controller = _controllers[part]!;
      if (!controller.hasClients) continue;
      final current = controller.selectedItem;
      // 가까운 방향으로 굴립니다.
      var delta = (part.of(_time) - current) % part.count;
      if (delta == 0) continue;
      if (delta > part.count / 2) delta -= part.count;
      _following.add(part);
      controller
          .animateToItem(current + delta,
              duration: Motion.slow, curve: Motion.ease)
          .whenComplete(() {
        _following.remove(part);
        // 도중에 손으로 붙잡으면 거기서 멈춥니다. 그러면 멈춘 곳이 고른 시각입니다.
        if (mounted) _report();
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed(WheelPart part) {
    if (_following.contains(part)) return;
    HapticFeedback.selectionClick();
    _report();
  }

  /// 바퀴들이 가리키는 시각이 달라졌으면 알립니다.
  void _report() {
    var time = _time;
    for (final part in widget.parts) {
      if (_following.contains(part)) continue;
      final points = _controllers[part]!.selectedItem % part.count;
      time += (points - part.of(time)) * part.seconds;
    }
    if (time == _time) return;
    _time = time;
    widget.onChanged(time);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SizedBox(
      height: _extent * 3,
      child: Stack(
        children: [
          Center(
            child: Container(
              height: _extent + 4,
              decoration: ShapeDecoration(
                color: colors.fill,
                shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          ShaderMask(
            shaderCallback: (rect) => const RampGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00000000),
                Color(0xFF000000),
                Color(0xFF000000),
                Color(0x00000000),
              ],
              stops: [0, .34, .66, 1],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final part in widget.parts) _wheel(part, colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wheel(WheelPart part, AppColors colors) => Semantics(
        label: part.label,
        value: '${part.of(_time)}${part.label}',
        increasedValue: '${(part.of(_time) + 1) % part.count}${part.label}',
        decreasedValue: '${(part.of(_time) - 1) % part.count}${part.label}',
        onIncrease: () => _step(part, 1),
        onDecrease: () => _step(part, -1),
        child: ExcludeSemantics(
          child: Row(
            children: [
              SizedBox(
                width: 62,
                child: ListWheelScrollView.useDelegate(
                  controller: _controllers[part],
                  itemExtent: _extent,
                  physics: const FixedExtentScrollPhysics(),
                  diameterRatio: 2.2,
                  onSelectedItemChanged: (_) => _changed(part),
                  childDelegate: ListWheelChildLoopingListDelegate(
                    children: [
                      for (var i = 0; i < part.count; i++)
                        Center(
                          child: Text(
                            two(i),
                            textScaler: TextScaler.noScaling,
                            style: AppText.digits(27,
                                weight: 620, width: 100, color: colors.text),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                part.label,
                style: AppText.label.copyWith(color: colors.textDim),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      );

  void _step(WheelPart part, int by) {
    final controller = _controllers[part]!;
    controller.animateToItem(controller.selectedItem + by,
        duration: Motion.quick, curve: Motion.ease);
  }
}
