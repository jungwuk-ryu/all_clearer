import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';

enum WheelPart {
  hour(24, '시'),
  minute(60, '분'),
  second(60, '초');

  const WheelPart(this.count, this.label);

  final int count;
  final String label;
}

/// 시·분·초를 굴려서 고르는 바퀴.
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

  /// 밖에서 값을 바꿔 바퀴를 돌리는 동안에는 되알리지 않습니다.
  bool _following = false;

  late final Map<WheelPart, FixedExtentScrollController> _controllers = {
    for (final part in WheelPart.values)
      part: FixedExtentScrollController(initialItem: _read(part)),
  };

  int _read(WheelPart part) => switch (part) {
        WheelPart.hour => widget.seconds ~/ 3600,
        WheelPart.minute => widget.seconds % 3600 ~/ 60,
        WheelPart.second => widget.seconds % 60,
      };

  @override
  void didUpdateWidget(TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seconds == widget.seconds) return;
    for (final part in widget.parts) {
      final controller = _controllers[part]!;
      if (!controller.hasClients) continue;
      final current = controller.selectedItem;
      final target = _read(part);
      if (current % part.count == target) continue;
      // 가까운 방향으로 굴립니다.
      var delta = (target - current) % part.count;
      if (delta > part.count / 2) delta -= part.count;
      _following = true;
      controller
          .animateToItem(current + delta,
              duration: Motion.slow, curve: Motion.ease)
          .whenComplete(() => _following = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed(WheelPart part, int index) {
    if (_following) return;
    HapticFeedback.selectionClick();
    final value = index % part.count;
    final h = part == WheelPart.hour ? value : widget.seconds ~/ 3600;
    final m = part == WheelPart.minute ? value : widget.seconds % 3600 ~/ 60;
    final s = part == WheelPart.second ? value : widget.seconds % 60;
    widget.onChanged(h * 3600 + m * 60 + s);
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
        value: '${_read(part)}${part.label}',
        increasedValue: '${(_read(part) + 1) % part.count}${part.label}',
        decreasedValue: '${(_read(part) - 1) % part.count}${part.label}',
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
                  onSelectedItemChanged: (i) => _changed(part, i),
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
