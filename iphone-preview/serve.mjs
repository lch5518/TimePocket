import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { networkInterfaces } from "node:os";
import { fileURLToPath } from "node:url";
import { createServer } from "node:http";
import { randomBytes } from "node:crypto";
import { toQR } from "toqr";
import { PNG } from "pngjs";
process.chdir(fileURLToPath(new URL(".", import.meta.url)));
const network = networkInterfaces();
const host = (network.en0 || []).find(
  (a) => a.family === "IPv4" && !a.internal,
)?.address;
if (!host || !/^(192\.168\.|10\.|172\.(1[6-9]|2[0-9]|3[01])\.)/.test(host))
  throw Error("Mac을 신뢰할 수 있는 Wi-Fi에 연결해 주세요.");
// Port 8188 is also available for returning to a previous Safari storage origin.
const port = process.env.TIMEPOCKET_PORT === "8188" ? 8188 : 8189;
const routeFile = ".preview-route";
if (!existsSync(routeFile))
  writeFileSync(routeFile, randomBytes(8).toString("hex"), {
    mode: 0o600,
    flag: "wx",
  });
const id = readFileSync(routeFile, "utf8").trim();
if (!/^[a-f0-9]{16}$/.test(id)) throw Error("미리보기 주소를 확인해 주세요.");
const path = "/" + id + "/",
  url = "http://" + host + ":" + port + path;
const assets = new Map(
  [
    ["index.html", "text/html; charset=utf-8"],
    ["app.js", "text/javascript; charset=utf-8"],
    ["icon.png", "image/png"],
  ].map(([name, type]) => [
    path + (name === "index.html" ? "" : name),
    { file: "dist/" + name, type },
  ]),
);
const server = createServer((req, res) => {
  const data = assets.get(req.url);
  if (
    req.headers.host !== host + ":" + port ||
    !data ||
    !["GET", "HEAD"].includes(req.method)
  ) {
    res.writeHead(404);
    res.end();
    return;
  }
  // Only the three allowlisted build outputs are served. A rebuild is visible on refresh.
  let body;
  try {
    body = readFileSync(data.file);
  } catch {
    res.writeHead(503, { "Retry-After": "1", "Cache-Control": "no-store" });
    res.end();
    return;
  }
  res.writeHead(200, {
    "Content-Type": data.type,
    "Content-Length": body.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy":
      "default-src 'none'; img-src 'self' data:; style-src 'unsafe-inline'; script-src 'self'; connect-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  });
  res.end(req.method === "HEAD" ? undefined : body);
});
const qr = toQR(url, 3),
  size = Math.sqrt(qr.length),
  margin = 5,
  dim = size + 2 * margin;
const black = (x, y) =>
  x >= margin &&
  y >= margin &&
  x < size + margin &&
  y < size + margin &&
  !!qr[x - margin + (y - margin) * size];
function writeQR() {
  const scale = 10;
  const png = new PNG({ width: dim * scale, height: dim * scale });
  for (let y = 0; y < png.height; y++)
    for (let x = 0; x < png.width; x++) {
      const k = (y * png.width + x) * 4;
      const c = black(Math.floor(x / scale), Math.floor(y / scale)) ? 0 : 255;
      png.data[k] = png.data[k + 1] = png.data[k + 2] = c;
      png.data[k + 3] = 255;
    }
  const bytes = PNG.sync.write(png);
  const filename = "../TimePocket-iPhone-QR-" + port + ".png";
  if (!existsSync(filename) || !readFileSync(filename).equals(bytes)) {
    const output = existsSync(filename)
      ? "../TimePocket-iPhone-QR-" + host + "-" + port + ".png"
      : filename;
    writeFileSync(output, bytes);
  }
  for (let y = 0; y < dim; y += 2) {
    let line = "";
    for (let x = 0; x < dim; x++)
      line += black(x, y)
        ? black(x, y + 1)
          ? " "
          : "▄"
        : black(x, y + 1)
          ? "▀"
          : "█";
    console.log("\x1b[97;40m" + line + "\x1b[0m");
  }
}
server.on("error", (error) => {
  console.error(
    error.code === "EADDRINUSE"
      ? "이미 실행 중이거나 포트가 사용 중이에요."
      : error.message,
  );
  process.exitCode = 1;
});
server.listen(port, host, () => {
  console.log("Time Pocket · iPhone Safari\n" + url);
  writeQR();
  console.log(
    "같은 Wi-Fi에서 iPhone 카메라로 스캔하세요. 6시간 후 자동 종료합니다. 종료하려면 Control + C를 누르세요.",
  );
  setTimeout(() => server.close(), 6 * 3600 * 1000).unref();
});
