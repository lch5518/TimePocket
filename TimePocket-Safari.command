#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ ! -f iphone-preview/serve.mjs && -f "$HOME/Documents/ChatGPT/TimePocket/iphone-preview/serve.mjs" ]]; then
  cd "$HOME/Documents/ChatGPT/TimePocket"
fi
export PATH="/opt/zerobrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
if [[ ! -f iphone-preview/serve.mjs ]]; then
  print "이 실행 파일을 iphone-preview 폴더 옆에 두고 다시 열어 주세요."
  exit 1
fi
cd iphone-preview
if [[ ! -d node_modules/toqr || ! -d node_modules/pngjs ]]; then npm ci --no-audit --no-fund; fi
if [[ ! -f dist/app.js ]]; then npm run build; fi
node serve.mjs
