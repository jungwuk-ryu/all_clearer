import 'boundary_sampler.dart';
import 'sync_backend_web.dart' if (dart.library.io) 'sync_backend_io.dart'
    as platform;
import 'sync_types.dart';
import 'time_source.dart';

/// 플랫폼마다 다른 "실제로 재는" 부분.
abstract class SyncBackend {
  factory SyncBackend() => platform.createSyncBackend();

  /// 사이트의 시계를 잽니다. 실패하면 [SyncException]을 던집니다.
  ///
  /// [enough]가 끝나면 부른 쪽은 더 기다리지 않습니다. 그때까지의 결과는
  /// [SyncProgress.soFar]로 이미 알려 주었으므로 하던 일만 멈추면 됩니다.
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  });

  /// 표준시를 구합니다. 어떤 방법으로도 구하지 못하면 null.
  Future<StandardMeasurement?> measureStandard();
}
