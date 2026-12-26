import '../core/time/sync_types.dart';
import '../core/time/time_source.dart';
import '../core/timing/golden_timing.dart';
import '../core/timing/opening.dart';
import 'sites.dart';

/// 손에 쥔 티켓 한 장. 언제, 어디서, 어떻게 열리는지를 담습니다.
class Ticket {
  const Ticket({
    required this.id,
    required this.title,
    required this.source,
    required this.opening,
    this.category = TicketCategory.show,
    this.style = defaultStyle,
    this.url,
    this.reminders = const {10},
    this.nudgeUs = 0,
    this.basis = ClockBasis.auto,
    this.done = const {},
    this.captcha = false,
    this.createdAtUs = 0,
  });

  /// 여는 방식을 모를 때. 가장 흔하고, 틀려도 손해가 적은 쪽입니다.
  static const defaultStyle = OpenStyle.reload;

  final String id;
  final String title;
  final TimeSource source;
  final Opening opening;
  final TicketCategory category;
  final OpenStyle style;

  /// 오픈하면 바로 열 예매 페이지.
  final String? url;

  /// 몇 분 전에 알릴지.
  final Set<int> reminders;

  /// 신호를 앞당기거나(−) 늦추는(+) 개인 설정.
  final int nudgeUs;
  final ClockBasis basis;

  /// 끝낸 준비물.
  final Set<String> done;

  /// 보안문자가 나온다고 공지에 적힌 오픈인지. 예매처가 공연마다 따로 켭니다.
  final bool captcha;
  final int createdAtUs;

  Site? get site {
    final s = source;
    return s is SiteSource ? siteForHost(s.host) : null;
  }

  String get placeName => nameOfSource(source);

  /// 제목을 비워 두면 예매처 이름을 씁니다.
  String get displayTitle => title.isEmpty ? placeName : title;

  /// 바로 열 수 있는 주소.
  Uri? get link {
    final custom = url == null ? null : Uri.tryParse(url!);
    if (custom != null && custom.hasScheme) return custom;
    final s = source;
    return site?.link ?? (s is SiteSource ? s.uri : null);
  }

  /// 오픈 전에 확인하면 좋은 것들.
  List<String> get checklist => [
        ..._basics,
        if (captcha) '보안문자 한 번 연습해 두기',
      ];

  List<String> get _basics => switch (category) {
        TicketCategory.show || TicketCategory.sports => const [
            '로그인과 본인인증 끝내기',
            '결제 수단 미리 등록하기',
            '원하는 구역 1·2·3순위 정하기',
            '팝업 차단 풀기',
          ],
        TicketCategory.school => const [
            '로그인해 보고 비밀번호 확인하기',
            '과목 코드 순서대로 적어 두기',
            '대체 과목 정해 두기',
            '다른 기기에서 로그아웃하기',
          ],
        TicketCategory.booking => const [
            '로그인과 회원정보 확인하기',
            '날짜와 인원 정해 두기',
            '결제 수단 미리 등록하기',
          ],
        TicketCategory.shopping => const [
            '로그인과 배송지 확인하기',
            '결제 수단 미리 등록하기',
            '사이즈와 옵션 정해 두기',
          ],
        TicketCategory.etc => const [
            '로그인 상태 확인하기',
            '필요한 정보 미리 적어 두기',
          ],
      };

  int get doneCount => checklist.where(done.contains).length;

  Ticket copyWith({
    String? title,
    TimeSource? source,
    Opening? opening,
    TicketCategory? category,
    OpenStyle? style,
    String? url,
    bool clearUrl = false,
    Set<int>? reminders,
    int? nudgeUs,
    ClockBasis? basis,
    Set<String>? done,
    bool? captcha,
  }) =>
      Ticket(
        id: id,
        title: title ?? this.title,
        source: source ?? this.source,
        opening: opening ?? this.opening,
        category: category ?? this.category,
        style: style ?? this.style,
        url: clearUrl ? null : url ?? this.url,
        reminders: reminders ?? this.reminders,
        nudgeUs: nudgeUs ?? this.nudgeUs,
        basis: basis ?? this.basis,
        done: done ?? this.done,
        captcha: captcha ?? this.captcha,
        createdAtUs: createdAtUs,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'source': source.toJson(),
        'opening': opening.toJson(),
        'category': category.name,
        'style': style.name,
        'url': ?url,
        'reminders': reminders.toList(),
        'nudge': nudgeUs,
        'basis': basis.name,
        'done': done.toList(),
        if (captcha) 'captcha': true,
        'created': createdAtUs,
      };

