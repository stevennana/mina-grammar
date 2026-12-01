# Light Grammar

macOS 편집기에서 문장 옆 버튼을 눌러 한국어를 영어로 번역하거나 영어를 교정·다듬는 메뉴 막대 앱입니다. AI 공급자는 교체할 수 있으며 Anthropic Messages와 OpenAI 호환 Chat Completions를 지원합니다.

## 0.0.8 로컬 테스트용 DMG

`./scripts/package-dmg.sh --local`을 실행하면 `.build/releases/LightGrammar-0.0.8.dmg`와 SHA-256 파일이 생성됩니다. DMG에서 LightGrammar를 Applications로 복사한 뒤 이미지를 추출하고 앱을 실행합니다. 이 버전은 Apple Silicon에서 검증한 로컬 서명 빌드이며 Apple 공증은 후속 릴리스에서 진행합니다.

## 개발 빌드 실행

Swift 6 도구와 macOS 13 이상을 대상으로 합니다. 이 개발 빌드는 macOS 15.6.1, Apple Silicon, Swift 6.1.2에서 빌드했습니다. 저장소 루트에서 다음을 실행합니다.

```sh
./scripts/build-app.sh
.build/LightGrammar.app/Contents/MacOS/LightGrammar
```

터미널에서 실행하면 셸에 export한 `ANTHROPIC_API_KEY`와 `ANTHROPIC_BASE_URL`을 상속합니다. 기본 URL은 `https://api.anthropic.com`이며 기본 모델은 `claude-haiku-4-5-20251001`입니다. 다른 모델은 `ANTHROPIC_MODEL`로 지정합니다. URL은 HTTPS 기본 주소이며 앱이 `v1/messages`를 덧붙입니다. Finder에서 실행할 때는 **Aa → 설정… → AI 연결**에서 공급자를 선택합니다.

- **OpenAI 호환 API**는 Base URL(예: `https://api.openai.com/v1`), 모델 ID, API 키를 입력합니다. 앱은 Chat Completions 요청에 Bearer 인증을 사용합니다. 설정의 **모델 목록…**에서 서버가 제공하는 ID를 검색하거나 직접 입력할 수 있습니다. 로컬 서버에는 루프백 HTTP 주소도 사용할 수 있습니다.
- 터미널에서 실행한 앱은 OpenAI 호환 연결의 초기값으로 `LLM_BASE`와 `MODEL`을 사용합니다. 입력한 키와 저장된 키가 없으면 같은 엔드포인트의 `TOKEN`을 사용합니다. Finder에서 실행하려면 설정의 API 키 입력란에 키를 저장하세요.
- **Claude API**는 모델 ID와 API 키를 사용합니다. **Claude 환경 변수**, **로컬 예제**도 같은 창에서 선택할 수 있습니다.
- API 키는 macOS 키체인에 보관합니다. 같은 연결을 편집할 때는 키 입력란을 비워 기존 키를 유지할 수 있습니다. OpenAI 호환 서버 주소를 변경하면 해당 주소에 맞는 키를 사용합니다.


1. 메뉴 막대의 **Aa → 직접 입력…**에서 문장을 입력하면 권한 설정 전에도 추천과 복사를 사용해 볼 수 있습니다.
2. 다른 앱의 문장을 감지하려면 **Aa → 설정… → 편집기 → 권한 요청**을 누르고 시스템 설정에서 Light Grammar에 권한을 부여합니다.
3. TextEdit에서 한글 문장을 입력하고 잠시 멈추거나 영어 문장을 선택합니다. 문장 옆 버튼을 누르면 제안이 열립니다. 교정·다듬기·영어로 모드를 바꿀 수 있습니다. 자동 버튼이 나타나지 않으면 **Aa → 현재 문장 확인**을 사용합니다.
4. TextEdit에서 추천 결과에 **적용 ⇥**가 보이면 편집기에 커서를 둔 채 **Tab**을 한 번 눌러 현재 문장 또는 선택 범위만 교체합니다. ⌘Z로 되돌릴 수 있습니다. 커서를 다른 위치로 옮기면 Tab은 편집기의 기본 동작을 수행합니다. 다른 편집기에서는 결과를 **복사**해 사용할 수 있습니다. TextEdit 일반 텍스트에서 직접 적용, 줄바꿈 보존, 한 번의 실행 취소를 확인했습니다. Safari의 일반 HTML 입력란(textarea)과 기본 서식 입력란(contenteditable)은 추천·복사 경로를 검증했습니다. Safari에서 Tab은 브라우저의 기본 동작을 수행합니다.

키가 없는 기본 실행은 로컬 고정 예제를 사용합니다. **직접 입력…**에 `She have sent the report.` 또는 `금요일까지 초안 공유해 주실 수 있을까요?`를 입력해 볼 수 있습니다.

## 문체 프로필

**Aa → 설정 → 문체**에서 고객 지원·업무 메일·친구 문체를 선택하거나 새 지시문을 작성합니다. 전체 기본을 고른 뒤 **앱별 문체 추가…**로 특정 앱에 다른 문체를 지정하고 저장합니다. 직접 입력은 전체 기본을 사용합니다. 추천 카드에 실제 적용된 문체가 표시됩니다. 처음 설치하거나 이전 버전에서 업데이트하면 기존 문체를 사용합니다.

