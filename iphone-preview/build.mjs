import { build } from "esbuild";
import { readFile, mkdir, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
process.chdir(fileURLToPath(new URL(".", import.meta.url)));
const web = resolve("dist");
await mkdir(web, { recursive: true });
function replaceBlock(code, from, to, replacement) {
  const start = code.indexOf(from),
    end = code.indexOf(to, start + 1);
  if (start < 0 || end < 0)
    throw Error("Check the iPhone preview adapter for " + from);
  return code.slice(0, start) + replacement + code.slice(end);
}
await build({
  absWorkingDir: process.cwd(),
  tsconfigRaw: {},
  entryPoints: ["entry.tsx"],
  outfile: resolve(web, "app.js"),
  bundle: true,
  platform: "browser",
  format: "iife",
  jsx: "automatic",
  target: "safari16",
  minify: true,
  legalComments: "eof",
  // Animated calls global.cancelAnimationFrame when a screen closes mid-transition.
  define: {
    "process.env.NODE_ENV": '"production"',
    __DEV__: "false",
    global: "globalThis",
  },
  alias: {
    "react-native": resolve("runtime.tsx"),
    "react-native-safe-area-context": resolve("runtime.tsx"),
    "expo-constants": resolve("runtime.tsx"),
    "expo-sqlite": resolve("storage.ts"),
    "@react-native-community/datetimepicker": resolve("date.tsx"),
    "react-native-svg": resolve("svg.ts"),
    react: resolve("node_modules/react"),
    "react-dom": resolve("node_modules/react-dom"),
    zod: resolve("node_modules/zod"),
  },
  plugins: [
    {
      name: "browser-adapters",
      setup(b) {
        b.onResolve({ filter: /^\.\/src\/(data|alerts)$/ }, (args) =>
          args.importer === resolve("../mobile/App.tsx")
            ? { path: resolve("storage.ts") }
            : undefined,
        );
        b.onLoad({ filter: /\/Settings\.tsx$/ }, async (args) => {
          let code = await readFile(args.path, "utf8");
          code = replaceBlock(
            code,
            "import { Directory",
            "import {\n",
            'import { exportBackup,restore } from "../../iphone-preview/backup";\n',
          );
          code = replaceBlock(
            code,
            "import { ask,",
            "export function Settings",
            "",
          );
          code = replaceBlock(
            code,
            "  const [canExact,",
            '  return (\n    <Header u={u} title="설정">',
            "",
          );
          code = replaceBlock(
            code,
            "      <Section>알림</Section>",
            "      <Section>내 데이터</Section>",
            "<Section>Safari 미리보기</Section><Card><Hint>이 브라우저에만 기록을 저장해요. 기기 알림은 지원하지 않아요. 실제 앱으로 옮길 때는 백업을 내보내세요.</Hint></Card>\n",
          );
          code = replaceBlock(
            code,
            "      <Section>알림이 오지 않아요",
            "      <Section>기록과 백업",
            "",
          );
          code = replaceBlock(
            code,
            "        계정 없이 일정,",
            "      </Hint>",
            "        미리보기 기록은 이 브라우저에만 저장해요. 주소가 바뀌거나 웹사이트 데이터를 지우면 기록이 보이지 않을 수 있어요. 개인 기록은 입력하지 말고 테스트용으로 이용해 주세요.\n",
          );
          return { contents: code, loader: "tsx" };
        });
      },
    },
  ],
});
await writeFile(resolve(web, "index.html"), await readFile("index.html"));
await writeFile(
  resolve(web, "icon.png"),
  await readFile("../mobile/assets/icon.png"),
);
