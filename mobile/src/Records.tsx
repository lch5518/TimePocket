import { useState } from "react";
import { View, Text } from "react-native";
import { civil, dayLabel, duration, hms, instant, nowSec } from "./clock";
import {
  Header,
  Row,
  Btn,
  Section,
  Hint,
  Card,
  Chip,
  Field,
  PickTime,
  report,
  confirm,
  st,
  sun,
  dim,
  type UI,
} from "./ui";
import { manual, manualGaps, finish } from "./actions";
import { elapsed } from "./plan";
import { intervalLabel } from "./usage";
function Projects({
  u,
  id,
  set,
}: {
  u: UI;
  id: string | null;
  set: (id: string | null) => void;
}) {
  return (
    <View style={st.wrap}>
      <Chip label="미분류" selected={!id} tap={() => set(null)} />
      {u.s.projects
        .filter((x) => !x.archived || x.id === id)
        .map((x) => (
          <Chip
            key={x.id}
            label={x.title}
            selected={id === x.id}
            tap={() => set(x.id)}
          />
        ))}
      <Chip
        label="＋ 새 프로젝트"
        tap={() => u.go("project", { onCreated: set })}
      />
    </View>
  );
}
export function RecordPage({ u }: { u: UI }) {
  const { s, t, page, go, save } = u,
    z = s.prefs.zone,
    r = s.sessions.find((x) => x.id === page.id);
  const [title, setTitle] = useState(r?.title ?? ""),
    [memo, setMemo] = useState(r?.memo ?? ""),
    [project, setProject] = useState(r?.project ?? null);
  if (!r)
    return (
      <Header u={u} title="기록">
        <Hint>해당 기록을 찾지 못했어요.</Hint>
      </Header>
    );
  const active = s.focus === r.id || s.task === r.id;
  const persist = (end = false) =>
    save(
      (d) => {
        const x = d.sessions.find((v) => v.id === r.id)!;
        Object.assign(x, { title: title.trim(), memo: memo.trim(), project });
        if (end) finish(d, nowSec());
      },
      end ? u.home : u.back,
    );
  return (
    <Header u={u} title={active ? "몰입 기록" : "기록 수정"}>
      <Text style={[st.number, { color: sun }]}>{hms(elapsed(r, t))}</Text>
      <Hint>{r.spans.length}개 구간</Hint>
      <Field
        label="기록 이름"
        value={title}
        onChangeText={setTitle}
        placeholder="이름은 나중에 정해도 돼요"
      />
      <Field
        label="다음에 이어 할 일"
        placeholder="메모를 한 줄 남겨 보세요"
        value={memo}
        maxLength={240}
        onChangeText={setMemo}
      />
      <Section>프로젝트</Section>
      <Projects u={u} id={project} set={setProject} />
      {project !== r.project && (
        <Hint>이 기록의 모든 구간이 함께 옮겨져요.</Hint>
      )}
      <Btn label="저장" color={sun} tap={() => persist()} />
      {s.focus === r.id && !s.task && (
        <Btn label="저장하고 몰입 마치기" tap={() => persist(true)} />
      )}
      <Section>기록 구간</Section>
      <Card>
        {r.spans.map((span, i) => (
          <View key={i}>
            {span.end !== null && !active ? (
              <Row
                title={intervalLabel(
                  { start: span.start, end: span.end, ongoing: false },
                  z,
                )}
                note={
                  dayLabel(civil(span.start, z).day) +
                  "  ·  " +
                  duration(span.end - span.start)
                }
                tap={() => go("manual", { id: r.id, index: i })}
              />
            ) : (
              <Hint>
                {dayLabel(civil(span.start, z).day)} ·{" "}
                {intervalLabel(
                  {
                    start: span.start,
                    end: span.end ?? t,
                    ongoing: span.end === null,
                  },
                  z,
                )}
              </Hint>
            )}
          </View>
        ))}
      </Card>
      {!active && (
        <Btn
          label="기록 삭제"
          sub={dim}
          icon="trash"
          tap={() =>
            confirm(
              "기록을 삭제할까요?",
              "이 기록의 모든 구간이 삭제돼요.",
              "삭제",
              () =>
                save((d) => {
                  d.sessions = d.sessions.filter((x) => x.id !== r.id);
                }, u.back),
              true,
            )
          }
        />
      )}
    </Header>
  );
}
export function Manual({ u }: { u: UI }) {
  const { s, t, page, save } = u,
    z = s.prefs.zone,
    rec = s.sessions.find((x) => x.id === page.id),
    span = rec?.spans[page.index ?? 0];
  const a = civil(span?.start ?? t - 1800, z),
    b = civil(span?.end ?? t, z);
  const [d1, D1] = useState(a.day),
    [d2, D2] = useState(b.day),
    [m1, M1] = useState(a.minute),
    [m2, M2] = useState(b.minute);
  const [title, T] = useState(""),
    [project, P] = useState<string | null>(null);
  const commit = () => {
    try {
      const range = {
        start:
          instant(d1, m1, z) +
          (span && a.day === d1 && a.minute === m1 ? a.sec : 0),
        end:
          instant(d2, m2, z) +
          (span && b.day === d2 && b.minute === m2 ? b.sec : 0),
      };
      const { overlap } = manualGaps(s, range, t, span);
      const write = () =>
        save(
          (d) =>
            manual(
              d,
              range,
              nowSec(),
              title.trim(),
              project,
              rec ? { id: rec.id, index: page.index! } : undefined,
            ),
          u.back,
        );
      if (overlap)
        confirm(
          duration(overlap) + " 겹쳐요",
          "다른 기록을 제외하고 빈 구간만 저장할까요?",
          "빈 구간만 저장",
          write,
        );
      else write();
    } catch (e) {
      report(e);
    }
  };
  return (
    <Header u={u} title={rec ? "구간 수정" : "수동 기록"}>
      {!rec && (
        <Field
          label="기록 이름"
          value={title}
          onChangeText={T}
          placeholder="무엇에 몰입했나요?"
        />
      )}
      <View style={st.row}>
        <PickTime label="시작 날짜" date={d1} set={D1} />
        <PickTime label="시작" minute={m1} set={M1} />
      </View>
      <View style={st.row}>
        <PickTime label="종료 날짜" date={d2} set={D2} />
        <PickTime label="종료" minute={m2} set={M2} />
      </View>
      <Hint>{z} 기준으로 이미 지난 시간만 기록해요.</Hint>
      {!rec && (
        <>
          <Section>프로젝트</Section>
          <Projects u={u} id={project} set={P} />
        </>
      )}
      <Btn label="저장" color={sun} tap={commit} />
    </Header>
  );
}
