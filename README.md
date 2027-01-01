<p align="center">
  <img src="doc/hero.jpg" alt="여러 기기 위로 하나의 지평선이 이어지고, 작은 해가 선 위에서 튀는 올클러의 카운트다운 화면" />
</p>

# 올클러

티켓팅과 수강신청의 **열리는 순간**을 맞춰 주는 앱입니다.

예매 서버의 시계를 몇 밀리초까지 직접 재고, 네트워크와 손끝의 버릇까지 계산해서, 눌러야 할 순간을 해가 지평선에 닿는 박자로 알려줍니다. 숫자가 바뀐 것을 보고 누르면 이미 0.3초가 늦지만, 박자는 미리 탈 수 있습니다.

[![App Store](https://img.shields.io/badge/App_Store-0D96F6?style=for-the-badge&logo=app-store&logoColor=white)](https://apps.apple.com/kr/app/id6711347479)
[![Google Play](https://img.shields.io/badge/Google%20Play-414141?logo=googleplay&logoColor=fff&style=for-the-badge)](https://play.google.com/store/apps/details?id=com.jungwuk.allclearer)

<p align="center">
  <img src="doc/store-1.jpg" width="19%" alt="마지막 3초의 카운트다운" />
  <img src="doc/store-2.jpg" width="19%" alt="서버 시계를 잰 결과" />
  <img src="doc/store-3.jpg" width="19%" alt="공지를 붙여넣어 만든 티켓" />
  <img src="doc/store-4.jpg" width="19%" alt="예매 페이지 위에 뜬 작은 창" />
  <img src="doc/store-6.jpg" width="19%" alt="열리는 순간" />
</p>

## 이렇게 씁니다

1. **공지를 복사해 붙여넣습니다.** 날짜와 시각, 예매처를 알아서 찾아 티켓을 만듭니다. 메시지 한 줄이든 예매처 화면 전체든 괜찮습니다. 선예매와 일반예매를 다른 곳에서 팔면 고른 쪽의 예매처를 따라갑니다. Android에서는 복사할 것도 없이, 글을 골라 올클러로 공유하면 됩니다.
2. **미리 연습합니다.** 손끝의 버릇을 재고, 대기열부터 좌석까지 한 번 겪어 봅니다.
3. **예매 페이지를 엽니다.** 카운트다운이 작은 창으로 따라옵니다.
4. **해가 선에 닿을 때 누릅니다.**

## 무엇이 들어 있나

**정확함**

- 서버의 초가 바뀌는 순간을 찾아 재는 시계. 답을 아는 모의 서버로 시험하면 와이파이 조건에서 절반은 1.5ms, 열에 아홉은 3.5ms 안에 듭니다.
- 한국 표준시와 견줘 믿을 수 없는 서버 시계를 가려냅니다.
- 너무 이르거나 늦을 때의 손해를 견줘 가장 유리한 순간을 고르는 **골든 타이밍**. 버튼이 저절로 켜지는 곳과 새로고침해야 열리는 곳을 나눠 계산합니다.
- 귀에 닿는 순간까지 맞춘 소리, 네이티브로 예약한 진동, 두 프레임 앞서 그리는 화면.

**오픈 전부터 뒤까지**

- 공지 붙여넣기, 다른 앱에서 공유로 보내기(Android), 오픈 준비 목록, 남은 시간을 세는 알림
- 손끝 맞추기 · 좌석 잡기 · 대기열부터 좌석까지 이어지는 실전 리허설. 보안문자는 나오는 공연일 때만
- 와이파이와 셀룰러 중 빠른 쪽을 알려주는 연결 점검
- 예매 페이지 위에 뜨는 작은 창(PiP): Android, iOS, 웹
- 뜯은 표를 모으는 티켓북, 놓친 표의 취소표 재도전
- 함께 갈 사람에게 보내면 그대로 티켓이 되는 공유

**어떤 화면에서도**

<p align="center">
  <img src="doc/devices.jpg" alt="아이패드, 반쯤 접은 iPhone Duo, 세워 둔 갤럭시 폴드와 플립 위로 이어지는 하나의 지평선" />
</p>

- iPhone, iPad, iPhone Duo, 갤럭시 폴드와 플립, 웹, macOS, Windows, Linux
- 반쯤 접어 세우면 접힌 자리가 그대로 지평선이 됩니다.
- 펼친 폴드와 갤럭시 탭에서는 화면을 나눠, 카운트다운 바로 옆에 예매 페이지를 띄울 수 있습니다(Android 12L 이상).

대신 눌러 주는 기능은 없습니다.

어떻게 재고 얼마나 틀리는지는 [정밀도 문서](doc/PRECISION.md)에, 화면을 이렇게 만든 까닭은 [디자인 문서](doc/DESIGN.md)에 적었습니다.

## 개발하기

Flutter 3.50 이상이 필요합니다. iOS와 macOS는 Swift Package Manager만 쓰므로 CocoaPods가 필요 없습니다.

### 저장소에 없는 파일

비공개 값이 든 파일은 저장소에 올리지 않습니다. 빌드하기 전에 직접 넣어야 합니다.

| 파일 | 내용 |
| --- | --- |
| `lib/firebase_options.dart` | `flutterfire configure`로 만듭니다 |
| `lib/app/privates/my_ad_unit_ids.dart` | `AdUnitIds`를 구현한 `MyAdUnitIds` |
| `lib/app/privates/firebase_function_helper.dart` | 중계 함수의 주소를 돌려주는 `FirebaseFunctionHelper` |
| `android/app/google-services.json` | 없으면 Firebase 없이 빌드됩니다 |
| `ios/Runner/GoogleService-Info.plist` | Firebase 콘솔에서 받습니다. 없으면 iOS 빌드가 멈춥니다 |
| `android/key.properties` | 스토어에 올릴 때만. 없으면 디버그 키로 서명합니다 |

<details>
<summary>먼저 띄워 보기만 할 때 쓰는 두 파일</summary>

```dart
// lib/app/privates/my_ad_unit_ids.dart — 구글의 시험용 광고
import '../services/ad_service.dart';

class MyAdUnitIds extends AdUnitIds {
  @override
  String getAppOpenAdId() => 'ca-app-pub-3940256099942544/9257395921';
}
```

```dart
// lib/app/privates/firebase_function_helper.dart — 내 컴퓨터에서 띄운 중계 함수
class FirebaseFunctionHelper {
  String get baseUrl => 'http://localhost:8787/getServerTime';
}
```

</details>

### 실행과 시험

```bash
flutter pub get
flutter run

flutter analyze
flutter test                       # 단위 시험과 화면 훑기
DEVICE=duo-half flutter test test/ui   # 다른 기기 모양으로 훑기
```

`DEVICE`에는 `phone`, `small`, `buttons`, `buttons-side`, `landscape`, `tablet`, `tablet-tall`, `duo-closed`, `duo-open`, `duo-half`, `fold-open`, `fold-tent`, `fold-book`, `flip-tent`를 쓸 수 있습니다. `TEXT=1.5`를 주면 기기에서 글자를 키운 모습으로 훑고, `SHOT_DIR`을 주면 화면마다 사진을 남깁니다.

`ios/`, `macos/`, `pubspec`가 바뀌면 GitHub Actions가 iOS와 macOS를 서명 없이 빌드해 봅니다(`.github/workflows/apple.yml`). 비공개 파일 자리는 가짜 값으로 채웁니다.

### 스토어에 올리기 전에

```bash
flutter build appbundle            # Android
flutter build ipa                  # iOS
flutter run --release              # 올리기 전에 실제 기기에서 한 번
```

릴리스 빌드는 쓰지 않는다고 본 코드와 그림을 지웁니다. 그래서 개발할 때는 멀쩡하던 앱이 릴리스에서만 죽거나 알림을 띄우지 못할 수 있습니다. 라이브러리를 올렸다면 꼭 `--release`로 열어 티켓을 하나 만들고, 알림이 오는지까지 확인하세요.

### 웹의 중계 함수

브라우저는 다른 사이트의 시각을 읽을 수 없어서 Firebase 함수가 대신 잽니다.

```bash
cd functions
npm install
npm test
npm run local                      # http://localhost:8787/getServerTime
firebase deploy --only functions   # 배포
```

### 다시 만들 수 있는 것들

| 명령 | 만드는 것 |
| --- | --- |
| `python3 tool/build_fonts.py` | 필요한 글자만 추린 글꼴과 아이콘 글꼴 |
| `python3 tool/build_icons.py` | 모든 플랫폼의 앱 아이콘 |
| `node tool/store/build.js <사진 폴더>` | 스토어와 이 문서의 그림 |
| `dart run tool/odds.dart` | 정밀도 문서의 비교표 |

### 구조

```
lib/app/
  core/time/     서버 시계 재기, 표준시 합의, 판정
  core/timing/   오픈 시각, 골든 타이밍, 손끝의 버릇
  core/cue/      마지막 10초의 악보와 소리 시간표
  core/parse/    공지 읽기
  data/          티켓, 설정, 예매처, 저장(1.x에서 옮겨 오기)
  live/          카운트다운 하나를 지휘하는 LiveSession
  platform/      소리 · 진동 · 음성 · 작은 창 · 공유받은 글
  services/      알림, 광고, 통계
  ui/            design(토큰, 유리, 배치) · widgets · 화면들
functions/       웹을 위한 중계 함수
shaders/         유리와 지평선
```

## 글꼴과 아이콘

[Pretendard](https://github.com/orioncactus/pretendard)와 [Roboto Flex](https://github.com/googlefonts/roboto-flex)는 SIL Open Font License 1.1([`OFL.txt`](assets/fonts/OFL.txt))을, [Phosphor Icons](https://phosphoricons.com)는 MIT License([`PHOSPHOR.txt`](assets/fonts/PHOSPHOR.txt))를 따릅니다.
