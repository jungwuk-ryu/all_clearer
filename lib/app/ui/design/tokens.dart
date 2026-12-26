import 'package:flutter/widgets.dart';

import 'ramp.dart';

/// 색. 밝은 화면과 어두운 화면이 같은 이름을 씁니다.
@immutable
class AppColors {
  const AppColors({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.raised,
    required this.fill,
    required this.line,
    required this.text,
    required this.textDim,
    required this.textFaint,
    required this.accent,
    required this.ready,
    required this.warn,
    required this.danger,
    required this.glassTint,
    required this.frostTint,
    required this.glassLight,
  });

  final Brightness brightness;

  /// 화면 바탕.
  final Color background;

  /// 바탕 위에 놓인 면.
  final Color surface;

  /// 그 위로 한 번 더 떠오른 면(시트, 팝업).
  final Color raised;

  /// 누를 수 있는 옅은 면.
  final Color fill;
  final Color line;

  final Color text;
  final Color textDim;
  final Color textFaint;

  final Color accent;
  final Color ready;
  final Color warn;
  final Color danger;

  final Color glassTint;
  final Color frostTint;
  final double glassLight;

  bool get isDark => brightness == Brightness.dark;

  List<BoxShadow> get glassShadow => [
        BoxShadow(
          color: Color.fromRGBO(10, 14, 34, isDark ? .42 : .13),
          blurRadius: 28,
          offset: const Offset(0, 10),
        ),
      ];

  static const light = AppColors(
    brightness: Brightness.light,
    background: Color(0xFFF4F5F9),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    fill: Color(0x0F1B2340),
    line: Color(0x141B2340),
    text: Color(0xFF11131B),
    textDim: Color(0xFF596075),
    textFaint: Color(0xFF6B728B),
    accent: Color(0xFF4059E8),
    ready: Color(0xFF0A7F57),
    warn: Color(0xFF9C5D00),
    danger: Color(0xFFD42A46),
    glassTint: Color(0x59FFFFFF),
    frostTint: Color(0xADFFFFFF),
    glassLight: 1,
  );

  static const dark = AppColors(
    brightness: Brightness.dark,
    background: Color(0xFF0B0C12),
    surface: Color(0xFF15171F),
    raised: Color(0xFF1C1F2A),
    fill: Color(0x14FFFFFF),
    line: Color(0x14FFFFFF),
    text: Color(0xFFF4F5FA),
    textDim: Color(0xFFA6ABBE),
    textFaint: Color(0xFF878DA2),
    accent: Color(0xFF8096FF),
    ready: Color(0xFF3BE3A0),
    warn: Color(0xFFFFB547),
    danger: Color(0xFFFF5D73),
    glassTint: Color(0x38181B28),
    frostTint: Color(0x8C1A1D29),
    glassLight: .42,
  );

  static AppColors of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppColorsScope>()?.colors ??
      light;
}

/// 아래쪽 화면에 색을 내려보냅니다. 라이브 화면처럼 늘 어두운 곳은 한 번 더 감쌉니다.
class AppColorsScope extends InheritedWidget {
  const AppColorsScope({super.key, required this.colors, required super.child});

  final AppColors colors;

  @override
  bool updateShouldNotify(AppColorsScope oldWidget) =>
      colors != oldWidget.colors;
}

/// 브랜드의 빛줄기. 하늘빛에서 시작해 새벽빛으로 끝납니다.
abstract final class Beam {
  static const colors = [
    Color(0xFF22D3F5),
    Color(0xFF4F6BF0),
    Color(0xFF8B6CF2),
    Color(0xFFE6A3B3),
  ];

  static const horizontal = RampGradient(colors: colors);

  static const ink = Color(0xFF0B0C12);

  /// 검은 티켓의 종이. 어두운 화면의 바탕보다 조금 밝아 모양이 드러납니다.
  static const paper = Color(0xFF14161F);
}

/// 여백은 4의 배수만 씁니다.
abstract final class Gap {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// 화면 가장자리.
  static const page = 20.0;
}

abstract final class Corner {
  static const small = 12.0;
  static const medium = 18.0;
  static const large = 26.0;
  static const pill = 999.0;
}

abstract final class Motion {
  static const quick = Duration(milliseconds: 160);
  static const normal = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 520);

  static const ease = Cubic(.2, .8, .2, 1);
  static const spring = Cubic(.34, 1.4, .5, 1);
}

/// 글자.
abstract final class AppText {
  static TextStyle _sans(double size, double weight, double height,
          [double spacing = 0]) =>
      TextStyle(
        fontFamily: 'AllClearSans',
        fontSize: size,
        height: height,
        letterSpacing: spacing * size,
        fontWeight: FontWeight.values[(weight / 100).round().clamp(1, 9) - 1],
        fontVariations: [FontVariation.weight(weight)],
        leadingDistribution: TextLeadingDistribution.even,
      );

  static final display = _sans(30, 750, 1.24, -.024);
  static final title = _sans(22, 720, 1.3, -.02);
  static final heading = _sans(17, 680, 1.35, -.014);
  static final body = _sans(15.5, 480, 1.5, -.008);
  static final bodyStrong = _sans(15.5, 640, 1.45, -.01);
  static final label = _sans(14, 620, 1.35, -.006);
  static final caption = _sans(13, 500, 1.42, -.002);
  static final tiny = _sans(11.5, 600, 1.3, .004);

  /// 숫자. [width]는 25(좁게)~151(넓게)까지 이어집니다.
  static TextStyle digits(
    double size, {
    double weight = 560,
    double width = 88,
    double height = 1.1,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: 'AllClearDigits',
        fontFamilyFallback: const ['AllClearSans'],
        fontSize: size,
        height: height,
        color: color,
        letterSpacing: -.012 * size,
        fontWeight: FontWeight.values[(weight / 100).round().clamp(1, 9) - 1],
        fontVariations: [
          FontVariation('opsz', size.clamp(8, 144)),
          FontVariation('wdth', width),
          FontVariation.weight(weight),
        ],
        leadingDistribution: TextLeadingDistribution.even,
      );
}
