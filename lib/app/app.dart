import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:foldable/foldable.dart';
import 'package:material_ui/material_ui.dart';

import 'core/time/time_source.dart';
import 'data/settings.dart';
import 'data/ticket.dart';
import 'services/ad_service.dart';
import 'services/services.dart';
import 'ui/design/glass.dart';
import 'ui/design/tokens.dart';
import 'ui/onboarding/onboarding_screen.dart';
import 'ui/shell.dart';

class AllClearApp extends StatefulWidget {
  const AllClearApp({super.key, required this.services});

  final AppServices services;

  @override
  State<AllClearApp> createState() => _AllClearAppState();
}

class _AllClearAppState extends State<AllClearApp> {
  AppServices get _services => widget.services;

  late Settings _settings = _services.store.settings;
  late List<Ticket> _tickets = _services.store.tickets;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _services.store.addListener(_changed);
    _lifecycle = AppLifecycleListener(onResume: _measureStandard);
    // 첫 화면이 뜬 다음에 나머지를 시작합니다.
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  @override
  void dispose() {
    _services.store.removeListener(_changed);
    _lifecycle.dispose();
    super.dispose();
  }

  void _changed() {
    final store = _services.store;
    if (!identical(_tickets, store.tickets)) {
      _tickets = store.tickets;
      _services.reminders.sync(_tickets);
    }
    final next = store.settings;
    if (next.theme != _settings.theme ||
        next.reduceGlass != _settings.reduceGlass ||
        next.onboarded != _settings.onboarded) {
      setState(() => _settings = next);
    }
  }

  void _measureStandard() =>
      unawaited(_services.clocks.sync(const StandardSource()));

  Future<void> _boot() async {
    final store = _services.store;
    final firstLaunch = !store.settings.onboarded;
    final sentText = _services.inbox.text.value != null;
    _measureStandard();
    unawaited(_services.telemetry.start());
    await _services.reminders.start();
    _services.reminders.sync(store.tickets);
    // 알림을 눌렀거나 다른 앱에서 글을 보내 들어온 사람은 하려던 일이 있습니다.
    final fromElsewhere =
        sentText || _services.reminders.launchedFromReminder;
    bool adAllowed() => AdService.canShow(
          tickets: store.tickets,
          nowUs: _services.nowUs(),
          firstLaunch: firstLaunch,
          fromElsewhere: fromElsewhere,
          busy: _services.spotlight.isBusy,
        );
    if (adAllowed()) {
      await _services.ads.showAppOpen(stillOk: adAllowed);
    }
  }

  ThemeData _theme(AppColors colors) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.accent,
      brightness: colors.brightness,
    );
    return ThemeData(
      brightness: colors.brightness,
      fontFamily: 'AllClearSans',
      colorScheme: scheme.copyWith(
        primary: colors.accent,
        surface: colors.background,
        onSurface: colors.text,
      ),
      scaffoldBackgroundColor: colors.background,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionColor: colors.accent.withValues(alpha: .28),
        selectionHandleColor: colors.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppScope(
        services: _services,
        child: MaterialApp(
          title: '올클러',
          debugShowCheckedModeBanner: false,
          theme: _theme(AppColors.light),
          darkTheme: _theme(AppColors.dark),
          themeMode: switch (_settings.theme) {
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.dark => ThemeMode.dark,
          },
          locale: const Locale('ko', 'KR'),
          supportedLocales: const [Locale('ko', 'KR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          scrollBehavior: const _AppScroll(),
          builder: (context, child) => FoldableProvider(
            // 반쯤 접으면 시트와 팝업도 한쪽 면에 모읍니다. 안드로이드는 Flutter가
            // 접힌 자리를 직접 알려주므로 iPhone Duo에서만 이어 줍니다.
            bridgeMode: defaultTargetPlatform == TargetPlatform.iOS
                ? DisplayFeatureBridgeMode.full
                : DisplayFeatureBridgeMode.none,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.5,
              child: GlassPolicy(
                reduced: _settings.reduceGlass,
                child: _Colors(
                  dark: Theme.of(context).brightness == Brightness.dark,
                  child: child!,
                ),
              ),
            ),
          ),
          home: AnimatedSwitcher(
            duration: Motion.slow,
            child: _settings.onboarded
                ? const Shell()
                : OnboardingScreen(onDone: _onboarded),
          ),
        ),
      );

  void _onboarded() {
    final store = _services.store;
    store.settings = store.settings.copyWith(onboarded: true);
  }
}

/// 테마에 맞는 색과 기본 글자를 내려보냅니다.
class _Colors extends StatelessWidget {
  const _Colors({required this.dark, required this.child});

  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = dark ? AppColors.dark : AppColors.light;
    return AppColorsScope(
      colors: colors,
      // 글 입력 칸은 위쪽 어딘가에 Material이 있어야 합니다.
      child: Material(
        type: MaterialType.transparency,
        textStyle: AppText.body.copyWith(
            color: colors.text, decoration: TextDecoration.none),
        child: child,
      ),
    );
  }
}

/// 마우스와 트랙패드로도 끌어서 넘길 수 있게 합니다.
class _AppScroll extends MaterialScrollBehavior {
  const _AppScroll();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