## 오류 진단

오류 팝업의 **상세 정보…**에서 오류 코드와 사건 ID를 복사하거나 **이 오류 로그 저장…**으로 JSONL 파일을 저장합니다. 팝업을 닫은 후에는 **Aa → 설정 → 진단**에서 사건을 선택하세요. 같은 추천 요청의 재시도 성공도 해당 작업에 포함됩니다. **기간별 로그 저장…**은 최근 24시간 또는 보관된 전체 기록을 내보냅니다.

로컬 보관 한도는 7일·3 MiB이며 진단 탭에서 파일 기록을 끄거나 삭제할 수 있습니다. 내보낸 파일에는 앱 버전, 환경 요약, 시각, 단계, 오류 코드 및 시도 정보가 포함됩니다. 원문·제안·지시문·키·서버 주소·문서 경로는 수집하지 않습니다. 비정상 종료 표식은 강제 종료로도 남을 수 있습니다.

## 테스트

```sh
swift test --disable-xctest
# 셸에 설정된 공급자에 합성 문장 세 개 전송
LIGHT_GRAMMAR_LIVE_TEST=1 swift test --disable-xctest --filter liveProvider
```

기본 테스트는 UTF-16 범위·한영 혼용, 요청 교체, 엔드포인트 검증을 다룹니다. 실제 연결 테스트는 영어 교정 결과와 번역·다듬기 결과의 기한·대상을 검사합니다.

오류 복구 UI는 실행 인자 `-provider examples -exampleFailFirst YES`로 재현할 수 있습니다. TextEdit에서 `I just wanted to ask if you could share the draft.`를 선택하고 다듬기를 누르면 첫 요청이 실패합니다. 같은 위치에서 다시 시도하면 예제 제안이 표시됩니다.

## 설치본 편집기 회귀

Light Grammar를 종료한 뒤 아래 명령을 실행합니다. 드라이버와 앱에 손쉬운 사용 권한이 필요합니다. 드라이버가 생성한 Safari 시험 탭·TextEdit 문서를 활성 상태로 두세요. 로컬 예제 모드는 실패·지연 응답을 재현하고, 각 실행의 JSON 결과와 종료 코드로 통과 여부를 확인할 수 있습니다.

```sh
./scripts/test-editors.sh /Applications/LightGrammar.app
# 선택한 실제 공급자에 합성 한국어 문장 1건을 전송
./scripts/test-editors.sh /Applications/LightGrammar.app --live
```

기본 시험은 추천 복사 값을 대조한 뒤 기존 클립보드를 복구합니다. TextEdit Tab 회귀는 보안 입력이 활성화된 동안 실행할 수 없으므로 비밀번호 필드에서 포커스를 이동한 뒤 시작합니다. [지원 범위와 측정 결과](docs/safari-e2e-0.0.8.md)

## 팝업 성능 측정

현재 실행 중인 Light Grammar를 종료한 뒤 다음 명령을 실행합니다. 측정 도구가 임시 TextEdit 일반 텍스트 문서와 로컬 예제 공급자를 사용합니다. 측정 중에는 해당 문서를 활성 상태로 둡니다. 실행 도구와 앱 모두 손쉬운 사용 권한이 필요합니다.

```sh
swift scripts/benchmark-popup.swift /Applications/LightGrammar.app 100
swift scripts/benchmark-popup.swift /Applications/LightGrammar.app 100 --polling
```

각 실행은 분석 시작, 버튼 누르기, 편집 위치 이탈과 실제 화면 창 목록 변화를 단조 시계로 연결해 p50·p95·최댓값을 출력합니다. 두 번째 명령은 시험 프로세스에서 편집기 알림을 끄고 폴링 경로를 재현합니다. 시스템 권한을 변경하지 않습니다. 기준 초과나 누락은 종료 코드 2, 실행 오류는 1입니다.

## 프로젝트 문서

- [편집기별 개발 목표·한계·지원 판정 이력](docs/editor-support-register.md)

- [Safari·Chrome·VS Code 개발 및 E2E 확장 계획](docs/editor-expansion-plan.md)

- [오류 안내와 진단 로그 내보내기 설계](docs/error-reporting.md)

- [문체 지시문과 앱별 기본값 설계](docs/writing-style-profiles.md)

- [0.0.7 성능 측정과 설치본 회귀 결과](docs/popup-performance-0.0.7.md)
- [개발 설계서](docs/development-design.md)
- [현재 기준과 다음 개발 대상](docs/development-roadmap.md#현재-기준과-다음-개발-대상)
- [팝업 수명주기 설계](docs/popup-lifecycle.md)
- [단계별 개발 목표와 테스트 계획](docs/development-roadmap.md)

레이어별 구현은 `Sources/`, 테스트는 `Tests/`에서 관리합니다. 현재 번들은 로컬 개발용 서명을 사용합니다. 정식 배포는 [로드맵 6단계](docs/development-roadmap.md)에 따릅니다.
