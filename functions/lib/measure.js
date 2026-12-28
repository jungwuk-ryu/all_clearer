"use strict";

const { BoundaryEstimator } = require("./estimator");
const { RelayError } = require("./error");

/** 경로를 바꿔도 나아지지 않는 실패. */
const HOPELESS = ["offline", "badUrl"];

const PLAN = {
  maxProbes: 14,
  maxWhenDoubtful: 20,
  maxFailures: 3,
  target: 16000,
  evidenceTarget: 30000,
};

/** 흐르는 시계는 한 초에 1초까지만 머뭅니다. 이보다 오래 그대로면 캐시된 응답입니다. */
const FROZEN = 2200000;

/** 마지막에 읽은 `Date`가 언제부터 얼마나 오래 되풀이되었는지. */
function repeat(probes) {
  if (!probes.length) return { since: 0, length: 0 };
  const last = probes.at(-1);
  const since = probes.find((p) => p.date === last.date).received;
  return { since, length: last.sent - since };
}

/** 측정 한 번을 처음부터 끝까지 진행합니다. 앱의 `boundary_sampler.dart`와 같습니다. */
async function sample({
  clock, prober, guesses, networkRtt, deadline, plan = PLAN, onStep = () => {},
}) {
  const estimator = new BoundaryEstimator(guesses, networkRtt);
  const steps = [];
  let failures = 0;
  let lastError = null;
  let late = false;
  for (;;) {
    const count = estimator.probes.length;
    if (count >= plan.maxProbes) {
      const doubtful = !estimator.hasTicked || estimator.estimate().agreement < 0.9;
      if (!doubtful || count >= plan.maxWhenDoubtful) break;
    }
    late = clock.now() > deadline;
    if (late || estimator.converged(plan)) break;
    try {
      await prober.prepare();
      let at = estimator.planNextSend(clock.now(), plan);
      // 1초 넘게 그대로라면 헛되이 더 묻지 않고, 틀림없이 알 수 있을 때 한 번만 묻습니다.
      const { since, length } = repeat(estimator.probes);
      if (length > 1000000) at = Math.max(at, since + FROZEN + 1000);
      late = at > deadline;
      if (late) break;
      estimator.add(await prober.send(at));
      failures = 0;
    } catch (error) {
      if (["noDate", "staleDate"].includes(error.reason)) throw error;
      lastError = error;
      if (++failures >= plan.maxFailures) break;
      continue;
    }
    if (repeat(estimator.probes).length > FROZEN) throw new RelayError("staleDate");
    steps.push(estimator.estimate().error);
    onStep(estimator);
  }
  if (!estimator.hasTicked) {
    throw failures ? lastError : new RelayError(late ? "timeout" : "staleDate");
  }
  return { estimate: estimator.estimate(), steps };
}

/**
 * 사이트의 시계를 잽니다.
 *
 * 연결 하나로 재고 표준시와 맞으면 거기서 끝냅니다. 어긋나 보일 때만 연결을 둘 더
 * 맺어 나란히 재서, 서버 한 대의 문제인지 사이트 전체가 그런지 확인합니다.
 *
 * @param {{clock, connect: (path: string) => object, networkRtt: number|null}} site
 * @param {(progress: {requests: number, errorMs: number, rttMs: number, readings?: object[]}) => void} onProgress
 */
async function measure({ clock, connect, networkRtt }, onProgress = () => {}) {
  const deadline = clock.now() + 15000000;
  const standard = { offset: clock.wallOffset, error: 2000 };
  const readings = [];
  const reading = new Map();
  const ms = (us) => Math.round(us) / 1000;
  const brief = (r) => ({
    offsetMs: ms(r.offset - standard.offset),
    errorMs: ms(r.error),
    maxErrorMs: ms(r.maxError),
    bracketMs: ms(r.bracket),
    samples: r.samples,
  });
  let progress = { requests: 0 };
  let best = Infinity;

  // 오픈이 코앞이면 앱은 끝까지 기다리지 않습니다. 믿을 만한 것을 읽었으면, 여기서
  // 그만둘 때 남는 결과를 매번 함께 보냅니다. 확인하던 중이어도 서버마다 시계가 다른지는
  // 거기까지로 가려집니다.
  const onStep = (estimator) => {
    const now = estimator.estimate();
    best = Math.min(best, now.error);
    progress = {
      requests: progress.requests + 1,
      errorMs: ms(best),
      rttMs: ms(estimator.minRtt),
    };
    if (estimator.hasTicked) reading.set(estimator, now);
    const known = [...readings, ...reading.values()];
    onProgress(known.length ? { ...progress, readings: known.map(brief) } : progress);
  };
  const once = async (path, options) => {
    const prober = connect(path);
    let mine = null;
    const step = (estimator) => onStep((mine = estimator));
    try {
      const result = await sample({
        clock, prober, networkRtt, deadline, onStep: step, ...options,
      });
      readings.push(result.estimate);
      return result;
    } finally {
      reading.delete(mine);
      prober.close?.();
    }
  };

  let first = null;
  let path = null;
  let lastError = null;
  for (const candidate of ["/favicon.ico", "/"]) {
    try {
      first = await once(candidate, { guesses: [standard] });
      path = candidate;
      break;
    } catch (error) {
      lastError = error;
      if (HOPELESS.includes(error.reason)) break;
      // 읽던 것이 시계가 아니었습니다. 앱도 들고 있던 것을 버리게 합니다.
      best = Infinity;
      if (progress.requests) onProgress({ ...progress, errorMs: 500 });
    }
  }
  if (!first) throw lastError;

  const { offset, error, maxError } = first.estimate;
  if (Math.abs(offset - standard.offset) > maxError + standard.error + 2000) {
    const again = () =>
      once(path, {
        plan: { ...PLAN, maxProbes: 9, target: 20000 },
        guesses: [
          { offset, error, weight: 0.4 },
          { ...standard, weight: 0.2 },
        ],
      });
    // 확인하는 측정이라 실패하면 있는 결과로 마무리합니다.
    await Promise.allSettled([again(), again()]);
  }

  return {
    readings: readings.map(brief),
    agreement: first.estimate.agreement,
    steps: first.steps.map(ms),
  };
}

module.exports = { measure, sample };
