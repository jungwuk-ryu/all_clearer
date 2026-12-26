import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../design/tokens.dart';
import '../widgets/pressable.dart';

/// 오늘부터 죽 이어지는 날짜 띠. 달력을 열지 않고 밀어서 고릅니다.
class DateStrip extends StatefulWidget {
  const DateStrip({
    super.key,
    required this.today,
    required this.selected,
    required this.onChanged,
  });

  /// 오늘 자정(한국 시간)이 가리키는 순간.
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onChanged;

  @override
  State<DateStrip> createState() => _DateStripState();
}

class _DateStripState extends State<DateStrip> {
  static const _extent = 58.0;

  int get _index => math.max(0, daysBetween(widget.today, widget.selected));

  late final ScrollController _controller =
      ScrollController(initialScrollOffset: _offset(_index));

  double _offset(int index) => math.max(0, (index - 1) * _extent);

  @override
  void didUpdateWidget(DateStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (daysBetween(oldWidget.selected, widget.selected) == 0) return;
    if (!_controller.hasClients) return;
    final at = _index * _extent;
    final view = _controller.position;
    final visible = at >= view.pixels &&
        at + _extent <= view.pixels + view.viewportDimension;
    if (visible) return;
    _controller.animateTo(_offset(_index),
        duration: Motion.slow, curve: Motion.ease);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    return SizedBox(
      height: 74 * scale,
      child: ListView.builder(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemExtent: _extent,
        itemCount: math.max(120, _index + 30),
        itemBuilder: (context, i) => _day(context, i),
      ),
    );
  }

  Widget _day(BuildContext context, int i) {
    final colors = AppColors.of(context);
    final date = widget.today.add(Duration(days: i));
    final t = date.inKst;
    final selected = i == _index;
    final weekend = t.weekday == DateTime.sunday;
    final top = switch (i) {
      0 => '오늘',
      1 => '내일',
      _ when t.day == 1 => '${t.month}월',
      _ => weekdayNames[t.weekday - 1],
    };
    final ink = selected ? colors.background : colors.text;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Pressable(
        haptic: true,
        selected: selected,
        label: dateLabel(date, now: widget.today),
        onTap: () => widget.onChanged(date),
        child: AnimatedContainer(
          duration: Motion.quick,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: selected ? colors.text : colors.fill,
            shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                top,
                style: AppText.tiny.copyWith(
                  color: selected
                      ? ink.withValues(alpha: .7)
                      : weekend
                          ? colors.danger
                          : colors.textDim,
                ),
              ),
              const SizedBox(height: 3),
              Text('${t.day}',
                  style: AppText.digits(20,
                      weight: 640, width: 96, color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}
