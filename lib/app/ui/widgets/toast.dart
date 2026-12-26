import 'dart:async';

import 'package:flutter/widgets.dart';

import '../design/app_icons.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import 'prose.dart';

OverlayEntry? _current;

/// 잠깐 떴다가 사라지는 안내.
void showToast(
  BuildContext context,
  String text, {
  IconData icon = AppIcons.checkCircleFill,
  Duration duration = const Duration(milliseconds: 2400),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final colors = AppColors.of(context);
  _current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => AppColorsScope(
      colors: colors,
      child: _Toast(
        text: text,
        icon: icon,
        duration: duration,
        onDone: () {
          if (_current == entry) {
            _current = null;
            entry.remove();
          }
        },
      ),
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.text,
    required this.icon,
    required this.duration,
    required this.onDone,
  });

  final String text;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: Motion.normal)..forward();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () async {
      await _controller.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final t = CurvedAnimation(parent: _controller, curve: Motion.ease);
    return Positioned(
      left: 20,
      right: 20,
      top: MediaQuery.paddingOf(context).top + 10,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: t,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -.5), end: Offset.zero)
                .animate(t),
            child: Center(
              child: Semantics(
                liveRegion: true,
                child: Glass(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.icon, size: 18, color: colors.text),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Prose(widget.text,
                            style: AppText.label.copyWith(
                                color: colors.text,
                                decoration: TextDecoration.none)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
