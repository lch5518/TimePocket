# Time Pocket 기여 가이드

## 커밋 컨벤션

Time Pocket은 Conventional Commits 방식의 `type(scope): summary` 형식을 사용합니다.

```text
feat(mac): add daily focus total to menu bar
```

`type`과 `scope`는 소문자로 작성하고, `:` 뒤 공백을 한 칸 둡니다. 제목은 영어 명령형으로 간결하게 작성합니다(권장 72자 이내, 마침표 생략).

### 커밋 유형

| Type | 용도 |
| --- | --- |
| `feat` | 사용자에게 보이는 새로운 기능 추가 |
| `fix` | 버그 수정 또는 의도한 동작 복구 |
| `refactor` | 기능 변화 없이 내부 코드 구조 개선 |
| `perf` | 성능 개선 |
| `style` | 동작에 영향 없는 코드 포맷·공백 수정 (UI 디자인 변경은 `feat` 또는 `fix`) |
| `docs` | 문서 및 가이드 수정 |
| `test` | 테스트 추가·수정 |
| `build` | 빌드 설정, 의존성 또는 패키징 변경 |
| `ci` | CI/CD 워크플로 변경 |
| `chore` | 릴리스 준비, 도구 및 저장소 유지보수 |
| `revert` | 이전 커밋 되돌리기 |

### Scope

| Scope | 대상 |
| --- | --- |
| `mac` | `mac/` — macOS 앱 |
| `mobile` | `mobile/` — iOS 및 Android 앱 |
| `preview` | `iphone-preview/` 및 모바일 테스트 스크립트 |
| `docs` | `docs/` — 제품 기획 및 디자인 문서 |
| `repo` | 저장소 루트, 공통 설정·정책, 여러 앱에 걸친 변경 |

Scope는 필수입니다. 가능하면 플랫폼별로 커밋을 나누고, 공통으로 적용되는 하나의 변경에는 `repo`를 사용합니다.

### 작성 예시

```text
feat(mac): set default pomodoro to 50 minutes
feat(mac): add daily focus total to menu bar
fix(mac): use the flame icon in Finder
fix(mobile): prevent text input border overflow
feat(mobile): support drag-and-drop project ordering
refactor(mac): simplify timer state transitions
test(mac): cover focus sessions across midnight
build(mac): update app icon packaging
docs(repo): define commit conventions
chore(mac): prepare release 1.1.3
```

- 하나의 커밋은 하나의 명확한 변경 목적을 갖습니다. 해당 동작을 검증하는 테스트와 관련 문서는 같은 커밋에 포함해도 됩니다.
- 제목으로 충분하지 않으면 빈 줄 다음 본문에 변경 이유와 중요한 영향을 설명합니다.
- 호환성이 깨지는 변경에는 `feat(mac)!: ...`처럼 `!`를 표시하고 본문과 구분된 `BREAKING CHANGE: ...` 푸터에 기존 데이터·설정에 미치는 영향 및 마이그레이션 방법을 적습니다.
- PR 제목과 squash merge로 생성되는 커밋 제목에도 동일한 규칙을 적용합니다. 기존 커밋 기록은 규칙 적용을 위해 다시 쓰지 않습니다.

## 브랜치 및 릴리스

- `main`에는 안정 버전을 유지하고 `dev`를 통합 개발 브랜치로 사용합니다. 기능·버그 수정은 `dev`에서 분기한 `feat/mac-daily-total`, `fix/mobile-input-border` 같은 브랜치에서 개발하고 테스트 후 `dev`에 병합합니다. 준비된 안정 버전만 별도로 `main`에 반영합니다.
- 플랫폼별 버전은 독립적으로 관리하고 SemVer(major.minor.patch)를 기준으로 변경 범위에 맞게 올립니다. 커밋 유형만으로 버전이 자동 변경되지는 않습니다.
- 태그는 `mac-v1.1.3`, `mobile-v0.2.7` 형식을 사용합니다.
- 푸시 전에 대상 플랫폼의 테스트를 실행합니다. 실제 몰입 기록, 자격 증명, 서명 키, 빌드 결과물 및 캐시는 커밋하지 않습니다.
