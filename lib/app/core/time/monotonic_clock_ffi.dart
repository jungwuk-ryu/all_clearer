import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'monotonic_clock.dart';

MonotonicClock createPlatformClock() {
  try {
    if (Platform.isIOS || Platform.isMacOS) return _DarwinClock();
    if (Platform.isAndroid || Platform.isLinux) return _BootTimeClock();
    if (Platform.isWindows) return _WindowsClock();
  } catch (_) {
    // 심볼을 찾지 못하는 환경이라면 Stopwatch로도 충분히 동작합니다.
  }
  return StopwatchClock();
}

final class _Timespec extends Struct {
  @Long()
  external int seconds;

  @Long()
  external int nanoseconds;
}

typedef _ClockGettimeNative = Int32 Function(Int32, Pointer<_Timespec>);
typedef _ClockGettimeDart = int Function(int, Pointer<_Timespec>);

/// Android·Linux: `CLOCK_BOOTTIME`. `SystemClock.elapsedRealtimeNanos()`와 같은
/// 시계라서 Kotlin 쪽 코드와 값을 그대로 주고받을 수 있습니다.
class _BootTimeClock extends MonotonicClock {
  _BootTimeClock()
      : _gettime = _libc().lookupFunction<_ClockGettimeNative, _ClockGettimeDart>(
          'clock_gettime',
          isLeaf: true,
        ),
        _spec = calloc<_Timespec>() {
    if (_gettime(_clockBoottime, _spec) != 0) {
      throw StateError('CLOCK_BOOTTIME을 쓸 수 없습니다.');
    }
  }

  static const _clockBoottime = 7;

  static DynamicLibrary _libc() {
    if (Platform.isAndroid) {
      try {
        return DynamicLibrary.open('libc.so');
      } catch (_) {
        return DynamicLibrary.process();
      }
    }
    return DynamicLibrary.process();
  }

  final _ClockGettimeDart _gettime;
  final Pointer<_Timespec> _spec;

  @override
  int nowUs() {
    _gettime(_clockBoottime, _spec);
    final spec = _spec.ref;
    return spec.seconds * 1000000 + spec.nanoseconds ~/ 1000;
  }

  @override
  bool get survivesSleep => true;

  @override
  bool get isNative => true;
}

/// iOS·macOS: `CLOCK_MONOTONIC_RAW`(= `mach_continuous_time`). 잠자는 동안에도
/// 가고, 시스템의 주파수 보정에도 흔들리지 않습니다. Swift 쪽 PiP 렌더러가 같은
/// 시계를 읽습니다.
class _DarwinClock extends MonotonicClock {
  _DarwinClock()
      : _nsec = DynamicLibrary.process()
            .lookupFunction<Uint64 Function(Int32), int Function(int)>(
          'clock_gettime_nsec_np',
          isLeaf: true,
        ) {
    if (_nsec(_clockMonotonicRaw) == 0) {
      throw StateError('CLOCK_MONOTONIC_RAW를 쓸 수 없습니다.');
    }
  }

  static const _clockMonotonicRaw = 4;

  final int Function(int) _nsec;

  @override
  int nowUs() => _nsec(_clockMonotonicRaw) ~/ 1000;

  @override
  bool get survivesSleep => true;

  @override
  bool get isNative => true;
}

typedef _CounterNative = Int32 Function(Pointer<Int64>);
typedef _CounterDart = int Function(Pointer<Int64>);

/// Windows: `QueryPerformanceCounter`. 켜진 뒤로 센 값이라 isolate가 달라도 같고,
/// 잠자는 동안에도 갑니다.
class _WindowsClock extends MonotonicClock {
  _WindowsClock._(this._read, this._frequency) : _ticks = calloc<Int64>();

  factory _WindowsClock() {
    final kernel = DynamicLibrary.open('kernel32.dll');
    _CounterDart find(String name) => kernel
        .lookupFunction<_CounterNative, _CounterDart>(name, isLeaf: true);
    final frequency = using((arena) {
      final hz = arena<Int64>();
      find('QueryPerformanceFrequency')(hz);
      return hz.value;
    });
    if (frequency <= 0) throw StateError('성능 카운터를 쓸 수 없습니다.');
    return _WindowsClock._(find('QueryPerformanceCounter'), frequency);
  }

  final _CounterDart _read;
  final int _frequency;
  final Pointer<Int64> _ticks;

  @override
  int nowUs() {
    _read(_ticks);
    return ticksToUs(_ticks.value, _frequency);
  }

  @override
  bool get survivesSleep => true;

  @override
  bool get isNative => true;
}

/// 카운터 값을 마이크로초로 바꿉니다. 먼저 곱하면 켜진 지 열흘 만에 64비트를
/// 넘습니다.
int ticksToUs(int ticks, int frequency) =>
    ticks ~/ frequency * 1000000 + ticks % frequency * 1000000 ~/ frequency;
