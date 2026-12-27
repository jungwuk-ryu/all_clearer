import 'kst.dart';

/// 언제 열리는가.
sealed class Opening {
  const Opening();

  /// [fromUs] 이후(그 순간 포함) 처음 열리는 시각(epoch µs). 더 없으면 null.
  int? nextUs(int fromUs);

  bool get repeats;

  /// 열린 뒤에도 이만큼은 그 오픈을 지나간 것으로 치지 않습니다.
  int get graceUs;

  /// [nowUs]에 화면이 이야기할 오픈. 막 열린 것도 들어갑니다.
  int? currentUs(int nowUs) => nextUs(nowUs - graceUs);

  /// 미리 알릴 만한 오픈인지. 매시나 매분 열리는 시계까지 알리면 온종일 울립니다.
  bool get remindable;

  Map<String, dynamic> toJson();

  static Opening? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final unit = RepeatUnit.values.asNameMap()[json['every']];
    if (unit != null) {
      return RepeatOpening(unit, (json['second'] as num?)?.toInt() ?? 0);
    }
    final at = json['at'];
    return at is num ? OnceOpening(at.toInt()) : null;
  }
}

/// 정해진 날짜와 시각에 한 번.
class OnceOpening extends Opening {
  const OnceOpening(this.atUs);

  OnceOpening.at(DateTime instant) : atUs = instant.microsecondsSinceEpoch;

  final int atUs;

  @override
  int? nextUs(int fromUs) => atUs >= fromUs ? atUs : null;

  @override
  bool get repeats => false;

  /// 10분 동안은 아직 표를 잡는 중입니다.
  @override
  int get graceUs => 600000000;

  @override
  bool get remindable => true;

  @override
  Map<String, dynamic> toJson() => {'at': atUs};

  @override
  bool operator ==(Object other) => other is OnceOpening && other.atUs == atUs;

  @override
  int get hashCode => atUs.hashCode;
}

enum RepeatUnit {
  minute(60, '매분'),
  hour(3600, '매시'),
  day(86400, '매일');

  const RepeatUnit(this.seconds, this.label);

  final int seconds;
  final String label;
}

/// 매분·매시·매일 되풀이되는 시각.
class RepeatOpening extends Opening {
  const RepeatOpening(this.unit, [this.second = 0]);

  /// 매시 정각. 설정 없이 바로 시작할 때의 기본값입니다.
  static const onTheHour = RepeatOpening(RepeatUnit.hour);

  final RepeatUnit unit;

  /// 주기가 시작된 뒤 몇 초째인지. 매일이면 한국 시간 자정부터 셉니다.
  final int second;

  @override
  int? nextUs(int fromUs) {
    final period = unit.seconds * 1000000;
    final phase =
        (second - (unit == RepeatUnit.day ? kstOffset.inSeconds : 0)) * 1000000;
    return ((fromUs - phase) / period).ceil() * period + phase;
  }

  @override
  bool get repeats => true;

  /// "GO"를 볼 만큼만 머물다가 다음 차례로 넘어갑니다.
  @override
  int get graceUs => 7000000;

  @override
  bool get remindable => unit == RepeatUnit.day;

  /// `매시 정각`, `매시 30분`, `매분 0초`, `매일 10:00`.
  String get label {
    switch (unit) {
      case RepeatUnit.minute:
        return '매분 $second초';
      case RepeatUnit.hour:
        if (second == 0) return '매시 정각';
        final m = second ~/ 60;
        final s = second % 60;
        return '매시 $m분${s == 0 ? '' : ' $s초'}';
      case RepeatUnit.day:
        final h = second ~/ 3600;
        final m = second % 3600 ~/ 60;
        final s = second % 60;
        return '매일 ${two(h)}:${two(m)}${s == 0 ? '' : ':${two(s)}'}';
    }
  }

  @override
  Map<String, dynamic> toJson() => {'every': unit.name, 'second': second};

  @override
  bool operator ==(Object other) =>
      other is RepeatOpening && other.unit == unit && other.second == second;

  @override
  int get hashCode => Object.hash(unit, second);
}
