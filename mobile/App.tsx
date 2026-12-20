import React, { useEffect, useMemo, useRef, useState } from "react";
import {
  AccessibilityInfo,
  View,
  AppState,
  BackHandler,
  StatusBar,
} from "react-native";
import * as SQLite from "expo-sqlite";
import { SafeAreaProvider, SafeAreaView } from "react-native-safe-area-context";
import { repository } from "./src/data";
import { nowSec } from "./src/clock";
import { plan } from "./src/plan";
import { reconcile } from "./src/alerts";
import { Home } from "./src/Home";
import { Menu, ItemPage, Today, RulePage } from "./src/Today";
import { History, Breakdown } from "./src/Dashboard";
import { Manual, RecordPage } from "./src/Records";
import { ProjectPage, Themes, WeekPage } from "./src/Week";
import { Sleep, Skin, Settings, Help } from "./src/Settings";
import { type UI, type Page, report, bg, st, Label, Hint, Btn } from "./src/ui";

const screens: Record<string, React.ComponentType<{ u: UI }>> = {
  menu: Menu,
  today: Today,
  rule: RulePage,
  item: ItemPage,
  history: History,
  breakdown: Breakdown,
  record: RecordPage,
  manual: Manual,
  week: WeekPage,
  project: ProjectPage,
  themes: Themes,
  settings: Settings,
  sleep: Sleep,
  help: Help,
  skin: Skin,
};
function connect() {
  try {
    return repository(SQLite.openDatabaseSync("time-pocket.db"));
  } catch {
    return null;
  }
}
type Store = NonNullable<ReturnType<typeof connect>>;
function Pocket({ store }: { store: Store }) {
  const [s, set] = useState(store.get);
  const [t, time] = useState(nowSec);
  const [pages, push] = useState<Page[]>([]);
  const [status, notify] = useState("");
  const [reduce, motion] = useState(true);
  const [generation, bump] = useState(0);
  const erase = useRef(false);
  const refresh = () => {
    time(nowSec());
    bump((x) => x + 1);
  };
  const p = useMemo(() => plan(s, t), [s, t]);
  const last = pages.at(-1);
  const go: UI["go"] = (kind, props = {}) =>
    push((v) => v.concat({ kind, ...props }));
  const home = () => push([]);
  const back = () => push((v) => v.slice(0, -1));
  useEffect(() => {
    let tick: ReturnType<typeof setInterval> | undefined;
    const run = () => {
      clearInterval(tick);
      tick = setInterval(() => time(nowSec()), 1000);
    };
    run();
    const state = AppState.addEventListener("change", (v) => {
      if (v === "active") {
        refresh();
        run();
      } else clearInterval(tick);
    });
    AccessibilityInfo.isReduceMotionEnabled()
      .then(motion)
      .catch(() => motion(true));
    const pref = AccessibilityInfo.addEventListener(
      "reduceMotionChanged",
      motion,
    );
    return () => {
      clearInterval(tick);
      state.remove();
      pref.remove();
    };
  }, []);
  useEffect(() => {
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (!last) return false;
      back();
      return true;
    });
    return () => sub.remove();
  }, [last]);
  useEffect(() => {
    let live = true;
    reconcile(s, erase.current)
      .then(() => {
        if (live) notify("");
      })
      .catch(() => {
        if (live)
          notify(
            "기기 알림을 갱신하지 못했어요. 설정에서 알림 권한을 확인해 주세요.",
          );
      });
    erase.current = false;
    return () => {
      live = false;
    };
  }, [s, generation, p.day]);
  const save: UI["save"] = (command, after) => {
    if (store.get() !== s) return false;
    try {
      const next = store.change(command);
      set(next);
      time(nowSec());
      after?.();
      return true;
    } catch (e) {
      report(e);
      return false;
    }
  };
  const restore = (raw?: string) => {
    try {
      const next = raw ? store.restore(raw) : store.clear();
      erase.current = true;
      set(next);
      time(nowSec());
      home();
    } catch (e) {
      report(e);
    }
  };
  const u: UI = {
    s,
    p,
    t,
    page: last ?? { kind: "home" },
    go,
    home,
    back,
    restore,
    save,
    refresh,
    status,
  };
  return (
    <>
      {!last && <Home u={u} reduce={reduce} />}
      {pages.map((page, i) => {
        const Screen = screens[page.kind],
          visible = i === pages.length - 1;
        return (
          <View
            key={page.kind + i}
            style={visible ? st.fill : { display: "none" }}
            accessibilityElementsHidden={!visible}
            importantForAccessibility={visible ? "auto" : "no-hide-descendants"}
          >
            <Screen u={{ ...u, page }} />
          </View>
        );
      })}
    </>
  );
}
export default function App() {
  const [store, load] = useState(connect);
  return (
    <SafeAreaProvider>
      <SafeAreaView style={{ flex: 1, backgroundColor: bg }}>
        <StatusBar barStyle="light-content" />
        {store ? (
          <Pocket store={store} />
        ) : (
          <View style={[st.content, { flex: 1, justifyContent: "center" }]}>
            <Label>기록을 열 수 없어요.</Label>
            <Hint>
              기존 데이터는 초기화하지 않았어요. 저장 공간을 확인한 후 다시
              시도해 주세요.
            </Hint>
            <Btn label="다시 열기" tap={() => load(connect())} />
          </View>
        )}
      </SafeAreaView>
    </SafeAreaProvider>
  );
}
