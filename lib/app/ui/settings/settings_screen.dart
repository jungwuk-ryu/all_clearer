import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/time/sync_types.dart';
import '../../core/time/time_source.dart';
import '../../data/settings.dart';
import '../../services/reminders.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../editor/ticket_editor.dart';
import '../format.dart';
import '../live/options_sheet.dart';
import '../live/sync_sheet.dart';
import '../page_frame.dart';
import '../practice/timing_screen.dart';
import '../routes.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import 'connection_screen.dart';
import 'signal_rows.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true)
          .push(SceneRoute<void>(builder: (_) => const SettingsScreen()));

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final colors = AppColors.of(context);
        final settings = store.settings;
        final profile = store.tapProfile;
        void set(Settings next) => store.settings = next;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: colors.isDark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: ColoredBox(
            color: colors.background,
            child: PageFrame(
              title: '설정',
              maxWidth: 620,
              trailing: PlainIconButton(AppIcons.close,
                  label: '닫기', onTap: () => Navigator.maybePop(context)),
              children: [
                const SectionTitle('신호'),
                SignalRows(services: services),
                const SizedBox(height: 26),
                const SectionTitle('골든 타이밍'),
                RowGroup(
                  children: [
                    ListRow(
                      title: '자동으로 계산하기',
                      subtitle: '네트워크와 손끝에 맞춰 신호를 옮겨요',
                      trailing: AppSwitch(
                        label: '골든 타이밍 자동 계산',
                        value: settings.golden,
                        onChanged: (v) => set(settings.copyWith(golden: v)),
                      ),
                    ),
                    ListRow(
                      title: '내 손끝',
                      subtitle: profile == null
                          ? '아직 재지 않았어요'
                          : '신호보다 ${durationText(profile.upBiasUs)} '
                              '${profile.upBiasUs < 0 ? '먼저' : '뒤에'} · '
                              '흔들림 ±${durationText(profile.sigmaUs)}',
                      showCaret: true,
                      onTap: () => TimingScreen.open(context),
                    ),
                    if (profile != null)
                      ListRow(
                        title: '손끝 기록 지우기',
                        titleColor: colors.danger,
                        onTap: () async {
                          final yes = await confirm(
                            context,
                            title: '손끝 기록을 지울까요?',
                            message: '다시 재기 전까지 신호는 오픈 시각에 맞춰 울려요.',
                            action: '지우기',
                          );
                          if (yes) store.resetTapProfile();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 26),
                const SectionTitle('시계와 연결'),
                RowGroup(
                  children: [
                    ListRow(
                      title: '연결 점검',
                      subtitle: '와이파이와 셀룰러 중 어느 쪽이 빠른지 재요',
                      showCaret: true,
                      onTap: () => ConnectionScreen.open(context),
                    ),
                    _StandardRow(services: services),
                  ],
                ),
                const SizedBox(height: 26),
                const SectionTitle('화면'),
                Segmented<ThemeChoice>(
                  value: settings.theme,
                  items: {for (final t in ThemeChoice.values) t: t.label},
                  onChanged: (v) => set(settings.copyWith(theme: v)),
                ),
                const SizedBox(height: 12),
                RowGroup(
                  children: [
                    ListRow(
                      title: '투명 효과 줄이기',
                      subtitle: '유리 대신 단색으로 그려요. 배터리도 조금 아껴요',
                      trailing: AppSwitch(
                        label: '투명 효과 줄이기',
                        value: settings.reduceGlass,
                        onChanged: (v) =>
                            set(settings.copyWith(reduceGlass: v)),
                      ),
                    ),
                  ],
                ),
                if (services.pip.isSupported && !kIsWeb) ...[
                  const SizedBox(height: 26),
                  const SectionTitle('작은 창'),
                  AutoPipRow(
                    settings: settings,
                    onChanged: (v) => set(settings.copyWith(autoPip: v)),
                  ),
                ],
                if (Reminders.isSupported) ...[
                  const SizedBox(height: 26),
                  const SectionTitle('알림'),
                  RowGroup(
                    children: [
                      ListRow(
                        title: '새 티켓의 기본 알림',
                        subtitle: settings.reminders.isEmpty
                            ? '받지 않음'
                            : ([...settings.reminders]
                                  ..sort((a, b) => b.compareTo(a)))
                                .map((m) => '${reminderLabel(m)} 전')
                                .join(', '),
                        showCaret: true,
                        onTap: () => showAppSheet<void>(
                          context,
                          builder: (_) => ReminderSheet(
                            value: settings.reminders,
                            onChanged: (v) => store.settings =
                                store.settings.copyWith(reminders: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 26),
                const SectionTitle('정보'),
                RowGroup(
                  children: [
                    ListRow(
                      title: '소스 코드',
                      subtitle: 'github.com/jungwuk-ryu/all_clearer',
                      showCaret: true,
                      onTap: () => launchUrl(
                        Uri.parse('https://github.com/jungwuk-ryu/all_clearer'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    ListRow(
                      title: '오픈소스 라이선스',
                      showCaret: true,
                      onTap: () => _licenses(context, colors),
                    ),
                    const _VersionRow(),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _licenses(BuildContext context, AppColors colors) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final info = await PackageInfo.fromPlatform();
    await navigator.push(MaterialPageRoute<void>(
      builder: (_) => LicensePage(
          applicationName: '올클러', applicationVersion: info.version),
    ));
  }
}

class _StandardRow extends StatelessWidget {
  const _StandardRow({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    const source = StandardSource();
    final state = services.clocks.stateOf(source);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final result = state.result;
        final ok = result?.verdict == ClockVerdict.standardOnly;
        return ListRow(
          title: '한국 표준시',
          subtitle: state.isMeasuring
              ? '맞추는 중…'
              : ok
                  ? '오차 ${errorText(result!.clock.errorAt(services.clock.nowUs()))}'
                  : '눌러서 맞춰 보세요',
          showCaret: true,
          onTap: () {
            if (!ok) unawaited(state.sync());
            showAppSheet<void>(context,
                builder: (_) =>
                    SyncSheet(services: services, source: source));
          },
        );
      },
    );
  }
}

class _VersionRow extends StatefulWidget {
  const _VersionRow();

  @override
  State<_VersionRow> createState() => _VersionRowState();
}

class _VersionRowState extends State<_VersionRow> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) => ListRow(
        title: '버전',
        trailing: Text(_version,
            style: AppText.digits(15,
                weight: 540,
                width: 94,
                color: AppColors.of(context).textDim)),
      );
}
