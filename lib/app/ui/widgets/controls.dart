import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/tokens.dart';
import 'pressable.dart';

class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      toggled: value,
      label: label,
      onTap: () => onChanged(!value),
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: AnimatedContainer(
            duration: Motion.normal,
            curve: Motion.ease,
            width: 52,
            height: 32,
            padding: const EdgeInsets.all(3),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: value ? colors.accent : colors.textFaint.withValues(alpha: .35),
            ),
            child: AnimatedAlign(
              duration: Motion.normal,
              curve: Motion.ease,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: const DecoratedBox(
                decoration: ShapeDecoration(
                  shape: StadiumBorder(),
                  color: Color(0xFFFFFFFF),
                  shadows: [
                    BoxShadow(
                        color: Color(0x29000000),
                        blurRadius: 5,
                        offset: Offset(0, 2)),
                  ],
                ),
                child: SizedBox(width: 28, height: 26),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 여러 개 중 하나를 고르는 막대.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final keys = items.keys.toList();
    final index = keys.indexOf(value);
    final x = keys.length < 2 ? 0.0 : index / (keys.length - 1) * 2 - 1;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
          shape: const StadiumBorder(), color: colors.fill),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: Motion.normal,
            curve: Motion.ease,
            alignment: Alignment(x, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / keys.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: colors.isDark
                      ? const Color(0x2EFFFFFF)
                      : const Color(0xFFFFFFFF),
                  shadows: const [
                    BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 6,
                        offset: Offset(0, 1)),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final key in keys)
                Expanded(
                  child: Pressable(
                    onTap: () => onChanged(key),
                    haptic: true,
                    selected: key == value,
                    label: items[key],
                    child: Center(
                      child: Text(
                        items[key]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.label.copyWith(
                            color:
                                key == value ? colors.text : colors.textDim),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 켜고 끄거나 고르는 알약.
class ChoicePill extends StatelessWidget {
  const ChoicePill(
    this.text, {
    super.key,
    required this.selected,
    required this.onTap,
    this.icon,
    this.digits = false,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// 시각처럼 숫자로만 된 글자.
  final bool digits;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = selected ? colors.background : colors.text;
    return Pressable(
      onTap: onTap,
      haptic: true,
      selected: selected,
      label: text,
      child: AnimatedContainer(
        duration: Motion.quick,
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: selected ? colors.text : colors.fill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: ink),
              const SizedBox(width: 6),
            ],
            Text(
              text,
              style: digits
                  ? AppText.digits(16.5, weight: 600, width: 94, color: ink)
                  : AppText.label.copyWith(color: ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// 눈금이 있는 가로 조절 막대. 가운데가 0입니다.
class CenterSlider extends StatelessWidget {
  const CenterSlider({
    super.key,
    required this.value,
    required this.max,
    required this.step,
    required this.onChanged,
    required this.label,
  });

  final int value;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;
  final String label;

  void _update(BuildContext context, double dx, double width) {
    final raw = ((dx / width).clamp(0.0, 1.0) * 2 - 1) * max;
    final next = (raw / step).round() * step;
    if (next == value) return;
    if (next == 0) HapticFeedback.selectionClick();
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      slider: true,
      label: label,
      value: '$value',
      increasedValue: '${(value + step).clamp(-max, max)}',
      decreasedValue: '${(value - step).clamp(-max, max)}',
      onIncrease: () => onChanged((value + step).clamp(-max, max)),
      onDecrease: () => onChanged((value - step).clamp(-max, max)),
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _update(context, d.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (d) =>
              _update(context, d.localPosition.dx, box.maxWidth),
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: CustomPaint(
              painter: _SliderPainter(
                fraction: value / max,
                track: colors.fill,
                active: colors.accent,
                tick: colors.textFaint,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({
    required this.fraction,
    required this.track,
    required this.active,
    required this.tick,
  });

  final double fraction;
  final Color track;
  final Color active;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const r = 13.0;
    final left = r, right = size.width - r;
    final mid = size.width / 2;
    final x = mid + fraction * (right - left) / 2;
    Paint bar(Color c) => Paint()
      ..color = c
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(left, y), Offset(right, y), bar(track))
      ..drawLine(Offset(mid, y), Offset(x, y), bar(active))
      ..drawLine(
          Offset(mid, y - 11),
          Offset(mid, y + 11),
          Paint()
            ..color = tick
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round)
      ..drawCircle(
          Offset(x, y + 1.5),
          r,
          Paint()
            ..color = const Color(0x33000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4))
      ..drawCircle(Offset(x, y), r, Paint()..color = const Color(0xFFFFFFFF))
      ..drawCircle(Offset(x, y), 4.5, Paint()..color = active);
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.fraction != fraction || old.track != track || old.active != active;
}
