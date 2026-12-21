# Time Pocket

프로젝트별 몰입 시간을 기록하는 로컬 우선 생산성 앱입니다. iOS·Android 앱과 macOS 메뉴바 앱을 한 저장소에서 관리합니다.

## 구성

| 경로 | 구성 | 현재 버전 |
| --- | --- | --- |
| [mobile/](mobile/) | React Native + Expo 모바일 앱 | 0.2.7 |
| [mac/](mac/) | SwiftUI + AppKit 메뉴바 앱 | 1.2.0 |
| [iphone-preview/](iphone-preview/) | 모바일 화면의 Safari 테스트 환경 | 0.2.7 |
| [docs/](docs/) | 기획안, 디자인 및 화면 시안 | — |

각 앱의 의존성과 빌드 환경은 독립적으로 유지됩니다. 모바일의 네이티브 프로젝트는 Expo 설정에서 생성하며 Mac 앱은 Swift Package Manager를 사용합니다.

## 개발 시작

### 모바일

Node.js 26 및 npm 11을 사용합니다. 자세한 내용은 [모바일 개발 문서](mobile/README.md)를 참고하세요.

```sh
cd mobile
npm ci
npm run typecheck
npm test
npm start -- --go
```

### macOS

Apple Silicon, macOS 14 이상, Xcode 개발 도구가 필요합니다. [Mac 개발 문서](mac/README.md)에 설치, 빌드 및 데이터 보관 방식이 있습니다.

```sh
cd mac
swift test
./script/build_and_run.sh --package
```

빌드한 `mac/dist/Time Pocket.app`을 실행합니다. 기존 인스턴스를 종료할 때는 진행 중인 집중 시간을 확인하세요.

### 아이폰 테스트

[Safari 및 Expo Go 테스트 방법](iphone-preview/README.md)을 참고하세요. 저장소 루트의 `TimePocket-iPhone.command`와 `TimePocket-Safari.command`는 Mac에서 실행할 수 있습니다.

## 버전과 데이터 관리

- 커밋 및 PR 제목은 `type(scope): summary` 형식을 사용합니다. 예: `feat(mac): add daily focus total to menu bar`. 자세한 유형, 범위, 작성 규칙은 [기여 가이드](CONTRIBUTING.md)를 참고하세요.
- `main`은 안정 버전을 관리하고 `dev`는 통합 개발 브랜치로 사용합니다. 기능 브랜치는 `dev`에서 분기해 테스트 후 `dev`에 병합하며, 안정 버전 반영은 별도로 진행합니다.
- 플랫폼별 버전을 독립적으로 관리합니다. 예를 들어 `mobile-v0.2.7`, `mac-v1.1.2`를 사용합니다.
- GitHub에는 소스 코드, 의존성 잠금 파일, 테스트와 제품 기획 문서를 보관합니다. 빌드 결과물은 필요에 따라 릴리스에 첨부합니다.
- 실제 프로젝트, 타이머, 사용자 기록은 각 기기의 SQLite에 저장합니다. 현재 모바일과 Mac 사이의 데이터 동기화는 구현하지 않았습니다. 개인 기록, 서명 키, 자격 증명은 커밋하지 않습니다.
