enum ThemeChoice {
  system('시스템'),
  light('밝게'),
  dark('어둡게');

  const ThemeChoice(this.label);

  final String label;
}

enum SoundTheme {
  wood('우드블록', '또렷하고 부드러운 나무 소리'),
  digital('디지털', '멀리서도 들리는 전자음'),
  bell('벨', '맑게 울리는 종소리');

  const SoundTheme(this.label, this.hint);

  final String label;
  final String hint;
}

/// 라이브 화면에서 크게 보여줄 값.
enum Readout { remaining, clock }

class Settings {
  const Settings({
    this.theme = ThemeChoice.system,
    this.sound = true,
    this.soundTheme = SoundTheme.wood,
    this.haptics = true,
    this.voice = true,
    this.flash = true,
    this.golden = true,
    this.readout = Readout.remaining,
    this.reminders = const {10},
    this.reduceGlass = false,
    this.autoPip = true,
    this.rehearseCaptcha = false,
    this.onboarded = false,
    this.exactAsked = false,
  });

  final ThemeChoice theme;
  final bool sound;
  final SoundTheme soundTheme;
  final bool haptics;

  /// 1분·30초·10초 전 음성 안내.
  final bool voice;

  /// 오픈 순간 화면 번쩍임.
  final bool flash;

  /// 골든 타이밍 자동 보정.
  final bool golden;
  final Readout readout;

  /// 새 티켓의 기본 알림(분).
  final Set<int> reminders;
  final bool reduceGlass;

  /// 라이브 중 앱을 벗어나면 자동으로 PiP를 띄울지.
  final bool autoPip;

  /// 리허설에 보안문자를 끼워 넣을지.
  final bool rehearseCaptcha;
  final bool onboarded;

  /// 제시간에 알리게 해 달라고 이미 부탁했는지. 거절한 사람에게 되묻지 않습니다.
  final bool exactAsked;

  Settings copyWith({
    ThemeChoice? theme,
    bool? sound,
    SoundTheme? soundTheme,
    bool? haptics,
    bool? voice,
    bool? flash,
    bool? golden,
    Readout? readout,
    Set<int>? reminders,
    bool? reduceGlass,
    bool? autoPip,
    bool? rehearseCaptcha,
    bool? onboarded,
    bool? exactAsked,
  }) =>
      Settings(
        theme: theme ?? this.theme,
        sound: sound ?? this.sound,
        soundTheme: soundTheme ?? this.soundTheme,
        haptics: haptics ?? this.haptics,
        voice: voice ?? this.voice,
        flash: flash ?? this.flash,
        golden: golden ?? this.golden,
        readout: readout ?? this.readout,
        reminders: reminders ?? this.reminders,
        reduceGlass: reduceGlass ?? this.reduceGlass,
        autoPip: autoPip ?? this.autoPip,
        rehearseCaptcha: rehearseCaptcha ?? this.rehearseCaptcha,
        onboarded: onboarded ?? this.onboarded,
        exactAsked: exactAsked ?? this.exactAsked,
      );

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'sound': sound,
        'soundTheme': soundTheme.name,
        'haptics': haptics,
        'voice': voice,
        'flash': flash,
        'golden': golden,
        'readout': readout.name,
        'reminders': reminders.toList(),
        'reduceGlass': reduceGlass,
        'autoPip': autoPip,
        'rehearseCaptcha': rehearseCaptcha,
        'onboarded': onboarded,
        'exactAsked': exactAsked,
      };

  static Settings fromJson(Object? json) {
    const d = Settings();
    if (json is! Map<String, dynamic>) return d;
    bool flag(String key, bool fallback) => json[key] as bool? ?? fallback;
    return Settings(
      theme: ThemeChoice.values.asNameMap()[json['theme']] ?? d.theme,
      sound: flag('sound', d.sound),
      soundTheme:
          SoundTheme.values.asNameMap()[json['soundTheme']] ?? d.soundTheme,
      haptics: flag('haptics', d.haptics),
      voice: flag('voice', d.voice),
      flash: flag('flash', d.flash),
      golden: flag('golden', d.golden),
      readout: Readout.values.asNameMap()[json['readout']] ?? d.readout,
      reminders: {
        for (final m in json['reminders'] as List? ?? d.reminders.toList())
          (m as num).toInt(),
      },
      reduceGlass: flag('reduceGlass', d.reduceGlass),
      autoPip: flag('autoPip', d.autoPip),
      rehearseCaptcha: flag('rehearseCaptcha', d.rehearseCaptcha),
      onboarded: flag('onboarded', d.onboarded),
      exactAsked: flag('exactAsked', d.exactAsked),
    );
  }
}