  static Ticket? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final opening = Opening.fromJson(json['opening']);
    final source = json['source'];
    if (id is! String || opening == null || source is! Map<String, dynamic>) {
      return null;
    }
    return Ticket(
      id: id,
      title: json['title'] as String? ?? '',
      source: TimeSource.fromJson(source),
      opening: opening,
      category: TicketCategory.values.asNameMap()[json['category']] ??
          TicketCategory.etc,
      style: OpenStyle.values.asNameMap()[json['style']] ?? defaultStyle,
      url: json['url'] as String?,
      reminders: {
        for (final m in json['reminders'] as List? ?? const [10])
          (m as num).toInt(),
      },
      nudgeUs: (json['nudge'] as num?)?.toInt() ?? 0,
      basis: ClockBasis.values.asNameMap()[json['basis']] ?? ClockBasis.auto,
      done: {for (final d in json['done'] as List? ?? const []) d as String},
      captcha: json['captcha'] as bool? ?? false,
      createdAtUs: (json['created'] as num?)?.toInt() ?? 0,
    );
  }
}

enum StubResult { success, miss }

/// 오픈이 끝난 뒤 티켓북에 남는 반쪽.
class Stub {
  const Stub({
    required this.id,
    required this.title,
    required this.place,
    required this.openedAtUs,
    required this.result,
    this.category = TicketCategory.show,
    this.memo = '',
    this.color,
  });

  final String id;
  final String title;
  final String place;
  final int openedAtUs;
  final StubResult result;
  final TicketCategory category;
  final String memo;
  final int? color;

  bool get success => result == StubResult.success;

  Stub copyWith({StubResult? result, String? memo, String? title}) => Stub(
        id: id,
        title: title ?? this.title,
        place: place,
        openedAtUs: openedAtUs,
        result: result ?? this.result,
        category: category,
        memo: memo ?? this.memo,
        color: color,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'place': place,
        'opened': openedAtUs,
        'result': result.name,
        'category': category.name,
        'memo': memo,
        'color': ?color,
      };

  static Stub? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final result = StubResult.values.asNameMap()[json['result']];
    final opened = json['opened'];
    if (result == null || opened is! num) return null;
    return Stub(
      id: '${json['id']}',
      title: json['title'] as String? ?? '',
      place: json['place'] as String? ?? '',
      openedAtUs: opened.toInt(),
      result: result,
      category: TicketCategory.values.asNameMap()[json['category']] ??
          TicketCategory.etc,
      memo: json['memo'] as String? ?? '',
      color: (json['color'] as num?)?.toInt(),
    );
  }
}

/// 연습 종목.
enum Drill {
  timing('타이밍'),
  captcha('보안문자'),
  seat('좌석 잡기'),
  rehearsal('실전 리허설');

  const Drill(this.label);

  final String label;
}

class DrillRecord {
  const DrillRecord({
    required this.drill,
    required this.atUs,
    required this.valueUs,
    this.success = true,
  });

  final Drill drill;
  final int atUs;

  /// 타이밍은 평균 오차, 나머지는 걸린 시간.
  final int valueUs;
  final bool success;

  Map<String, dynamic> toJson() => {
        'drill': drill.name,
        'at': atUs,
        'value': valueUs,
        'ok': success,
      };

  static DrillRecord? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final drill = Drill.values.asNameMap()[json['drill']];
    final value = json['value'];
    if (drill == null || value is! num) return null;
    return DrillRecord(
      drill: drill,
      atUs: (json['at'] as num?)?.toInt() ?? 0,
      valueUs: value.toInt(),
      success: json['ok'] as bool? ?? true,
    );
  }
}
