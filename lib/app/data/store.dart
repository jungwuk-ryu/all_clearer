import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/time/time_source.dart';
import '../core/timing/tap_profile.dart';
import 'legacy.dart';
import 'settings.dart';
import 'ticket.dart';

/// 앱이 기억하는 모든 것. 기기 안에만 저장합니다.
class AppStore extends ChangeNotifier {
  AppStore._(this._prefs);

  final SharedPreferencesAsync _prefs;

  List<Ticket> _tickets = const [];
  List<Ticket> get tickets => _tickets;

  List<Stub> _stubs = const [];

  /// 최근 것이 앞에 옵니다.
  List<Stub> get stubs => _stubs;

  List<SiteSource> _recentSites = const [];
  List<SiteSource> get recentSites => _recentSites;

  List<DrillRecord> _drills = const [];
  List<DrillRecord> get drills => _drills;

  Settings _settings = const Settings();
  Settings get settings => _settings;

  TapProfile? _tapProfile;
  TapProfile? get tapProfile => _tapProfile;

  static Future<AppStore> open() async {
    final store = AppStore._(SharedPreferencesAsync());
    try {
      await store._load();
    } catch (error, stack) {
      // 저장소를 읽지 못해도 앱은 빈 상태로 시작해야 합니다.
      FlutterError.reportError(FlutterErrorDetails(
          exception: error, stack: stack, library: 'store'));
    }
    return store;
  }

  Future<void> _load() async {
    final data = await _prefs.getAll(allowList: _Keys.all);
    Object? json(String key) {
      final raw = data[key];
      if (raw is! String) return null;
      try {
        return jsonDecode(raw);
      } on FormatException {
        return null;
      }
    }

    List<T> list<T>(String key, T? Function(Object?) parse) => [
          for (final item in json(key) as List? ?? const [])
            if (parse(item) case final T value) value,
        ];

    _tickets = list(_Keys.tickets, Ticket.fromJson);
    _stubs = list(_Keys.stubs, Stub.fromJson);
    _drills = list(_Keys.drills, DrillRecord.fromJson);
    _recentSites = list(
        _Keys.recentSites, (j) => j is String ? SiteSource.tryParse(j) : null);
    _settings = Settings.fromJson(json(_Keys.settings));
    _tapProfile = TapProfile.fromJson(json(_Keys.tapProfile));

    if (data[_Keys.migrated] != 'yes') await _migrate();
  }

  Future<void> _migrate() async {
    final old = await SharedPreferences.getInstance();
    final legacy = importLegacy(old.get,
        nowUs: DateTime.now().microsecondsSinceEpoch);
    if (!legacy.isEmpty) {
      _tickets = [..._tickets, ...legacy.tickets];
      _recentSites = {..._recentSites, ...legacy.recentSites}.toList();
      _settings = legacy.settings ?? _settings;
      await _write(_Keys.tickets, _tickets);
      await _writeRecents();
      await _write(_Keys.settings, _settings);
    }
    // 예전 값은 지우지 않고 그대로 둡니다. 이전 버전으로 돌아가도 안전합니다.
    await _prefs.setString(_Keys.migrated, 'yes');
  }

  Future<void> _write(String key, Object? value) =>
      _prefs.setString(key, jsonEncode(value));

  Future<void> _writeRecents() =>
      _write(_Keys.recentSites, [for (final s in _recentSites) '${s.uri}']);

  // ── 티켓 ──

  Ticket? ticket(String id) =>
      _tickets.where((t) => t.id == id).firstOrNull;

  void saveTicket(Ticket ticket) {
    final index = _tickets.indexWhere((t) => t.id == ticket.id);
    _tickets = index < 0
        ? [..._tickets, ticket]
        : ([..._tickets]..[index] = ticket);
    notifyListeners();
    unawaited(_write(_Keys.tickets, _tickets));
  }

  void removeTicket(String id) {
    _tickets = _tickets.where((t) => t.id != id).toList();
    notifyListeners();
    unawaited(_write(_Keys.tickets, _tickets));
  }

  // ── 티켓북 ──

  void saveStub(Stub stub) {
    final index = _stubs.indexWhere((s) => s.id == stub.id);
    _stubs = index < 0 ? [stub, ..._stubs] : ([..._stubs]..[index] = stub);
    _stubs = [..._stubs]..sort((a, b) => b.openedAtUs.compareTo(a.openedAtUs));
    notifyListeners();
    unawaited(_write(_Keys.stubs, _stubs));
  }

  void removeStub(String id) {
    _stubs = _stubs.where((s) => s.id != id).toList();
    notifyListeners();
    unawaited(_write(_Keys.stubs, _stubs));
  }

  // ── 최근 사이트 ──

  void touchSite(SiteSource site) {
    if (_recentSites.firstOrNull == site) return;
    _recentSites = [site, ..._recentSites.where((s) => s != site)]
        .take(12)
        .toList();
    notifyListeners();
    unawaited(_writeRecents());
  }

  void forgetSite(SiteSource site) {
    _recentSites = _recentSites.where((s) => s != site).toList();
    notifyListeners();
    unawaited(_writeRecents());
  }

  // ── 연습 ──

  void addDrill(DrillRecord record) {
    _drills = [..._drills, record];
    if (_drills.length > 300) _drills = _drills.sublist(_drills.length - 300);
    notifyListeners();
    unawaited(_write(_Keys.drills, _drills));
  }

  void addTaps(TapProfile fresh) {
    _tapProfile = _tapProfile?.merge(fresh) ?? fresh;
    notifyListeners();
    unawaited(_write(_Keys.tapProfile, _tapProfile));
  }

  void resetTapProfile() {
    _tapProfile = null;
    notifyListeners();
    unawaited(_prefs.remove(_Keys.tapProfile));
  }

  // ── 설정 ──

  set settings(Settings value) {
    _settings = value;
    notifyListeners();
    unawaited(_write(_Keys.settings, value));
  }
}

abstract final class _Keys {
  static const tickets = 'v2.tickets';
  static const stubs = 'v2.stubs';
  static const drills = 'v2.drills';
  static const recentSites = 'v2.recentSites';
  static const settings = 'v2.settings';
  static const tapProfile = 'v2.tapProfile';
  static const migrated = 'v2.migrated';

  static const all = {
    tickets,
    stubs,
    drills,
    recentSites,
    settings,
    tapProfile,
    migrated,
  };
}
