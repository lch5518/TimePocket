import { useState, useMemo } from "react";
import {
  Text,
  View,
  Pressable,
  FlatList,
  ScrollView,
  StyleSheet,
  useWindowDimensions,
} from "react-native";
import {
  Header,
  DurationText,
  Icon,
  Btn,
  Row,
  Label,
  Hint,
  Card,
  Chip,
  Section,
  Round,
  st,
  ink,
  dim,
  sun,
  mint,
  radius,
  raised,
  touchSize,
  selectedSurface,
  muted,
  panel,
  type UI,
} from "./ui";
import { addDay, civil, dayLabel, duration, hms } from "./clock";
import { items } from "./plan";
import { projectName, recordName } from "./projects";
import {
  usage,
  currentPeriodLabel,
  periodNames,
  progress,
  stepDate,
  intervalLabel,
  interveningTasks,
  type Allocation,
  type Bounds,
  type Entry,
  type Period,
  type Usage,
} from "./usage";

const pct = (v: number | null) => (v === null ? "" : v === 0 ? "0%" : v + "%");
function dayOf(entry: Entry, zone: string, today: string) {
  const day = civil(entry.spans[0].start, zone).day;
  return (
    (day.slice(0, 4) !== today.slice(0, 4) ? day.slice(0, 4) + "년 " : "") +
    dayLabel(day)
  );
}
const live = (entry: Entry) => entry.spans.some((span) => span.ongoing);
const space = { justifyContent: "space-between" as const };
function Tabs({ log, change }: { log: boolean; change: (v: boolean) => void }) {
  return (
    <View style={style.tabs} accessibilityRole="tablist">
      {["대시보드", "내역"].map((title, i) => {
        const active = log === (i === 1);
        return (
          <Pressable
            accessibilityRole="tab"
            key={title}
            accessibilityState={{ selected: active }}
            testID={i ? "records-tab" : "dashboard-tab"}
            onPress={() => change(i === 1)}
            style={({ pressed }) => [
              style.tab,
              active && { borderBottomColor: sun },
              pressed && style.pressed,
            ]}
          >
            <Text style={[style.head, { color: active ? ink : muted }]}>
              {title}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}
function PeriodBar({
  bounds: b,
  shift,
  choose,
}: {
  bounds: Bounds;
  shift: (d: string) => void;
  choose: (p: Period) => void;
}) {
  const { fontScale } = useWindowDimensions();
  return (
    <View style={{ gap: 7 }}>
      <View style={style.periods}>
        {(Object.keys(periodNames) as Period[]).map((k) => (
          <Pressable
            key={k}
            testID={"period-" + k}
            accessibilityRole="button"
            accessibilityState={{ selected: k === b.mode }}
            onPress={() => choose(k)}
            style={({ pressed }) => [
              style.period,
              pressed && style.pressed,
              fontScale > 1.45 && { flexBasis: "45%" },
              k === b.mode && { backgroundColor: selectedSurface },
            ]}
          >
            <Text
              style={{
                fontSize: 16,
                fontWeight: k === b.mode ? "800" : "500",
                color: k === b.mode ? sun : dim,
              }}
            >
              {periodNames[k]}
            </Text>
          </Pressable>
        ))}
      </View>
      <View style={[st.row, space]}>
        {b.mode !== "all" && (
          <Round
            id="previous-period"
            icon="back"
            label="이전 기간"
            tap={() => shift(stepDate(b.anchor, b.mode, -1, b.today))}
          />
        )}
        <Text
          style={[
            st.label,
            { flex: 1, textAlign: "center", paddingVertical: 7 },
          ]}
        >
          {b.label}
        </Text>
        {b.mode !== "all" &&
          (b.current ? (
            <View style={st.round} accessible={false}>
              <Icon name="next" color="#505060" />
            </View>
          ) : (
            <Round
              id="next-period"
              icon="next"
              label="다음 기간"
              tap={() => shift(stepDate(b.anchor, b.mode, 1, b.today))}
            />
          ))}
      </View>
      {!b.current && (
        <View style={{ alignSelf: "center" }}>
          <Chip
            label={currentPeriodLabel(b.mode) + "로"}
            tap={() => shift(b.today)}
          />
        </View>
      )}
    </View>
  );
}
function Hero({ report: r }: { report: Usage }) {
  return (
    <View style={[st.card, { gap: 9 }]} testID="usage-total">
      <View style={[st.wrap, space]}>
        <View style={[st.row, { gap: 6 }]}>
          <Icon name="time" color={sun} size={18} />
          <Text style={style.smallTitle}>
            {r.bounds.current && r.bounds.mode !== "all"
              ? currentPeriodLabel(r.bounds.mode) + " 사용 시간"
              : "전체 사용 시간"}
          </Text>
        </View>
        <Hint>기록 {r.entries.length}건</Hint>
      </View>
      <DurationText seconds={r.total} color={sun} size={40} />
      {r.total === 0 && (
        <Hint>
          {r.entries.length
            ? "아직 기록한 시간이 1초 미만이에요."
            : r.bounds.current
              ? "몰입을 마치면 여기에 기록돼요."
              : "이 기간에는 기록이 없어요."}
        </Hint>
      )}
    </View>
  );
}
function ProjectRow({ r, u, report }: { r: Allocation; u: UI; report: Usage }) {
  const { width, fontScale } = useWindowDimensions();
  const compact = width / fontScale < 337;
  const goal = r.goal
    ? "목표 " + duration(r.goal)
    : report.bounds.mode === "week" && r.id
      ? "목표 없음"
      : "";
  const label = r.title + (r.archived ? " · 보관" : "");
  return (
    <Pressable
      accessibilityRole="button"
      testID={"usage-" + (r.id ?? "unassigned")}
      accessibilityLabel={[
        label,
        duration(r.seconds),
        r.percent !== null ? "전체의 " + r.percent + "퍼센트" : "",
        goal,
        "상세 보기",
      ]
        .filter(Boolean)
        .join(", ")}
      onPress={() =>
        u.go("breakdown", {
          id: r.id ?? undefined,
          day: report.bounds.anchor,
          period: report.bounds.mode,
        })
      }
      style={({ pressed }) => [st.row, style.project, pressed && style.pressed]}
    >
      <View style={[st.fill, { gap: 6 }]}>
        <View style={[!compact && st.row, space, { gap: 5 }]}>
          <Text style={[st.label, { flexShrink: 1 }]}>{label}</Text>
          <Text style={[style.value, { color: r.seconds ? ink : muted }]}>
            {duration(r.seconds)}
          </Text>
        </View>
        {(r.percent !== null || !!goal) && (
          <View style={[st.wrap, space, { gap: 3 }]}>
            {r.percent !== null && <Hint>{pct(r.percent)}</Hint>}
            {!!goal && (
              <Hint color={r.goal && r.seconds >= r.goal ? mint : dim}>
                {goal}
              </Hint>
            )}
          </View>
        )}
        {report.total > 0 && report.rows.length > 1 && (
          <View accessible={false} style={style.track}>
            <View
              style={{
                backgroundColor: r.id ? sun : muted,
                width: `${(100 * r.seconds) / report.total}%`,
                height: 4,
                borderRadius: 2,
              }}
            />
          </View>
        )}
      </View>
      <Icon name="next" size={16} color={muted} />
    </Pressable>
  );
}
function Pending({ u, b }: { u: UI; b: Bounds }) {
  // Keep the existing unfinished-task list scoped to the visible calendar range.
  if (b.mode === "all")
    return (
      <Hint>미완료 할 일은 하루·한 주·한 달 보기에서 확인할 수 있어요.</Hint>
    );
  const jobs = [];
  for (let d = b.first; d < b.after && d <= u.p.day; d = addDay(d, 1)) {
    for (const item of items(u.s, d, u.t))
      if (item.rule.kind === "job" && !item.done) jobs.push(item);
  }
  if (!jobs.length) return null;
  return (
    <View style={{ gap: 8 }}>
      <Section>이 기간의 미완료 할 일</Section>
      <Card>
        {jobs.map((i) => (
          <Row
            key={i.key}
            title={i.rule.title}
            icon="job"
            note={
              dayLabel(i.day) +
              "  ·  " +
              (i.remaining ? duration(i.remaining) + " 남음" : "예상 시간 소진")
            }
            tap={() => u.go("item", { id: i.key })}
          />
        ))}
      </Card>
    </View>
  );
}
function RecordCard({
  u,
  entry: e,
  report: r,
  detail = false,
}: {
  u: UI;
  entry: Entry;
  report: Usage;
  detail?: boolean;
}) {
  const { s } = u,
    z = s.prefs.zone;
  const project = projectName(s, e.record.project);
  const title = recordName(s, e.record);
  const note = [
    dayOf(e, z, r.bounds.today),
    detail ? e.spans.length + "개 구간" : project,
    live(e) ? "진행 중" : "",
  ]
    .filter(Boolean)
    .join("  ·  ");
  const breaks = detail ? interveningTasks(r, e) : [];
  return (
    <View style={{ gap: 10, marginBottom: 10 }}>
      <Pressable
        accessibilityRole="button"
        accessibilityHint="기록 수정"
        testID={"record-" + e.record.id}
        onPress={() => u.go("record", { id: e.record.id })}
        style={({ pressed }) => [
          st.card,
          { gap: 7, paddingHorizontal: 16 },
          pressed && style.pressed,
        ]}
      >
        <View style={[st.row, { gap: 5 }]}>
          <Text style={[st.label, { flex: 1 }]}>{title}</Text>
          <Text style={[style.value, { maxWidth: "46%" }]}>
            {duration(e.seconds)}
          </Text>
          <Icon name="next" size={16} color={muted} />
        </View>
        <Hint>{note}</Hint>
        {detail &&
          e.spans.map((span, i) => (
            <View
              key={i}
              style={[
                st.wrap,
                space,
                {
                  marginTop: 4,
                  borderLeftColor: e.record.project ? sun : muted,
                  borderLeftWidth: 3,
                  paddingLeft: 9,
                },
              ]}
            >
              <Text style={[st.label, { fontSize: 15 }]}>
                {(i &&
                civil(span.start, z).day !== civil(e.spans[0].start, z).day
                  ? dayLabel(civil(span.start, z).day) + "  "
                  : "") + intervalLabel(span, z)}
              </Text>
              <Hint>{duration(span.end - span.start)}</Hint>
            </View>
          ))}
      </Pressable>
      {breaks.map((other) => (
        <View
          key={other.record.id}
          style={[st.card, { backgroundColor: raised, gap: 5 }]}
        >
          <Text style={[st.label, { fontSize: 15, color: ink }]}>
            {intervalLabel(other.spans[0], z)} {recordName(s, other.record)}
          </Text>
          <Hint>
            {duration(other.seconds)} · {projectName(s, other.record.project)}에
            따로 기록했어요.
          </Hint>
        </View>
      ))}
    </View>
  );
}
export function History({ u }: { u: UI }) {
  const [log, setLog] = useState(false);
  const [mode, choose] = useState<Period>("week");
  const [base, setDate] = useState<string>();
  const [filter, filterBy] = useState<string | null | undefined>();
  const { s, t } = u;
  const report = useReport(s, t, mode, base);
  const b = report.bounds;
  const shift = (d: string) => {
    setDate(d === b.today ? undefined : d);
    filterBy(undefined);
  };
  const selected = report.rows.find((x) => x.id === filter);
  const entries = selected
    ? report.entries.filter((e) => e.record.project === filter)
    : report.entries;
  const controls = (
    <>
      <Tabs log={log} change={setLog} />
      <PeriodBar
        bounds={b}
        choose={(p) => {
          choose(p);
          filterBy(undefined);
        }}
        shift={shift}
      />
    </>
  );
  return (
    <Header title="기록" u={u} scroll={false}>
      {log ? (
        <FlatList
          key={"list-" + mode + b.first}
          data={entries}
          contentContainerStyle={style.content}
          keyboardShouldPersistTaps="handled"
          keyExtractor={(e) => e.record.id}
          ListHeaderComponent={
            <View style={style.cluster}>
              {controls}
              <View style={[st.wrap, space]}>
                <Label>
                  {selected?.title ?? "전체 기록"} · {entries.length}건
                </Label>
                <Text style={[style.value, { color: sun }]}>
                  {hms(selected?.seconds ?? report.total)}
                </Text>
              </View>
              {!!report.rows.length && (
                <ScrollView
                  horizontal
                  showsHorizontalScrollIndicator={false}
                  contentContainerStyle={{ gap: 7 }}
                >
                  <Chip
                    label="전체"
                    selected={!selected}
                    tap={() => filterBy(undefined)}
                  />
                  {report.rows.map((r) => (
                    <Chip
                      key={r.id ?? "_"}
                      label={r.title}
                      selected={selected === r}
                      tap={() => filterBy(r.id)}
                    />
                  ))}
                </ScrollView>
              )}
              <Btn label="수동 기록 추가" tap={() => u.go("manual")} />
            </View>
          }
          ListEmptyComponent={<Hint>이 기간에 저장한 기록이 없어요.</Hint>}
          renderItem={({ item }) => (
            <RecordCard u={u} entry={item} report={report} />
          )}
          ListFooterComponent={<Pending u={u} b={b} />}
        />
      ) : (
        <FlatList
          key={"dashboard-" + mode + b.first}
          data={report.rows}
          contentContainerStyle={style.content}
          keyExtractor={(r) => r.id ?? "_"}
          ListHeaderComponent={
            <View style={style.cluster}>
              {controls}
              <Hero report={report} />
              {!!report.rows.length && (
                <View style={[st.wrap, space, { marginTop: 8 }]}>
                  <Text style={style.head}>프로젝트별 사용 시간</Text>
                  {report.total > 0 && <Hint>전체 대비 비중</Hint>}
                </View>
              )}
            </View>
          }
          renderItem={({ item, index }) => (
            <View
              style={[
                style.block,
                index === 0 && style.first,
                index === report.rows.length - 1 && style.last,
              ]}
            >
              {index > 0 && <View style={st.line} />}
              <ProjectRow r={item} u={u} report={report} />
            </View>
          )}
          ListFooterComponent={
            !report.entries.length ? (
              <Btn label="수동 기록 추가" tap={() => u.go("manual")} />
            ) : undefined
          }
        />
      )}
    </Header>
  );
}
export function Breakdown({ u }: { u: UI }) {
  const { page, s, t } = u,
    id = page.id ?? null;
  const period = page.period ?? "week";
  const report = useReport(s, t, period, page.day);
  const row = report.rows.find((r) => r.id === id);
  const entries = report.entries.filter((e) => e.record.project === id);
  const color = id ? sun : dim;
  const goal = row && progress(row);
  const progressColor = goal && goal.left <= 0 ? mint : sun;
  const emptied = !id && !entries.length;
  return (
    <Header u={u} title="프로젝트 상세" scroll={false}>
      <FlatList
        data={entries}
        keyExtractor={(e) => e.record.id}
        contentContainerStyle={style.content}
        ListHeaderComponent={
          <View style={style.cluster}>
            <View style={[st.row, space]}>
              <Hint>{report.bounds.label}</Hint>
              <Hint>{periodNames[period]} 기준</Hint>
            </View>
            <View style={st.row}>
              <Text style={[st.big, st.fill]}>
                {projectName(s, id)}
                {row?.archived ? " · 보관" : ""}
              </Text>
            </View>
            <Card>
              <View style={[st.wrap, space]}>
                <Hint>사용 시간 · 기록 {entries.length}건</Hint>
                {row?.percent != null && <Hint>전체의 {row.percent}%</Hint>}
              </View>
              <DurationText
                seconds={row?.seconds ?? 0}
                color={color}
                size={40}
              />
            </Card>
            {!!goal && !!row?.goal && (
              <Card>
                <View style={[st.wrap, space]}>
                  <Label>주간 목표 {duration(row.goal)}</Label>
                  <Text style={[style.head, { color: progressColor }]}>
                    {goal.percent}%
                  </Text>
                </View>
                <View style={[style.bar, { height: 10 }]}>
                  <View
                    style={{
                      backgroundColor: progressColor,
                      width: (goal.fraction * 100 + "%") as `${number}%`,
                    }}
                  />
                </View>
                <Text style={[st.label, { color: progressColor }]}>
                  {goal.left === 0
                    ? "목표 달성"
                    : duration(Math.abs(goal.left)) +
                      (goal.left > 0 ? " 남음" : " 초과")}
                </Text>
              </Card>
            )}
            {id && period === "week" && !goal && (
              <Hint>정해 둔 주간 목표가 없어요.</Hint>
            )}
            {!id && !emptied && (
              <Hint>기록을 누르면 프로젝트를 지정할 수 있어요.</Hint>
            )}
            {!!entries.length && (
              <Text style={style.head}>
                {id ? "프로젝트 기록" : "미분류 기록"}
              </Text>
            )}
          </View>
        }
        ListEmptyComponent={
          <View style={style.cluster}>
            <Hint>
              {emptied
                ? "미분류 기록을 모두 정리했어요."
                : report.bounds.current
                  ? "몰입을 마치면 여기에 기록돼요."
                  : "이 기간에는 기록이 없어요."}
            </Hint>
            <Btn label="대시보드로 돌아가기" tap={u.back} />
          </View>
        }
        renderItem={({ item }) => (
          <RecordCard u={u} entry={item} report={report} detail />
        )}
      />
    </Header>
  );
}
function useReport(s: UI["s"], t: number, mode: Period, base?: string) {
  const clock = s.focus || s.task ? t : civil(t, s.prefs.zone).day;
  // Without an open session the report only changes on edits and calendar rollover.
  return useMemo(() => usage(s, t, mode, base), [s, mode, base, clock]);
}
const style = StyleSheet.create({
  content: { ...st.content, paddingTop: 0, gap: 0, paddingHorizontal: 19 },
  cluster: { gap: 12, marginBottom: 12 },
  smallTitle: { fontSize: 16, color: ink, fontWeight: "600" },
  track: {
    height: 4,
    backgroundColor: "#3B3B4B",
    borderRadius: 2,
    overflow: "hidden",
    marginTop: 3,
  },
  head: { fontSize: 19, fontWeight: "800", color: ink, letterSpacing: -0.45 },
  tabs: {
    flexDirection: "row",
    borderBottomWidth: StyleSheet.hairlineWidth,
    borderColor: "#373744",
    gap: 19,
  },
  tab: {
    minHeight: touchSize,
    minWidth: touchSize,
    alignItems: "center",
    borderBottomWidth: 3,
    borderBottomColor: "transparent",
    justifyContent: "center",
    paddingHorizontal: 2,
  },
  period: {
    minHeight: touchSize,
    flex: 1,
    borderRadius: radius.small,
    alignItems: "center",
    justifyContent: "center",
    padding: 4,
  },
  periods: {
    backgroundColor: panel,
    borderRadius: radius.control,
    padding: 4,
    gap: 8,
    flexDirection: "row",
    flexWrap: "wrap",
  },
  bar: {
    height: 12,
    borderRadius: 4,
    overflow: "hidden",
    backgroundColor: "#444451",
    flexDirection: "row",
    marginVertical: 3,
  },
  project: { minHeight: 76, paddingVertical: 15, gap: 8 },
  block: { paddingHorizontal: 16, backgroundColor: panel },
  first: {
    borderTopLeftRadius: radius.card,
    borderTopRightRadius: radius.card,
    paddingTop: 3,
  },
  last: {
    borderBottomLeftRadius: radius.card,
    borderBottomRightRadius: radius.card,
    paddingBottom: 3,
    marginBottom: 10,
  },
  value: {
    fontSize: 17,
    color: ink,
    fontWeight: "700",
    fontVariant: ["tabular-nums"],
  },
  pressed: { opacity: 0.65 },
});
