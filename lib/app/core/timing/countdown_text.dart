import 'kst.dart';

/// 남은 시간을 화면에 적는 방법.
///
/// 가까워질수록 글자 수가 줄고, 그만큼 크고 넓고 굵어집니다. 마지막 10초에는 숫자
/// 하나만 남습니다.
class CountdownText {
  const CountdownText(this.text, this.width, this.weight, this.scale);

  final String text;

  /// 글자의 폭(25~151)과 굵기(100~1000).
  final double width;
  final int weight;

  /// 작은 창에서 쓰는 상대 크기.
  final double scale;
}

/// [leftUs]는 오픈까지, [beatUs]는 누르라는 신호까지 남은 시간이고, [nowUs]는 지금
/// (epoch µs)입니다.
CountdownText countdownText(int leftUs, int beatUs, {required int nowUs}) {
  if (beatUs <= 0) {
    if (beatUs > -2600000) return const CountdownText('GO', 151, 1000, 1);
    final past = -leftUs;
    if (past < 60000000) {
      return CountdownText('+${_tenths(past)}', 100, 620, .8);
    }
    return CountdownText('+${_clock(past ~/ 1000000)}', 84, 560, .7);
  }
  // 마지막 10초는 신호에 맞춰 셉니다. 숫자가 바뀌는 순간과 공이 선에 닿는 순간,
  // 소리가 나는 순간이 모두 같아야 박자를 탈 수 있습니다.
  if (beatUs <= 10000000) {
    final n = (beatUs / 1000000).ceil();
    final t = (10 - n) / 9;
    return CountdownText(
        '$n', 112 + 39 * t, (720 + 280 * t).round(), 1 + .1 * t);
  }
  // 59.96초가 60.0으로 보이지 않도록 내림합니다.
  if (leftUs < 60000000) return CountdownText(_tenths(leftUs), 104, 660, .92);
  final seconds = (leftUs / 1000000).ceil();
  if (seconds < 3600) return CountdownText(_clock(seconds), 96, 600, .84);
  if (seconds < 86400) return CountdownText(_clock(seconds), 70, 540, .62);
  // 디데이는 남은 시간이 아니라 달력으로 셉니다. 내일 열리면 언제 보아도 D-1입니다.
  final days = daysBetween(instantOf(nowUs), instantOf(nowUs + leftUs));
  return CountdownText('D-$days', 96, 620, .8);
}

String _tenths(int us) {
  final tenths = us ~/ 100000;
  return '${tenths ~/ 10}.${tenths % 10}';
}

String _clock(int seconds) {
  final h = seconds ~/ 3600;
  final m = seconds % 3600 ~/ 60;
  final s = seconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// 서버 시각. [tenths]를 켜면 0.1초까지 적습니다.
String serverClockText(int epochUs, {bool tenths = true}) {
  final t = instantOf(epochUs).inKst;
  final base = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  return tenths ? '$base.${t.millisecond ~/ 100}' : base;
}

/// `2시간 31분`, `3일 4시간`처럼 말로 적은 남은 시간.
String spokenDuration(int us) {
  final seconds = us ~/ 1000000;
  if (seconds < 60) return '$seconds초';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes분';
  final hours = minutes ~/ 60;
  if (hours < 24) {
    final m = minutes % 60;
    return m == 0 ? '$hours시간' : '$hours시간 $m분';
  }
  final days = hours ~/ 24;
  final h = hours % 24;
  return days >= 3 || h == 0 ? '$days일' : '$days일 $h시간';
}
