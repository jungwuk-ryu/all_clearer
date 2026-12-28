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

/** 2초 넘게 지켜봤는데 `Date`가 한 번도 바뀌지 않았다면 캐시된 응답입니다. */
function looksFrozen(probes) {
  if (probes.length < 3) return false;
  const elapsed = probes.at(-1).sent - probes[0].received;
  return elapsed > 2200000 && new Set(probes.map((p) => p.date)).size === 1;
}

/** 측정 한 번을 처음부터 끝까지 진행합니다. 앱의 `boundary_sampler.dart`와 같습니다. */
async function sample({
  clock, prober, guesses, networkRtt, deadline, plan = PLAN, onStep = () => {},
}) {
  const estimator = new BoundaryEstimator(guesses, networkRtt);
  const steps = [];
  let failures = 0;
  let lastError = null;
  for (;;) {
    const count = estimator.probes.length;
    if (count >= plan.maxProbes) {
      const doubtful = estimator.estimate().agreement < 0.9;
      if (!doubtful || count >= plan.maxWhenDoubtful) break;
    }
    if (clock.now() > deadline || estimator.converged(plan)) break;
    try {
      await prober.prepare();
      const at = estimator.planNextSend(clock.now(), plan);
      if (at > deadline) break;
      estimator.add(await prober.send(at));
      failures = 0;
    } catch (error) {
      if (["noDate", "staleDate"].includes(error.reason)) throw error;
      lastError = error;
      if (++failures >= plan.maxFailures) break;
      continue;
    }
    if (looksFrozen(estimator.probes)) throw new RelayError("staleDate");
    steps.push(estimator.estimate().error);
    onStep(estimator);
  }
  if (!estimator.probes.length) throw lastError ?? new RelayError("timeout");
  return { estimate: estimator.estimate(), steps };
}

/**
 * 사이트의 시계를 잽니다.
 *
 * 연결 하나로 재고 표준시와 맞으면 거기서 끝냅니다. 어긋나 보일 때만 연결을 둘 더
 * 맺어 나란히 재서, 서버 한 대의 문제인지 사이트 전체가 그런지 확인합니다.
 *
 * @param {{clock, connect: (path: string) => object, networkRtt: number|null}} site
 * @param {(progress: {requests: number, errorMs: number, rttMs: number, readings: object[]}) => void} onProgress
 */
async function measure({ clock, connect, networkRtt }, onProgress = () => {}) {
  const deadline = clock.now() + 15000000;
  const standard = { offset: clock.wallOffset, error: 2000 };
  const readings = [];
  const ms = (us) => Math.round(us) / 1000;
  const brief = (r) => ({
    offsetMs: ms(r.offset - standard.offset),
    errorMs: ms(r.error),
    maxErrorMs: ms(r.maxError),
    bracketMs: ms(r.bracket),
    samples: r.samples,
  });
  let requests = 0;
  let best = Infinity;

  // 오픈이 코앞이면 앱은 끝까지 기다리지 않습니다. 여기서 그만두면 남는 결과를 매번
  // 함께 보냅니다.
  const onStep = (estimator) => {
    const now = estimator.estimate();
    best = Math.min(best, now.error);
    onProgress({
      requests: ++requests,
      errorMs: ms(best),
      rttMs: ms(estimator.minRtt),
      readings: (readings.length ? readings : [now]).map(brief),
    });
  };
  const once = async (path, options) => {
    const prober = connect(path);
    try {
      const result = await sample({ clock, prober, networkRtt, deadline, onStep, ...options });
      readings.push(result.estimate);
      return result;
    } finally {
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
