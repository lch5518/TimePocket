import { useEffect, useLayoutEffect, useMemo, useState } from "react";
import { elapsed } from "./plan";
import { useProjectDrag } from "./useProjectDrag";
import {
  Text,
  View,
  ScrollView,
  StyleSheet,
  Pressable,
  useWindowDimensions,
  Platform,
} from "react-native";
import Constants from "expo-constants";
import {
  sun,
  ink,
  dim,
  mint,
  st,
  Icon,
  Btn,
  DurationText,
  touchSize,
  panel,
  raised,
  bg,
  radius,
  type UI,
} from "./ui";
import { civil, duration, hms, nowSec } from "./clock";
import { homeUsage } from "./usage";
import { ProjectStarts } from "./ProjectStarts";
import { homeProjects, moveHomeProject, projectName } from "./projects";
import { Flame } from "./Flame";
import {
  focus,
  task,
  complete,
  finish,
  startAtHome,
  canStartAtHome,
  pause,
  resume,
  switchTask,
  open,
  ignore,
} from "./actions";
export function Home({ u, reduce }: { u: UI; reduce: boolean }) {
  const { s, p, go, save } = u;
  const f = focus(s),
    job = task(s),
    running = open(f),
    due = p.due;
  const resumed = !!f && f.spans.length > 1;
  const { width, height, fontScale } = useWindowDimensions();
  const ready = canStartAtHome(s, p);
  const projects = useMemo(
    () => (ready ? homeProjects(s.projects, s.homeOrder) : []),
    [ready, s.projects, s.homeOrder],
  );
  const hasProjects = projects.length > 0;
  const narrow = width / fontScale < 350;
  const columns = width / fontScale < 320 ? 1 : 2;
  // Use calendar midnight like the dashboard, even when bedtime rolls past it.
  const today = civil(u.t, s.prefs.zone).day;
  const daily = useMemo(() => homeUsage(s, u.t), [s, today]);
  const todaySeconds = daily.focusAt(u.t);
  const compact = hasProjects && width / fontScale >= 280;
  const shortFocus = !!f && height < 640;
  const flameSize = hasProjects
    ? Math.min(128, width * 0.295, height * 0.15)
    : Math.min(shortFocus ? 108 : 188, width * 0.46, height * 0.23);
  const drag = useProjectDrag(projects, columns, (id, target) =>
    save((draft) => moveHomeProject(draft, id, target)),
  );
  const scroll = drag.scrollProps.ref;
  useLayoutEffect(() => {
    // A tap near the bottom of a long list must not hide the clock or save feedback.
    scroll.current?.scrollTo({ y: 0, animated: false });
  }, [scroll, ready, f?.id]);
  const [saved, setSaved] = useState<{ id: string; length: string } | null>(
    null,
  );
  useEffect(() => {
    if (!saved) return;
    if (f || job) {
      setSaved(null);
      return;
    }
    const timer = setTimeout(() => setSaved(null), 4000);
    return () => clearTimeout(timer);
  }, [saved, f, job]);
  const end = () => {
    if (!f) return;
    const t = nowSec();
    save(
      (d) => finish(d, t),
      () => {
        setSaved({ id: f.id, length: duration(elapsed(f, t)) });
      },
    );
  };
  let phase = "ready",
    title = "",
    caption = "",
    available: number | undefined,
    cta = hasProjects ? "프로젝트 없이 시작" : "바로 시작",
    id = "start",
    color = sun,
    secondary: string | undefined,
    second: (() => void) | undefined,
    press: () => void = () =>
      save((d) => {
        startAtHome(d, nowSec());
      });
  if (job) {
    phase = "task";
    title = job.title;
    caption = "지금 할 일";
    cta = "완료했어요";
    color = mint;
    id = "complete";
    press = () => save((d) => complete(d, job.task!, nowSec()));
  } else if (due && !(p.protectedNow && s.ignored.includes(due.id))) {
    phase = "prompt";
    title = due.title;
    if (due.type === "job") {
      caption = running
        ? "하던 일은 저장했어요"
        : p.shortage
          ? "일정 조정이 필요해요"
          : "지금 시작할 할 일";
      cta = "할 일 시작";
      id = "switch";
      press = () => save((d) => switchTask(d, due.id, nowSec()));
      if (p.shortage) {
        secondary = "일정 조정";
        second = () => go("today");
      } else {
        secondary = running ? "몰입 유지" : "나중에 하기";
        second = () => save((d) => ignore(d, due.id));
      }
    } else {
      caption =
        due.type === "sleep"
          ? "오늘은 여기까지"
          : due.item?.rule.travel &&
              due.item.start + due.item.rule.travel * 60 > u.t
            ? "이동할 시간이에요"
            : "지금 일정";
      cta = running ? "잠시 멈추기" : "일정 확인";
      id = "fixed";
      press = () =>
        running
          ? save((d) => {
              ignore(d, due.id);
              pause(d, nowSec());
            })
          : go("today");
      if (running) {
        secondary = "몰입 유지";
        second = () => save((d) => ignore(d, due.id));
      }
    }
  } else if (f && running) {
    phase = resumed ? "resumed" : "focus";
    title = resumed ? "다시 몰입 중" : "몰입 중";
    cta = "몰입 마치기";
    id = "finish";
    press = end;
    secondary = "잠시 멈추기";
    second = () => save((d) => pause(d, nowSec()));
  } else if (f && s.back) {
    phase = "reward";
    caption = s.reward ? "별빛 불꽃을 얻었어요" : "하던 일을 이어갈까요?";
    if (p.known) available = p.free;
    else title = "다시 몰입할 시간";
    cta = "이어서 몰입";
    id = "return";
    press = () => save((d) => resume(d, nowSec()));
    secondary = "여기서 마치기";
    second = end;
  } else if (f) {
    phase = "paused";
    title = "잠시 멈춤";
    cta = "계속 몰입하기";
    id = "resume";
    press = () => save((d) => resume(d, nowSec()));
    secondary = "여기서 마치기";
    second = end;
  } else if (p.known) {
    caption = "지금 쓸 수 있는 시간";
    available = p.free;
    if (!p.free) {
      cta = "일정 확인";
      id = "review";
      press = () => go("today");
    }
  } else if (!hasProjects) {
    title = "무엇에 몰입할까요?";
  }
  const selected =
    f?.project && ["focus", "resumed", "paused"].includes(phase)
      ? projectName(s, f.project)
      : null;
  const pair = id === "finish" || id === "resume" || id === "return";
  const goEnv =
    Constants.executionEnvironment === "storeClient" && Platform.OS === "ios";
  const topCompact = (width - (goEnv ? 47 : 0)) / fontScale < 338;
  const note = !!f && ["paused", "resumed", "reward"].includes(phase);
  return (
    <ScrollView
      {...drag.scrollProps}
      contentContainerStyle={[h.page, width < 360 && { paddingHorizontal: 16 }]}
      keyboardShouldPersistTaps="handled"
      bounces={false}
      showsVerticalScrollIndicator={false}
    >
      <View
        style={[
          st.row,
          {
            justifyContent: "space-between",
            gap: 8,
            paddingRight: goEnv ? 47 : 0,
          },
        ]}
      >
        {saved && !f && !job ? (
          <Pressable
            testID="saved"
            accessibilityRole="button"
            accessibilityLiveRegion="polite"
            accessibilityLabel={saved.length + " 몰입 저장 완료, 기록 수정"}
            onPress={() => go("record", { id: saved.id })}
            style={({ pressed }) => [
              st.row,
              { minHeight: touchSize, flex: 1, gap: 6 },
              pressed && h.pressed,
            ]}
          >
            <Icon name="check" color={mint} size={20} />
            <Text style={[st.label, { color: mint, flexShrink: 1 }]}>
              {saved.length} 저장됨
            </Text>
            <Icon name="edit" color={dim} size={16} />
          </Pressable>
        ) : (
          <Text maxFontSizeMultiplier={1.4} style={h.logo}>
            Time Pocket
          </Text>
        )}
        <Pressable
          testID="history-shortcut"
          accessibilityLabel="기록"
          accessibilityHint="프로젝트별 사용 시간과 몰입 내역 보기"
          accessibilityRole="button"
          onPress={() => go("history")}
          style={({ pressed }) => [
            st.row,
            st.round,
            h.tool,
            !topCompact && h.shortcut,
            pressed && h.pressed,
          ]}
        >
          <Icon name="chart" size={19} color={sun} />
          {!topCompact && <Text style={h.toolText}>기록</Text>}
        </Pressable>
        <Pressable
          testID="menu"
          accessibilityRole="button"
          accessibilityLabel="목록"
          style={({ pressed }) => [st.round, h.tool, pressed && h.pressed]}
          onPress={() => go("menu")}
        >
          <Icon name="list" />
        </Pressable>
      </View>
      <View
        style={[
          h.middle,
          shortFocus && h.shortFocus,
          hasProjects && h.compact,
          compact && h.summary,
        ]}
      >
        <View style={compact ? { width: flameSize * 1.16 } : h.scene}>
          <Flame
            phase={phase}
            reduce={reduce || s.prefs.reduce}
            star={s.prefs.skin === "star"}
            size={flameSize}
          />
        </View>
        {hasProjects && !p.known ? (
          <FocusTimes today={todaySeconds} compact={compact} />
        ) : (
          <View
            style={[h.copy, compact && h.summaryCopy]}
            accessibilityLiveRegion="polite"
            accessible
            accessibilityLabel={[
              selected,
              caption,
              title,
              available !== undefined && duration(available),
            ]
              .filter(Boolean)
              .join(" ")}
          >
            {selected && (
              <View
                style={[st.row, h.selected, { backgroundColor: sun + "19" }]}
              >
                <View style={[h.dot, { backgroundColor: sun }]} />
                <Text
                  style={[
                    h.caption,
                    {
                      color: sun,
                      flexShrink: 1,
                      fontWeight: "700",
                      fontSize: 17,
                    },
                  ]}
                  numberOfLines={2}
                >
                  {selected}
                </Text>
              </View>
            )}
            {!!caption && (
              <Text style={[h.caption, compact && h.smallCaption]}>
                {caption}
              </Text>
            )}
            {!!title && (
              <Text style={[h.title, f && { fontSize: 25 }]} testID="state">
                {title}
              </Text>
            )}
            {available !== undefined && (
              <>
                {phase === "reward" && (
                  <Text style={h.smallCaption}>남은 시간</Text>
                )}
                <DurationText
                  id="available-time"
                  seconds={available}
                  size={
                    compact
                      ? Math.min(38, width * 0.092)
                      : Math.min(52, width * 0.14)
                  }
                />
              </>
            )}
          </View>
        )}
        {!!f &&
          !job &&
          (running || phase === "paused" || phase === "reward") && (
            <FocusTimes session={elapsed(f, u.t)} today={todaySeconds} />
          )}
        {note && (!!f.memo || phase === "paused") && (
          <Pressable
            accessibilityRole="button"
            onPress={() => go("record", { id: f.id })}
            style={({ pressed }) => [st.row, h.memo, pressed && h.pressed]}
          >
            <Icon name="edit" size={17} color={dim} />
            <Text style={[st.hint, { flexShrink: 1 }]} numberOfLines={3}>
              {f.memo || "메모 남기기"}
            </Text>
          </Pressable>
        )}
      </View>
      {ready && (
        <ProjectStarts
          drag={drag}
          secondsByProject={daily.byProject}
          projects={projects}
          columns={columns}
          u={u}
          reduce={reduce || s.prefs.reduce}
        />
      )}
      {pair && second && secondary ? (
        <View style={[h.controls, narrow && { flexDirection: "column" }]}>
          <Pressable
            testID={running ? "pause" : id}
            accessibilityRole="button"
            accessibilityLabel={running ? secondary : cta}
            onPress={running ? second : press}
            style={({ pressed }) => [
              st.row,
              h.action,
              !narrow && st.fill,
              !running && { backgroundColor: color },
              pressed && h.pressed,
            ]}
          >
            {running && <Icon name="pause" size={18} />}
            <Text style={[h.actionText, !running && { color: bg }]}>
              {running ? secondary : cta}
            </Text>
          </Pressable>
          <Pressable
            testID={running ? "finish" : "end-paused"}
            accessibilityRole="button"
            accessibilityLabel={running ? cta : secondary}
            onPress={end}
            style={({ pressed }) => [
              st.row,
              h.action,
              !narrow && st.fill,
              running && { backgroundColor: color },
              pressed && h.pressed,
            ]}
          >
            {running && <Icon name="check" size={20} color={bg} />}
            <Text style={[h.actionText, running && { color: bg }]}>
              {running ? cta : secondary}
            </Text>
          </Pressable>
        </View>
      ) : (
        <>
          {secondary && second && <Btn label={secondary} tap={second} />}
          <Btn
            id={id}
            label={cta}
            color={hasProjects ? undefined : color}
            tap={press}
          />
        </>
      )}
    </ScrollView>
  );
}
// Keep both clocks outside the live region that announces phase changes.
function FocusTimes({
  today,
  session,
  compact = false,
}: {
  today: number;
  session?: number;
  compact?: boolean;
}) {
  const { width } = useWindowDimensions();
  const active = session !== undefined;
  const total = hms(today);
  const primary = active ? hms(session) : total;
  const size = active
    ? Math.min(68, width * 0.16) * (8 / primary.length)
    : compact
      ? Math.min(39, width * 0.093)
      : Math.min(56, width * 0.14);
  return (
    <View style={[h.timeBlock, compact && h.summaryCopy]}>
      {!active && (
        <Text aria-hidden style={h.smallCaption}>
          오늘 몰입 시간
        </Text>
      )}
      <Text
        testID={active ? "session-focus" : "today-focus"}
        accessibilityRole="timer"
        accessibilityLabel={
          (active ? "이번 몰입 시간 " : "오늘 몰입 시간 ") + primary
        }
        numberOfLines={1}
        maxFontSizeMultiplier={compact ? 1.1 : 1.4}
        adjustsFontSizeToFit
        style={[h.time, { fontSize: size }]}
      >
        {primary}
      </Text>
      {active && (
        <View
          accessible
          accessibilityRole="timer"
          accessibilityLabel={"오늘 누적 몰입 시간 " + total}
          style={[st.wrap, h.dailyRow]}
        >
          <Text style={h.smallCaption}>오늘 누적</Text>
          <Text testID="today-focus" style={h.dailyTime}>
            {total}
          </Text>
        </View>
      )}
    </View>
  );
}
const h = StyleSheet.create({
  page: {
    flexGrow: 1,
    paddingHorizontal: 20,
    paddingTop: 10,
    paddingBottom: 18,
    gap: 12,
    maxWidth: 600,
    width: "100%",
    alignSelf: "center",
  },
  logo: {
    flex: 1,
    fontSize: 21,
    fontWeight: "800",
    letterSpacing: -0.7,
    color: ink,
  },
  tool: { backgroundColor: panel, gap: 6 },
  toolText: { color: ink, fontWeight: "700", fontSize: 15 },
  shortcut: { paddingHorizontal: 14 },
  pressed: { opacity: 0.65 },
  memo: {
    minHeight: touchSize,
    paddingHorizontal: 16,
    paddingVertical: 10,
    backgroundColor: panel,
    borderRadius: radius.control,
  },
  selected: {
    gap: 7,
    borderRadius: radius.small,
    paddingHorizontal: 14,
    paddingVertical: 7,
    maxWidth: "100%",
  },
  dot: { width: 8, height: 8, borderRadius: 4 },
  controls: { gap: 12, flexDirection: "row" },
  action: {
    backgroundColor: raised,
    justifyContent: "center",
    borderRadius: radius.control,
    gap: 7,
    paddingHorizontal: 10,
    paddingVertical: 14,
    minHeight: 60,
  },
  actionText: {
    fontSize: 17,
    fontWeight: "700",
    color: ink,
    letterSpacing: -0.4,
    textAlign: "center",
    flexShrink: 1,
  },
  middle: {
    flexGrow: 1,
    justifyContent: "center",
    alignItems: "center",
    gap: 13,
    paddingBottom: 22,
    paddingTop: 10,
  },
  shortFocus: { gap: 8, paddingTop: 0, paddingBottom: 0 },
  scene: { width: "100%", maxWidth: 350 },
  compact: { flexGrow: 0, gap: 4, paddingTop: 0, paddingBottom: 0 },
  summary: {
    flexDirection: "row-reverse",
    justifyContent: "space-between",
    gap: 8,
  },
  summaryCopy: { flex: 1, alignItems: "flex-start", minHeight: 0, gap: 4 },
  smallCaption: {
    fontSize: 16,
    fontWeight: "600",
    color: dim,
    letterSpacing: -0.35,
  },
  timeBlock: { alignItems: "center", gap: 5, maxWidth: "100%" },
  dailyRow: { justifyContent: "center", columnGap: 9, rowGap: 2 },
  dailyTime: {
    color: dim,
    fontSize: 18,
    fontWeight: "600",
    fontVariant: ["tabular-nums"],
    letterSpacing: -0.25,
  },
  time: {
    color: ink,
    fontWeight: "700",
    fontVariant: ["tabular-nums"],
    letterSpacing: -1.3,
  },
  copy: {
    alignItems: "center",
    gap: 10,
    minHeight: 94,
    maxWidth: "100%",
    justifyContent: "center",
  },
  caption: {
    fontSize: 19,
    color: dim,
    fontWeight: "500",
    letterSpacing: -0.45,
    textAlign: "center",
  },
  title: {
    fontSize: 31,
    fontWeight: "800",
    letterSpacing: -1.1,
    color: ink,
    textAlign: "center",
  },
});
