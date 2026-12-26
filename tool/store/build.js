// 스토어와 README에 쓰는 그림을 만듭니다.
//
//   SHOT_DIR=/tmp/shots SHOT_RATIO=3 flutter test --enable-impeller test/store
//   node tool/store/build.js /tmp/shots
//
// playwright가 설치되어 있어야 합니다. 결과는 doc/에 놓입니다.
const { chromium } = require('playwright');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const shots = path.resolve(process.argv[2] ?? process.env.SHOT_DIR ?? '.');
const out = path.resolve(__dirname, '../../doc');
const shot = (name) => pathToFileURL(path.join(shots, `${name}.png`)).href;

const PHONE = { size: [440, 956], radius: 58, bezel: 12 };

// 휴대폰 여섯 장. 화면 속 지평선과 배경의 지평선이 같은 높이라 선 하나가 여섯 장을
// 가로지르고, 뒤로 갈수록 날이 밝습니다.
const W = 440, H = 956, scale = 344 / 440, top = 246;
const line = top + 956 * .62 * scale;
const phone = (o) => ({ ...PHONE, x: (W - 344) / 2, y: top, w: 344, ...o });
const panels = [
  {
    title: '해가 선에 닿는 순간,\n누르세요',
    note: '서버 시계와 네트워크, 손끝의 버릇까지 계산한 박자',
    devices: [phone({ src: shot('store-phone/count-3'), status: 'light' })],
  },
  {
    title: '서버 시계를\n1000분의 1초까지',
    note: '초가 바뀌는 순간을 찾아 예매처 시계를 직접 재요',
    devices: [phone({ src: shot('store-phone/sync'), status: 'light' })],
  },
  {
    title: '공지를 붙여넣으면\n티켓이 돼요',
    note: '날짜와 시각, 예매처를 알아서 찾아 채워요',
    devices: [phone({ src: shot('store-phone/paste'), status: 'light' })],
  },
  {
    title: '예매 페이지 위에\n작은 창으로',
    note: '다른 앱으로 넘어가도 박자가 끊기지 않아요',
    devices: [phone({ shop: true, status: 'dark' })],
    floats: [{ src: shot('store-pip/count-5'), x: 92, y: line - 166.5 * .8, w: 296, h: 166.5, radius: 22 }],
  },
  {
    title: '대기열도 좌석도\n미리 겪어 보고',
    note: '보안문자부터 좌석 확정까지 진짜처럼 연습해요',
    devices: [phone({ src: shot('store-phone/seat'), status: 'light' })],
  },
  {
    title: '빛이 차오르면\n지금이에요',
    note: '소리와 진동, 화면이 한순간에 열려요',
    ink: true,
    flood: [.9, 1],
    devices: [phone({ src: shot('store-phone/go'), status: 'dark' })],
  },
  {
    title: '잡은 표는\n해가 떠요',
    note: '뜯은 티켓이 티켓북에 한 권으로 쌓여요',
    ink: true,
    flood: [1, .8],
    stubs: [
      { src: shot('store-stub/s5'), x: 138, y: line - 296, w: 352, turn: 13 },
      { src: shot('store-stub/s2'), x: -50, y: line - 306, w: 352, turn: -12 },
      { src: shot('store-stub/s1'), x: 10, y: line - 338, w: 420, turn: 1.5 },
    ],
  },
];

const energy = (i) => .42 + .52 * i / panels.length;
const jobs = panels.map((p, i) => ({
  file: `store-${i + 1}.jpg`,
  scale: 3,
  w: W,
  h: H,
  sky: {
    line,
    from: i / panels.length,
    to: (i + 1) / panels.length,
    energy: [energy(i), energy(i + 1)],
    flood: p.flood ?? [0, 0],
  },
  words: [{ title: p.title, note: p.note, ink: p.ink, size: 41, noteSize: 17.5, x: 34, y: 74, w: W - 56 }],
  devices: p.devices,
  floats: p.floats,
  stubs: p.stubs,
}));

// 화면 속 지평선의 높이(pt). lib/app/ui/live/live_geometry.dart와 같은 계산입니다.
const DEVICES = {
  phone: { ...PHONE, src: 'store-phone/count-4', line: 956 * .62, status: 'light' },
  tablet: { src: 'tablet/stage', size: [1194, 834], line: 834 * .70, radius: 30, bezel: 26 },
  duoOpen: { src: 'duo-open/stage', size: [951, 669], line: 669 * .70, radius: 40, bezel: 14 },
  duoHalf: { src: 'duo-half/stage', size: [951, 669], line: 669 * .68, radius: 40, bezel: 14, fold: { axis: 'column', at: 475.5, tilt: [24, -24], shade: [.16, .3] } },
  foldTent: { src: 'fold-tent/stage', size: [750, 832], line: 415, radius: 26, bezel: 14, fold: { axis: 'row', at: 416, tilt: [12, 58], shade: [.18, .5] } },
  flipTent: { src: 'flip-tent/stage', size: [393, 930], line: 464, radius: 40, bezel: 12, fold: { axis: 'row', at: 465, tilt: [12, 58], shade: [.18, .5] } },
};

/// 기기를 지평선에 맞춰 세웁니다.
const stand = (name, x, w, lineY) => {
  const { src, ...d } = DEVICES[name];
  return { ...d, src: shot(src), x, w, y: lineY - d.line * w / d.size[0] };
};

// 아이패드.
jobs.push({
  file: 'store-ipad-1.jpg', scale: 2, w: 1032, h: 1376,
  sky: { line: 448 + 860.7 * 720 / 1032, energy: [.5, .82] },
  words: [{ title: '넓게 펴 두고,\n한눈에', note: '오픈 목록과 카운트다운을 나란히 두고 기다려요', size: 78, noteSize: 29, x: 92, y: 92, w: 900 }],
  devices: [{ src: shot('store-pad/home'), size: [1032, 1376], radius: 34, bezel: 24, x: 156, y: 448, w: 720 }],
});

// README. 서로 다른 기기가 같은 지평선 위에 섭니다.
jobs.push({
  file: 'hero.jpg', scale: 2, w: 1280, h: 680,
  sky: { line: 446, energy: [.5, .86], dome: .2 },
  words: [{ title: '오픈의 순간을\n손끝으로', note: '티켓팅과 수강신청을 위한 정밀 시계', size: 60, noteSize: 22, x: 76, y: 176, w: 460 }],
  devices: [stand('duoOpen', 796, 410, 446), stand('phone', 508, 244, 446)],
});
jobs.push({
  file: 'devices.jpg', scale: 2, w: 1280, h: 460,
  sky: { line: 292, energy: [.45, .8] },
  devices: [
    stand('tablet', 54, 392, 292),
    stand('duoHalf', 508, 320, 292),
    stand('foldTent', 894, 206, 292),
    stand('flipTent', 1146, 92, 292),
  ],
});

(async () => {
  const only = process.argv[3];
  const browser = await chromium.launch({ args: ['--allow-file-access-from-files', '--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist'] });
  for (const { file, scale, ...job } of jobs) {
    if (only && !file.includes(only)) continue;
    const page = await browser.newPage({ viewport: { width: job.w, height: job.h }, deviceScaleFactor: scale });
    page.on('console', (m) => console.log(m.text()));
    page.on('pageerror', (e) => console.error(file, e.message));
    await page.goto(pathToFileURL(path.join(__dirname, 'page.html')).href);
    await page.evaluate((o) => draw(o), job);
    await page.screenshot({ path: path.join(out, file), quality: 92 });
    await page.close();
    console.log(file);
  }
  await browser.close();
})();
