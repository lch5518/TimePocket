#!/bin/zsh
# Double-click on the Mac that holds the Time Pocket project.
set -eu
cd "${0:A:h}"
if [[ ! -f mobile/app.json && -f "$HOME/Documents/ChatGPT/TimePocket/mobile/app.json" ]]; then
  cd "$HOME/Documents/ChatGPT/TimePocket"
fi
export PATH="/opt/zerobrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export EXPO_NO_TELEMETRY=1
unset CI EXPO_OFFLINE EXPO_NO_QR_CODE EXPO_PACKAGER_PROXY_URL REACT_NATIVE_PACKAGER_HOSTNAME
stop_with_message() {
  print -r -- "$1"
  if [[ -t 0 ]]; then read -r "?Enter 키를 눌러 닫으세요." || true; fi
  exit 1
}
[[ -f mobile/app.json ]] || stop_with_message "실행 파일을 mobile 폴더 옆에 두고 다시 열어 주세요."
cd mobile
command -v node >/dev/null || stop_with_message "Node.js를 설치한 뒤 다시 실행해 주세요."
if [[ ! -x node_modules/.bin/expo ]]; then
  npm ci --no-audit --no-fund || stop_with_message "패키지 설치에 실패했어요. 네트워크를 확인해 주세요."
fi
expo_cli=./node_modules/.bin/expo
print 'Time Pocket  ·  iPhone / Expo Go'
print 'Mac과 iPhone을 같은 Wi-Fi에 연결해 주세요.'
if ! "$expo_cli" whoami >/dev/null 2>&1; then
  print '브라우저에서 Expo에 로그인하세요. iPhone의 Expo Go에도 같은 계정으로 로그인해 주세요.'
  "$expo_cli" login --browser || stop_with_message "로그인이 완료되지 않았어요. 실행 파일을 다시 열어 재시도할 수 있어요."
fi
wifi=$(node -p "require('node:os').networkInterfaces().en0?.find(x=>x.family==='IPv4'&&!x.internal)?.address||''")
if [[ -n "$wifi" ]]; then export REACT_NATIVE_PACKAGER_HOSTNAME="$wifi"; fi
print '아래 QR을 iPhone 기본 카메라로 스캔해 주세요. 테스트하는 동안 이 창을 열어 두세요.'
print '종료하려면 이 창에서 Control + C를 누르세요.'
"$expo_cli" start --go --lan --port 8196 --no-dev --minify || stop_with_message "Expo 실행을 마치지 못했어요. 위의 오류 메시지를 확인해 주세요."
