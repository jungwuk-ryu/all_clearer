"use strict";

/**
 * 서버의 "초가 바뀌는 순간"을 찾아 밀리초 단위의 시계를 복원합니다.
 *
 * 앱의 `boundary_estimator.dart`를 그대로 옮긴 것입니다. 두 쪽이 같은 답을 내는지는
 * `test/native/relay_estimator_test.dart`가 확인하므로, 한쪽을 고치면 다른 쪽도 고쳐
 * 주세요. 시각은 모두 마이크로초입니다.
 */

const SECOND = 1000000;
const HALF_SPAN = 1100000;
const STEP = 1000;

const half = (value) => Math.trunc(value / 2);

function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  const n = sorted.length;
  return n % 2 === 1
    ? sorted[(n - 1) / 2]
    : Math.trunc((sorted[n / 2 - 1] + sorted[n / 2]) / 2);
}

/**
 * Marzullo 알고리즘: 가장 많은 측정이 동의하는 구간. 표가 같으면 더 좁은 쪽,
 * 그마저 같으면 더 늦은 쪽을 고릅니다.
 */
function consensus(intervals) {
  const edges = intervals
    .filter(({ lo, hi }) => lo < hi)
    .flatMap(({ lo, hi }) => [[lo, -1], [hi, 1]])
    .sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  let count = 0;
  let bestCount = 0;
  let best = null;
  for (let e = 0; e < edges.length; e++) {
    count -= edges[e][1];
    if (edges[e][1] !== -1 || e + 1 >= edges.length) continue;
    const candidate = { lo: edges[e][0], hi: edges[e + 1][0] };
    const width = candidate.hi - candidate.lo;
    if (
      count > bestCount ||
      (count === bestCount && best && width <= best.hi - best.lo)
    ) {
      bestCount = count;
      best = candidate;
    }
  }
  return best;
}

/** 요청 한 번으로 알 수 있는 것. 네트워크가 어떻든 틀리지 않습니다. */
const clockBounds = (p) => ({ lo: p.date - p.received, hi: p.date + SECOND - p.sent });
const arrivalBounds = (p) => ({ lo: p.date - p.sent, hi: p.date + SECOND - p.sent });
const rtt = (p) => p.received - p.sent;

/** 도착 오프셋의 확률 분포. 1ms 격자 위에서 계산하고 사이는 보간합니다. */
class Posterior {
  constructor(probes, minRtt, peaks) {
    this.origin =
      median(probes.map((p) => p.date - p.sent + SECOND / 2)) - HALF_SPAN;
    const cells = (2 * HALF_SPAN) / STEP + 1;
    const mass = new Float64Array(cells);

    // 정규분포(예상한 자리들) + 균등분포(어디든 가능).
    const uniform =
      (1 - peaks.reduce((sum, p) => sum + p.weight, 0)) / (2 * HALF_SPAN);
    for (let i = 0; i < cells; i++) {
      const phi = this.origin + i * STEP;
      let m = uniform;
      for (const { center, sigma, weight } of peaks) {
        const z = (phi - center) / sigma;
        m += (weight * Math.exp(-0.5 * z * z)) / (sigma * 2.5066);
      }
      mass[i] = m * HALF_SPAN;
    }

    for (const p of probes) {
      // 왕복이 최솟값보다 길었던 만큼은 가는 길에서 밀렸을 수도 있습니다.
      const slack = rtt(p) - minRtt + 1500;
      const first = p.date - p.sent - this.origin;
      for (let i = 0; i < cells; i++) {
        const early = first - i * STEP;
        const from = Math.max(early, 0);
        const to = Math.min(early + SECOND, slack);
        const fit = to > from ? (to - from) / slack : 0;
        // Date가 앞서는 일은 드물고, 뒤처지는 일(Date 캐시)은 비교적 흔합니다.
        const miss = early > 0 ? 0.02 : 0.06;
        mass[i] *= (1 - miss) * fit + miss;
      }
    }

    let sum = 0;
    for (let i = 0; i < cells; i++) {
      sum += mass[i];
      mass[i] = sum;
    }
    this.cumulative = mass;
  }

  quantile(q) {
    const { cumulative, origin } = this;
    const target = cumulative[cumulative.length - 1] * q;
    let lo = 0;
    let hi = cumulative.length - 1;
    while (lo < hi) {
      const mid = (lo + hi) >> 1;
      if (cumulative[mid] < target) lo = mid + 1;
      else hi = mid;
    }
    const below = lo === 0 ? 0 : cumulative[lo - 1];
    const inside = cumulative[lo] - below;
    const fraction = inside <= 0 ? 0.5 : (target - below) / inside;
    return origin + Math.round((lo - 0.5 + fraction) * STEP);
  }
}

