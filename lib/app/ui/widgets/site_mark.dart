import 'package:flutter/widgets.dart';

import '../../core/time/time_source.dart';
import '../../data/sites.dart';
import '../design/app_icons.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';

IconData categoryIcon(TicketCategory category, {bool fill = false}) =>
    switch (category) {
      TicketCategory.show => fill ? AppIcons.musicFill : AppIcons.music,
      TicketCategory.sports => fill ? AppIcons.baseballFill : AppIcons.baseball,
      TicketCategory.school => fill ? AppIcons.schoolFill : AppIcons.school,
      TicketCategory.booking =>
        fill ? AppIcons.calendarCheckFill : AppIcons.calendarCheck,
      TicketCategory.shopping => fill ? AppIcons.bagFill : AppIcons.bag,
      TicketCategory.etc => fill ? AppIcons.ticketFill : AppIcons.ticket,
    };

/// 예매처를 나타내는 작은 이름표. 로고 대신 첫 글자와 색을 씁니다.
class SiteMark extends StatelessWidget {
  const SiteMark(this.source, {super.key, this.size = 40});

  final TimeSource source;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final source = this.source;
    final site = source is SiteSource ? siteForHost(source.host) : null;
    final color = site == null ? colors.textDim : Color(site.color);
    final Widget glyph = switch (source) {
      _ when site != null => Text(
          site.initial,
          textScaler: TextScaler.noScaling,
          style: AppText.heading.copyWith(
            fontSize: size * .46,
            height: 1,
            fontVariations: const [FontVariation.weight(800)],
            color: const Color(0xFFFFFFFF),
          ),
        ),
      StandardSource() => Icon(AppIcons.globe,
          size: size * .52, color: const Color(0xFFFFFFFF)),
      DeviceSource() => Icon(AppIcons.device,
          size: size * .52, color: const Color(0xFFFFFFFF)),
      SiteSource() => Icon(AppIcons.link,
          size: size * .5, color: const Color(0xFFFFFFFF)),
    };
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(size * .36)),
          gradient: RampGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(color, const Color(0xFFFFFFFF), .16)!,
              Color.lerp(color, const Color(0xFF000000), .06)!,
            ],
          ),
        ),
        child: glyph,
      ),
    );
  }
}
