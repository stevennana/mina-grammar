# Light Grammar

Light Grammar는 macOS 메뉴 막대에서 실행되는 AI 글쓰기 앱입니다. 편집 중인 문장 옆의 버튼을 눌러 한국어를 영어로 번역하거나 영어 문법을 교정하고 표현을 다듬습니다. 추천을 요청할 때 선택한 문장과 지시문을 설정된 AI 서버로 보냅니다.

**현재 버전 0.0.8** · macOS 15.6.1 Apple Silicon에서 설치본 검증 · 로컬 서명 DMG

| 문서 | 대상 |
|---|---|
| [사용자 가이드](docs/user-guide.md) | 앱 설치, AI 연결, 문체와 편집기 설정, 단축키, 오류 로그 저장 |
| [개발자 가이드](docs/developer-guide.md) | 소스에서 앱 빌드, 커스텀 이름으로 DMG 생성, 설치본 E2E와 성능 측정 |
| [AI 코딩 에이전트 가이드](agent.md) | 레이어별 변경 범위, 편집기 지원 판정, 작업 검증 방법 |

## 사용 흐름

1. 메뉴 막대의 **Aa → 설정 → AI 연결**에서 Claude 또는 OpenAI 호환 서버와 모델을 선택합니다. OpenRouter 등 모델 목록을 제공하는 서버에서는 모델을 검색해 선택할 수 있습니다.
2. **편집기** 탭에서 손쉬운 사용 권한을 요청합니다. **문체** 탭에서는 고객 지원·업무 메일·친구 문체를 수정하거나 앱별 기본값을 지정합니다.
3. TextEdit에서 문장 옆 버튼을 누르고 제안을 확인합니다. **적용 ⇥**가 보이면 Tab 한 번으로 교체하고 ⌘Z로 복원합니다. 복사 전용 결과에는 우상단에 **C**가 표시됩니다.

## 편집기 지원

| 편집기 | 설치본에서 확인한 범위 |
|---|---|
| TextEdit 일반 텍스트 | 문장 감지, 추천·복사, 부분 교체, Tab 적용과 한 번의 Undo |
| Safari 일반 HTML 입력란과 기본 서식 입력란 | 문장 옆 추천·복사, 스크롤 추적과 팝업 종료. Tab은 브라우저의 기본 동작을 수행 |
| Chrome / Visual Studio Code | 격리된 시험 환경에서 조건부 추천·복사 관찰. 일반 실행과 직접 적용은 후속 검증 대상 |

앱·버전·입력 형식에 따른 한계와 재검토 조건은 [편집기 지원 대장](docs/editor-support-register.md)과 [Safari 설치본 회귀 결과](docs/safari-e2e-0.0.8.md)에 기록합니다.

## 로컬에서 시작하기

Swift 6 도구가 설치된 Mac에서 실행합니다.

```sh
git clone https://github.com/stevennana/mina-grammary.git
cd mina-grammary
./scripts/package-dmg.sh --local
```

기본 설치 파일은 `.build/releases/LightGrammar-0.0.8.dmg`입니다. 원하는 앱 이름으로 만드는 예시는 다음과 같습니다.

```sh
APP_NAME="Steven's Grammar" ./scripts/package-dmg.sh --local
```

현재 배포 단계는 로컬 테스트입니다. Developer ID 서명·공증과 공개 배포는 후속 단계입니다. [빌드·설치 상세 절차](docs/developer-guide.md)

## 설계와 진행 상황

- [개발 설계와 레이어 아키텍처](docs/development-design.md) · [개발 로드맵](docs/development-roadmap.md)
- [팝업 수명주기](docs/popup-lifecycle.md) · [반응 시간 측정](docs/popup-performance-0.0.7.md)
- [문체와 앱별 기본값](docs/writing-style-profiles.md) · [오류 보고와 진단 로그](docs/error-reporting.md)
- [편집기 호환성 실측](docs/editor-e2e-feasibility.md) · [편집기 확장 계획](docs/editor-expansion-plan.md)
