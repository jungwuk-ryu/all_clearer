import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';

/// 연습 화면의 공통 뼈대: 어두운 바탕, 닫기, 제목, 진행 점.
class DrillScaffold extends StatelessWidget {
  const DrillScaffold({
    super.key,
    required this.title,
    required this.child,
    this.steps = 0,
    this.step = 0,
    this.background,
    this.trailing,
  });

  final String title;
  final Widget child;

  /// 모두 몇 판인지. 0이면 점을 그리지 않습니다.
  final int steps;

  /// 끝낸 판 수.
  final int step;
  final Widget? background;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => AppColorsScope(
        colors: AppColors.dark,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: ColoredBox(
            color: Beam.ink,
            child: Stack(
              children: [
                if (background != null) Positioned.fill(child: background!),
                Positioned.fill(
                  child: SafeArea(
                    minimum: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: Row(
                            children: [
                              GlassIconButton(AppIcons.close,
                                  label: '연습 끝내기',
                                  onTap: () =>
                                      Navigator.of(context).maybePop()),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.heading.copyWith(
                                          color: AppColors.dark.text)),
                                ),
                              ),
                              if (steps > 0) StepDots(steps: steps, step: step),
                              ?trailing,
                            ],
                          ),
                        ),
                        Expanded(child: child),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.steps, required this.step});

  final int steps;
  final int step;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$steps번 중 $step번 끝',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            for (var i = 0; i < steps; i++)
              AnimatedContainer(
                duration: Motion.normal,
                curve: Motion.ease,
                width: i == step ? 16 : 6,
                height: 6,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: i < step
                      ? const Color(0xFFFFFFFF)
                      : i == step
                          ? Beam.colors[0]
                          : const Color(0x33FFFFFF),
                ),
              ),
          ],
        ),
      );
}

/// 연습 결과: 큰 숫자 하나, 한마디, 버튼 둘.
class DrillResult extends StatelessWidget {
  const DrillResult({
    super.key,
    required this.value,
    required this.caption,
    required this.headline,
    required this.detail,
    required this.onAgain,
    this.extra,
    this.doneLabel = '완료',
  });

  final String value;
  final String caption;
  final String headline;
  final String detail;
  final VoidCallback onAgain;
  final Widget? extra;
  final String doneLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(caption,
                      style: AppText.label.copyWith(color: colors.textDim)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: AppText.digits(76,
                          weight: 780, width: 116, color: colors.text),
                    ),
                  ),
                  if (extra != null) ...[const SizedBox(height: 12), extra!],
                  const SizedBox(height: 20),
                  Text(headline,
                      textAlign: TextAlign.center,
                      style: AppText.title.copyWith(color: colors.text)),
                  const SizedBox(height: 6),
                  Text(detail,
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: colors.textDim)),
                  const SizedBox(height: 30),
                  AppButton(doneLabel,
                      kind: ButtonKind.bright,
                      onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(height: 10),
                  AppButton('한 번 더',
                      kind: ButtonKind.neutral,
                      icon: AppIcons.repeat,
                      onTap: onAgain),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 연습 시작 전의 설명.
class DrillIntro extends StatelessWidget {
  const DrillIntro({
    super.key,
    required this.art,
    required this.headline,
    required this.detail,
    required this.onStart,
    this.startLabel = '시작하기',
  });

  final Widget art;
  final String headline;
  final String detail;
  final VoidCallback onStart;
  final String startLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  art,
                  const SizedBox(height: 30),
                  Text(headline,
                      textAlign: TextAlign.center,
                      style: AppText.display.copyWith(color: colors.text)),
                  const SizedBox(height: 8),
                  Text(detail,
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: colors.textDim)),
                  const SizedBox(height: 32),
                  AppButton(startLabel,
                      kind: ButtonKind.bright, onTap: onStart),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
