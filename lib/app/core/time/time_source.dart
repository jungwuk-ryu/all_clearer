/// 어느 시계를 볼 것인가.
sealed class TimeSource {
  const TimeSource();

  /// 측정 결과를 보관하고 저장할 때 쓰는 이름.
  String get key;

  Map<String, dynamic> toJson();

  static TimeSource fromJson(Map<String, dynamic> json) {
    switch (json['type']) {
      case 'site':
        final host = json['host'];
        if (host is String && host.isNotEmpty) {
          return SiteSource(
            host,
            port: json['port'] as int?,
            path: json['path'] as String?,
            secure: json['secure'] as bool? ?? true,
          );
        }
        return const StandardSource();
      case 'device':
        return const DeviceSource();
      default:
        return const StandardSource();
    }
  }

  @override
  bool operator ==(Object other) => other is TimeSource && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// 예매처 서버의 시계.
class SiteSource extends TimeSource {
  const SiteSource(this.host, {this.port, this.path, this.secure = true});

  /// 사용자가 입력한 주소에서 측정에 필요한 부분만 골라냅니다.
  static SiteSource? tryParse(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'https://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.host.contains('.')) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    final host = uri.host.toLowerCase();
    if (!RegExp(r'^[a-z0-9.\-_]+$').hasMatch(host)) return null;
    return SiteSource(
      host,
      port: uri.hasPort ? uri.port : null,
      secure: uri.scheme == 'https',
    );
  }

  final String host;
  final int? port;

  /// 측정에 쓸 경로. 비어 있으면 가장 가벼운 기본 경로를 씁니다.
  final String? path;
  final bool secure;

  /// 순서대로 시도할 경로. 파비콘은 서버가 만들 필요 없는 작은 파일이라 부담도 적고
  /// 처리 시간이 섞이지 않아 정확합니다.
  List<String> get candidatePaths =>
      {?path, '/favicon.ico', '/'}.toList();

  String get authority => port == null ? host : '$host:$port';

  Uri get uri => Uri(scheme: secure ? 'https' : 'http', host: host, port: port);

  @override
  String get key => 'site:${secure ? '' : 'http:'}$authority';

  @override
  Map<String, dynamic> toJson() => {
        'type': 'site',
        'host': host,
        if (port != null) 'port': port,
        if (path != null) 'path': path,
        if (!secure) 'secure': false,
      };
}

/// 표준시. 여러 NTP 서버의 합의로 구합니다.
class StandardSource extends TimeSource {
  const StandardSource();

  @override
  String get key => 'standard';

  @override
  Map<String, dynamic> toJson() => {'type': 'standard'};
}

/// 기기에 설정된 시계. 다른 방법이 없을 때만 씁니다.
class DeviceSource extends TimeSource {
  const DeviceSource();

  @override
  String get key => 'device';

  @override
  Map<String, dynamic> toJson() => {'type': 'device'};
}
