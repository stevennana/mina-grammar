# 로컬 빌드 개발자 가이드

## 준비

macOS에서 Swift 6 이상과 macOS SDK가 필요합니다. 설치본 검증 환경은 Apple Silicon, macOS 15.6.1, Swift 6.1.2입니다. 패키지에 선언한 최소 버전은 macOS 13이며 해당 OS의 설치 검증은 남아 있습니다. 도구가 없다면 `xcode-select --install`로 Command Line Tools를 설치하세요.

```sh
swift --version
xcrun --show-sdk-path
git clone https://github.com/stevennana/mina-grammary.git
cd mina-grammary
./scripts/build-app.sh
.build/LightGrammar.app/Contents/MacOS/LightGrammar
```

빌드 스크립트는 SwiftPM release 실행 파일로 메뉴 막대 앱 번들을 구성하고 서명을 검증합니다. 기본 앱 파일명은 `LightGrammar.app`, 화면 표시명은 **Light Grammar**입니다. `--settings`로 설정 창, `--compose`로 직접 입력창을 열 수 있습니다. 다른 빌드로 교체할 때는 실행 중인 앱을 메뉴에서 먼저 종료하세요.

## 원하는 앱 이름으로 빌드

`APP_NAME`에는 확장자를 제외한 이름을 지정합니다. 아래처럼 큰따옴표로 묶으면 공백과 아포스트로피를 그대로 사용할 수 있습니다.

```sh
APP_NAME="Steven's Grammar" ./scripts/build-app.sh
".build/Steven's Grammar.app/Contents/MacOS/LightGrammar" --settings
```

DMG를 만들 때도 같은 값을 전달합니다. 패키징 스크립트가 앱을 다시 빌드합니다.

```sh
APP_NAME="Steven's Grammar" ./scripts/package-dmg.sh --local
(cd .build/releases && shasum -a 256 -c "Steven's Grammar-0.0.8.dmg.sha256")
```

| 항목 | 위 예시의 결과 |
|---|---|
| 앱 번들 | `.build/Steven's Grammar.app` |
| Finder 표시명·설정 창 | `Steven's Grammar` · `Steven's Grammar 설정` |
| 설치 파일 | `.build/releases/Steven's Grammar-0.0.8.dmg` |
| 마운트된 볼륨 | `Steven's Grammar 0.0.8` |
| DMG 안의 항목 | `Steven's Grammar.app`와 `Applications` 바로가기 |

이 옵션은 같은 앱의 로컬 표시 이름을 바꿉니다. 번들 ID `com.stevennana.LightGrammar`, 내부 실행 파일 `LightGrammar`, 설정과 키체인 서비스는 기본 빌드와 공유합니다. 두 이름의 빌드를 번갈아 쓸 때는 한 번에 하나만 실행하고, 설치 후 손쉬운 사용 권한을 확인하세요. 슬래시·콜론·제어 문자는 이름에 사용할 수 없습니다.

## 패키징과 설치 확인

```sh
./scripts/package-dmg.sh --local
(cd .build/releases && shasum -a 256 -c LightGrammar-0.0.8.dmg.sha256)
```

DMG에서 앱을 Applications로 복사하고, 이미지를 추출한 뒤 **설치된 앱**으로 확인합니다.

```sh
codesign --verify --strict "/Applications/Steven's Grammar.app"
"/Applications/Steven's Grammar.app/Contents/MacOS/LightGrammar" --accessibility-status
```

로컬 서명에는 유료 멤버십이 필요하지 않습니다. 위의 서명 검증은 로컬 번들의 무결성을 확인합니다. 배포 서명 경로는 Developer ID 인증서와 notarytool 키체인 프로필을 준비한 뒤 `SIGN_IDENTITY`, `NOTARY_PROFILE`을 지정하고 `./scripts/package-dmg.sh`를 실행합니다. 버전은 [VERSION](../VERSION), 빌드 번호는 `BUILD_NUMBER`(기본 1)에서 가져옵니다.

## 공급자 설정과 테스트

- Anthropic은 셸의 `ANTHROPIC_API_KEY`, `ANTHROPIC_BASE_URL`, 선택적 `ANTHROPIC_MODEL`을 지원합니다. 기본 주소는 `https://api.anthropic.com`입니다.
- OpenAI 호환 연결은 설정에서 선택합니다. 셸의 `LLM_BASE`와 `MODEL`은 초기값을 제공하며, 동일 엔드포인트의 `TOKEN`을 인증에 사용할 수 있습니다. 셸 변수로 시험할 때는 같은 셸에서 번들 내부 실행 파일을 시작하세요.
- API 연결 없이 오류 복구를 확인하려면 실행 인자 `-provider examples -exampleFailFirst YES`를 사용합니다. TextEdit에서 `I just wanted to ask if you could share the draft.`를 선택해 다듬기를 누른 뒤 재시도하세요.

```sh
swift test --disable-xctest
# 실제 공급자에 합성 입력을 보내는 선택 시험
LIGHT_GRAMMAR_LIVE_TEST=1 swift test --disable-xctest --filter liveProvider
LIGHT_GRAMMAR_OPENROUTER_TEST=1 swift test --disable-xctest --filter liveOpenRouterModelsAndCorrection
```

UI E2E와 벤치마크는 로그인된 Mac에서 실행합니다. 실행 중인 앱을 종료하고 드라이버와 앱에 손쉬운 사용 권한을 부여합니다. 드라이버가 연 임시 시험 문서를 활성 상태로 두세요. 앱 경로는 아래처럼 바꿀 수 있습니다.

```sh
app="/Applications/Steven's Grammar.app"
./scripts/test-editors.sh "$app"
# 실제 AI 연결로 Safari 시험 문장 한 건 전송
./scripts/test-editors.sh "$app" --live
swift scripts/benchmark-popup.swift "$app" 100
swift scripts/benchmark-popup.swift "$app" 100 --polling
```

E2E는 Safari 추천·복사, 보호 입력 제외, TextEdit 부분 교체와 Undo를 검사합니다. 벤치마크는 알림·폴링 경로별 p50·p95·최댓값을 JSON으로 출력합니다. 성능 목표 초과나 표본 누락의 종료 코드는 2, 실행 오류는 1입니다. [성능 기준선](popup-performance-0.0.7.md) · [최신 편집기 검증 결과](safari-e2e-0.0.8.md)

[아키텍처](development-design.md) · [AI 에이전트 작업 지침](../agent.md) · [README](../README.md)
