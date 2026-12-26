import 'dart:convert';

import '../core/time/time_source.dart';
import '../core/timing/opening.dart';
import 'settings.dart';
import 'sites.dart';
import 'ticket.dart';

/// 1.x 버전의 저장값을 2.0으로 옮긴 결과.
class LegacyImport {
  const LegacyImport({
    required this.tickets,
    required this.recentSites,
    this.settings,
  });

  final List<Ticket> tickets;
  final List<SiteSource> recentSites;

  /// 예전에 켜고 껐던 신호 설정. 저장한 적이 없으면 null.
  final Settings? settings;

  bool get isEmpty =>
      tickets.isEmpty && recentSites.isEmpty && settings == null;
}

/// 1.x의 프리셋은 "어느 사이트의 매시 몇 분"이라는 설정이었습니다. 2.0에서는
/// 되풀이되는 티켓이 되어 그대로 첫 화면에 놓입니다.
LegacyImport importLegacy(
  Object? Function(String key) read, {
  required int nowUs,
}) {
  final names = _strings(read('all_clear_preset_list'));
  final tickets = <Ticket>[];
  for (final name in names) {
    if (name.isEmpty) continue;
    final ticket = _preset(name, read, nowUs + tickets.length);
    if (ticket != null) tickets.add(ticket);
  }

  final recents = <SiteSource>[];
  // 예전 목록은 최근 것이 맨 뒤에 있습니다.
  final hosts = _strings(read('server_url_input_recent_uri_list')).reversed;
  for (final host in hosts) {
    final source = _site(host);
    if (source != null && !recents.contains(source)) recents.add(source);
  }

  Settings? settings;
  final latest = names.isEmpty ? '' : names.last;
  bool? flag(String key) => switch (read('setting_${key}_$latest')) {
        'true' => true,
        'false' => false,
        _ => null,
      };
  final beep = flag('beep');
  final heartbeat = flag('heartbeat');
  final flash = flag('screen_lighting');
  final buzz = [heartbeat, flag('vib5'), flag('vib3')].nonNulls;
  if (beep != null || flash != null || buzz.isNotEmpty) {
    settings = const Settings().copyWith(
      sound: beep,
      flash: flash,
      haptics: buzz.isEmpty ? null : buzz.any((v) => v),
    );
  }

  return LegacyImport(
    tickets: tickets,
    recentSites: recents.take(12).toList(),
    settings: settings,
  );
}

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

Map<String, dynamic>? _object(Object? value) {
  if (value is! String) return null;
  try {
    final decoded = jsonDecode(value);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

SiteSource? _site(String address) {
  final source = SiteSource.tryParse(address);
  return source == null ? null : currentSource(source);
}

Ticket? _preset(String name, Object? Function(String key) read, int nowUs) {
  final preset = _object(read('all_clear_preset_$name'));
  if (preset == null) return null;

  final sync = _object(preset['time_sync']);
  final uri = sync?['uri'];
  final TimeSource source = switch (sync?['id']) {
    'device_time_sync' => const DeviceSource(),
    'server_time_sync' when uri is String =>
      _site(uri) ?? const StandardSource(),
    _ => const StandardSource(),
  };

  final time = _object(preset['time']);
  final minute = (time?['minute'] as num?)?.toInt();
  final second = (time?['second'] as num?)?.toInt();
  final opening = minute == null && second != null
      ? RepeatOpening(RepeatUnit.minute, second)
      : RepeatOpening(RepeatUnit.hour, (minute ?? 0) * 60 + (second ?? 0));

  final advance = int.tryParse('${read('setting_fast_forward_$name')}') ?? 0;
  final site = source is SiteSource ? siteForHost(source.host) : null;
  return Ticket(
    id: 'legacy-$nowUs',
    title: name,
    source: source,
    opening: opening,
    category: site?.category ?? TicketCategory.etc,
    style: site?.style ?? Ticket.defaultStyle,
    reminders: const {},
    nudgeUs: -advance * 1000,
    createdAtUs: nowUs,
  );
}
