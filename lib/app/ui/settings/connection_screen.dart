import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/time/sync_types.dart';
import '../../core/time/time_source.dart';
import '../../data/sites.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../editor/site_picker.dart';
import '../format.dart';
import '../page_frame.dart';
import '../routes.dart';
import '../widgets/buttons.dart';
import '../widgets/site_mark.dart';
import '../widgets/surfaces.dart';
import '../widgets/prose.dart';

/// 한 번 잰 연결 상태.
class LinkReading {
  const LinkReading({
    required this.type,
    required this.rttUs,
    required this.jitterUs,
  });

  final ConnectivityResult type;
  final int rttUs;
  final int jitterUs;

  /// 버튼을 누른 신호가 늦어도 이만큼 안에는 닿습니다. 작을수록 유리합니다.
  int get reachUs => rttUs ~/ 2 + jitterUs * 2;

  String get typeLabel => switch (type) {
        ConnectivityResult.wifi => '와이파이',
        ConnectivityResult.mobile => '셀룰러',
        ConnectivityResult.ethernet => '유선',
        _ => '지금 연결',
      };

  IconData get icon => switch (type) {
        ConnectivityResult.mobile => AppIcons.cellular,
        ConnectivityResult.ethernet => AppIcons.device,
        _ => AppIcons.wifi,
      };

  String get verdict {
    if (reachUs < 45000) return '아주 좋아요';
    if (reachUs < 100000) return '충분해요';
    return '느린 편이에요';
  }
}

/// 와이파이와 셀룰러 가운데 어느 쪽이 예매처까지 빠른지 재 봅니다.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true)
          .push(SceneRoute<void>(builder: (_) => const ConnectionScreen()));

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  late final AppServices _services = AppScope.of(context);
  late TimeSource _source = _services.store.tickets
          .map((t) => t.source)
          .whereType<SiteSource>()
          .firstOrNull ??
      _services.store.recentSites.firstOrNull ??
      sites.first.source;

  final Map<ConnectivityResult, LinkReading> _readings = {};
  bool _running = false;
  String? _error;

  Future<void> _measure() async {
    setState(() {
      _running = true;
      _error = null;
    });
    ConnectivityResult type;
    try {
      final all = await Connectivity()
          .checkConnectivity()
          .timeout(const Duration(seconds: 2));
      type = const [
        ConnectivityResult.ethernet,
        ConnectivityResult.wifi,
        ConnectivityResult.mobile,
      ].firstWhere(all.contains,
          orElse: () => all.firstOrNull ?? ConnectivityResult.other);
    } catch (_) {
      type = ConnectivityResult.other;
    }
    final result =
        await _services.clocks.sync(_source, force: true);
    if (!mounted) return;
    final site = result.site;
    setState(() {
      _running = false;
      if (site == null) {
        _error = '서버가 대답하지 않았어요. 연결을 확인하고 다시 재 보세요.';
        return;
      }
      _readings[type] = LinkReading(
          type: type, rttUs: site.networkRttUs, jitterUs: site.jitterUs);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final readings = _readings.values.toList()
      ..sort((a, b) => a.reachUs.compareTo(b.reachUs));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: colors.background,
        child: PageFrame(
          title: '연결 점검',
          maxWidth: 560,
          trailing: PlainIconButton(AppIcons.close,
              label: '닫기', onTap: () => Navigator.maybePop(context)),
          subtitle: '와이파이로 한 번, 셀룰러로 한 번 재서 빠른 쪽을 쓰세요.',
          children: [
            RowGroup(
              children: [
                ListRow(
                  leading: SiteMark(_source, size: 36),
                  title: nameOfSource(_source),
                  subtitle: '이 서버까지의 거리를 재요',
                  showCaret: true,
                  onTap: _running
                      ? null
                      : () async {
                          final next = await SitePicker.open(context);
                          if (next == null || !mounted) return;
                          setState(() {
                            _source = next;
                            _readings.clear();
                          });
                        },
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final (i, r) in readings.indexed) ...[
              _Card(reading: r, best: i == 0 && readings.length > 1),
              const SizedBox(height: 10),
            ],
            if (readings.length > 1) ...[
              const SizedBox(height: 4),
              Prose(
                '${_withTopic(readings.first.typeLabel)} '
                '${durationText(readings.last.reachUs - readings.first.reachUs)} '
                '더 빨리 닿아요.',
                textAlign: TextAlign.center,
                style: AppText.bodyStrong.copyWith(color: colors.text),
              ),
            ],
            if (_running)
              ListenableBuilder(
                listenable: _services.clocks.stateOf(_source),
                builder: (context, _) => _progress(colors),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Prose(_error!,
                    textAlign: TextAlign.center,
                    style: AppText.body.copyWith(color: colors.warn)),
              ),
            const SizedBox(height: 14),
            AppButton(
              _running
                  ? '재는 중…'
                  : readings.isEmpty
                      ? '재기'
                      : '한 번 더 재기',
              icon: AppIcons.pulse,
              onTap: _running ? null : _measure,
            ),
            const SizedBox(height: 26),
            const SectionTitle('더 빨라지려면'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final tip in const [
                    '공유기 가까이, 같은 방에서 하세요. 벽 하나에도 흔들림이 커져요.',
                    '공유기는 2.4GHz보다 5GHz가 덜 흔들려요.',
                    '오픈 전에는 영상과 내려받기를 멈추세요.',
                    'VPN과 iCloud 비공개 릴레이는 꺼 두는 편이 빨라요.',
                  ])
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Icon(AppIcons.check,
                              size: 16, color: colors.accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Prose(tip,
                              style:
                                  AppText.body.copyWith(color: colors.text)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _withTopic(String word) =>
      word == '와이파이' || word == '셀룰러' ? '$word가' : '$word이';

  Widget _progress(AppColors colors) {
    final SyncProgress? progress =
        _services.clocks.stateOf(_source).progress;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        progress == null
            ? '서버에 연결하고 있어요'
            : '요청 ${progress.requests}번째 · 왕복 ${durationText(progress.rttUs)}',
        textAlign: TextAlign.center,
        style: AppText.body.copyWith(color: colors.textDim),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.reading, required this.best});

  final LinkReading reading;
  final bool best;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Panel(
      child: Row(
        children: [
          Icon(reading.icon, size: 26, color: best ? colors.ready : colors.textDim),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(reading.typeLabel,
                        style:
                            AppText.bodyStrong.copyWith(color: colors.text)),
                    if (best) ...[
                      const SizedBox(width: 8),
                      Pill('이쪽을 쓰세요',
                          color: colors.ready,
                          background: colors.ready.withValues(alpha: .14)),
                    ],
                  ],
                ),
                Text(
                  '${reading.verdict} · 흔들림 ±${durationText(reading.jitterUs)}',
                  style: AppText.caption.copyWith(color: colors.textDim),
                ),
              ],
            ),
          ),
          Text(durationText(reading.rttUs),
              style: AppText.digits(26,
                  weight: 700, width: 100, color: colors.text)),
        ],
      ),
    );
  }
}
