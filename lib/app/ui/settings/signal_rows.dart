import 'package:flutter/widgets.dart';

import '../../core/cue/cue_plan.dart';
import '../../data/settings.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/prose.dart';

/// 신호 설정. 라이브 화면과 설정 화면이 함께 씁니다.
class SignalRows extends StatelessWidget {
  const SignalRows({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: services.store,
        builder: (context, _) {
          final settings = services.store.settings;
          void set(Settings next) => services.store.settings = next;
          Widget flag(String title, String subtitle, bool value,
                  Settings Function(bool) next) =>
              ListRow(
                title: title,
                subtitle: subtitle,
                trailing: AppSwitch(
                    label: title,
                    value: value,
                    onChanged: (v) => set(next(v))),
              );
          return RowGroup(
            children: [
              flag('소리', '마지막 10초의 박자를 소리로 알려요', settings.sound,
                  (v) => settings.copyWith(sound: v)),
              ListRow(
                title: '소리 종류',
                subtitle: settings.soundTheme.label,
                showCaret: true,
                onTap: () => showAppSheet<void>(context,
                    builder: (_) => SoundSheet(services: services)),
              ),
              if (services.cues.haptics.isAvailable)
                flag('진동', '무음이어도 손끝으로 박자를 느껴요', settings.haptics,
                    (v) => settings.copyWith(haptics: v)),
              flag('음성 안내', '1분, 30초 전에 말로 알려요', settings.voice,
                  (v) => settings.copyWith(voice: v)),
              flag('화면 번쩍임', '열리는 순간 화면이 환해져요', settings.flash,
                  (v) => settings.copyWith(flash: v)),
            ],
          );
        },
      );
}

/// 소리 고르기. 누르면 바로 들려줍니다.
class SoundSheet extends StatefulWidget {
  const SoundSheet({super.key, required this.services});

  final AppServices services;

  @override
  State<SoundSheet> createState() => _SoundSheetState();
}

class _SoundSheetState extends State<SoundSheet> {
  Future<void> _pick(SoundTheme theme) async {
    final store = widget.services.store;
    store.settings = store.settings.copyWith(soundTheme: theme);
    final cues = widget.services.cues;
    final turn = ++_turn;
    if (await cues.openSound(this, theme) && turn == _turn) {
      cues.sound.play(CueKind.beat);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (turn == _turn) cues.sound.play(CueKind.go);
    }
    // 그사이에 다른 소리를 골랐으면 그쪽이 마저 쓰고 닫습니다.
    if (turn == _turn) cues.closeSound(this);
  }

  /// 몇 번째로 고른 소리인지. 시트를 닫으면 하던 것도 그만둡니다.
  int _turn = 0;

  @override
  void dispose() {
    _turn++;
    widget.services.cues.closeSound(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.services.store,
        builder: (context, _) {
          final colors = AppColors.of(context);
          final current = widget.services.store.settings.soundTheme;
          return SheetScaffold(
            title: '소리 종류',
            children: [
              RowGroup(
                children: [
                  for (final theme in SoundTheme.values)
                    ListRow(
                      title: theme.label,
                      subtitle: theme.hint,
                      trailing: Icon(
                        theme == current ? AppIcons.check : AppIcons.play,
                        size: 20,
                        color: theme == current
                            ? colors.accent
                            : colors.textFaint,
                      ),
                      onTap: () => _pick(theme),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Prose(
                '블루투스 이어폰은 소리가 0.1~0.3초 늦게 들려요. '
                '기기가 알려주는 만큼은 자동으로 당겨 드리지만, 실전에서는 '
                '스피커나 유선 이어폰이 가장 정확해요.',
                style: AppText.caption.copyWith(color: colors.textDim),
              ),
            ],
          );
        },
      );
}