class BoundaryEstimator {
  /**
   * @param {{offset: number, error: number, weight?: number}[]} guesses
   *   서버 시계가 있을 법한 자리(보통은 표준시).
   * @param {number|null} networkRtt TCP 연결로 잰 순수 네트워크 왕복.
   */
  constructor(guesses = [], networkRtt = null) {
    this.guesses = guesses;
    this.networkRtt = networkRtt;
    this.probes = [];
    this.cached = null;
  }

  add(probe) {
    this.probes.push(probe);
    this.cached = null;
  }

  /**
   * 초가 넘어가는 것을 보았는지. 캐시에 담긴 응답은 몇 번을 읽어도 같은 `Date`를
   * 내놓으므로, 그 전까지 읽은 것은 시계라고 믿을 수 없습니다.
   */
  get hasTicked() {
    return this.probes.some((p) => p.date !== this.probes[0].date);
  }

  get minRtt() {
    return this.probes.length ? Math.min(...this.probes.map(rtt)) : 0;
  }

  get network() {
    const http = this.minRtt;
    return this.networkRtt > 0 ? Math.min(this.networkRtt, http) : http;
  }

  get processing() {
    return this.minRtt - this.network;
  }

  get posterior() {
    this.cached ??= new Posterior(
      this.probes,
      this.minRtt,
      this.guesses.map((g) => ({
        center: g.offset + half(this.network) + this.processing,
        sigma: 6000 + g.error * 0.5 + this.network * 0.08,
        weight: g.weight ?? 0.7,
      })),
    );
    return this.cached;
  }

  /** 측정값만으로 확실히 말할 수 있는 도착 구간(표준시 가정 제외). */
  get evidence() {
    const limit = this.minRtt + Math.max(15000, half(this.minRtt));
    return consensus(
      this.probes.filter((p) => rtt(p) <= limit).map(arrivalBounds),
    );
  }

  /** 다음 요청을 보낼 시각. 확률의 한가운데를 겨냥합니다. */
  planNextSend(now, { guard = 6000, evidenceTarget }) {
    const earliest = now + guard;
    if (!this.probes.length) return earliest;
    const posterior = this.posterior;
    let lo = posterior.quantile(0.5);
    let hi = lo;
    const q10 = posterior.quantile(0.1);
    const q90 = posterior.quantile(0.9);
    const evidence = this.evidence;
    const width = evidence.hi - evidence.lo;
    if (q90 - q10 > Math.max(60000, this.minRtt)) {
      lo = posterior.quantile(0.35);
      hi = posterior.quantile(0.65);
    } else if (width > evidenceTarget && q90 - q10 < half(width)) {
      // 가정만으로 좁혀진 상태: 양쪽 바깥을 직접 찔러 실제로 그런지 확인합니다.
      const edge =
        evidence.hi - q90 > q10 - evidence.lo ? q90 + 4000 : q10 - 4000;
      lo = hi = Math.min(Math.max(edge, evidence.lo + 1000), evidence.hi - 1000);
    }
    const k = Math.ceil((earliest + lo) / SECOND);
    return Math.max(earliest, k * SECOND - hi);
  }

  converged({ target, evidenceTarget }) {
    if (this.probes.length < 4 || !this.hasTicked) return false;
    const { posterior, evidence } = this;
    return (
      posterior.quantile(0.9) - posterior.quantile(0.1) <= target &&
      evidence.hi - evidence.lo <= evidenceTarget
    );
  }

  estimate() {
    const bounds = consensus(this.probes.map(clockBounds));
    if (!bounds) return null;
    const { posterior, minRtt, network } = this;
    const stamp = posterior.quantile(0.5);
    const halfWidth = half(posterior.quantile(0.9) - posterior.quantile(0.1));
    const offset = stamp - this.processing - half(network);
    const maxError = Math.max(bounds.hi - offset, offset - bounds.lo);
    const agree = this.probes.filter((p) => {
      const slack = 3000 + rtt(p) - minRtt;
      const { lo, hi } = arrivalBounds(p);
      return stamp >= lo - slack && stamp <= hi + slack;
    }).length;
    return {
      offset,
      error: Math.min(
        halfWidth + Math.round(network * 0.16) + 1000,
        Math.max(maxError, 1000),
      ),
      maxError: Math.max(maxError, halfWidth),
      // 가정 없이 측정값만으로 초가 바뀌는 순간을 가둔 폭.
      bracket: this.evidence.hi - this.evidence.lo,
      agreement: agree / this.probes.length,
      samples: this.probes.length,
    };
  }
}

module.exports = { BoundaryEstimator, consensus };
