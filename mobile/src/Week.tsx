import React, { useState } from "react";
import { Text, View } from "react-native";
import {
  Header,
  Row,
  Btn,
  Section,
  Label,
  Hint,
  Card,
  Line,
  Round,
  Field,
  DurationField,
  report,
  confirm,
  st,
  dim,
  sun,
  type UI,
} from "./ui";
import {
  civil,
  addDay,
  dayLabel,
  checkedMinutes,
  durationInput,
  days,
  weekOf,
  duration,
} from "./clock";
import { freshWeek, uid, type Week } from "./data";
import { checkedTitle } from "./projects";
import { projectTotals, weekBudget } from "./plan";
export function WeekPage({ u }: { u: UI }) {
  const { s, t, save, go } = u;
  const [week, W] = useState(
      weekOf(civil(t, s.prefs.zone).day, s.prefs.weekStart),
    ),
    [idea, I] = useState("");
  const w = s.weeks[week] ?? freshWeek();
  const { a, b, budget } = weekBudget(s, week, t);
  const left =
    budget - Object.values(w.goals).reduce((sum, n) => sum + n * 60, 0);
  const patch = (fn: (w: Week) => void) =>
    save((d) => {
      fn((d.weeks[week] ??= freshWeek()));
    });
  const next = addDay(week, 7);
  const totals = new Map(projectTotals(s, t, a, Math.min(t, b)));
  const unassigned = totals.get(null) ?? 0;
  return (
    <Header u={u} title="이번 주">
      <View style={[st.row, { justifyContent: "space-between" }]}>
        <Round label="지난주" icon="back" tap={() => W(addDay(week, -7))} />
        <Label>{dayLabel(week)}부터</Label>
        <Round label="다음 주" icon="next" tap={() => W(next)} />
      </View>
      <Card>
        <Hint>이번 주 다짐</Hint>
        <Text style={[st.big, { fontSize: 24 }]}>
          {w.note || "어떻게 보내고 싶나요?"}
        </Text>
        <View style={st.wrap}>
          {w.themes.map((name, i) =>
            name ? (
              <Hint key={i} color={sun}>
                {days[(i + s.prefs.weekStart) % 7]} · {name}
              </Hint>
            ) : null,
          )}
        </View>
        <Btn
          label="다짐과 요일 주제 편집"
          tap={() => go("themes", { day: week })}
        />
      </Card>
      <Section>프로젝트 목표</Section>
      <Card>
        {s.projects
          .filter(
            (x) =>
              !x.archived || w.goals[x.id] !== undefined || totals.has(x.id),
          )
          .map((x) => {
            const used = totals.get(x.id) ?? 0;
            const goal = w.goals[x.id] * 60;
            return (
              <React.Fragment key={x.id}>
                <Row
                  title={x.title + (x.archived ? " · 보관" : "")}
                  note={
                    goal
                      ? duration(used) +
                        " / " +
                        duration(goal) +
                        "  ·  " +
                        (goal === used
                          ? "목표 달성"
                          : duration(Math.abs(goal - used)) +
                            (goal > used ? " 남음" : " 초과"))
                      : duration(used) + " 사용"
                  }
                  icon="week"
                  color={sun}
                  tap={() => go("project", { id: x.id, day: week })}
                />
                <Line />
              </React.Fragment>
            );
          })}
        {unassigned > 0 && <Hint>미분류 기록 · {duration(unassigned)}</Hint>}
        <Btn
          label="프로젝트 추가"
          color={sun}
          tap={() => go("project", { day: week })}
        />
        {s.prefs.bed === null ? (
          <Hint>
            생활 시간을 정하면 이번 주에 배분할 수 있는 시간을 계산해요.
          </Hint>
        ) : (
          <Hint color={left < 0 ? sun : dim}>
            배분 가능 {duration(Math.max(0, budget))} ·{" "}
            {left < 0 ? "초과" : "미배정"} {duration(Math.abs(left))}
          </Hint>
        )}
        <Hint>목표는 오늘 쓸 수 있는 시간에서 빼지 않아요.</Hint>
        {!!Object.keys(w.goals).length && (
          <Btn
            label="다음 주에 목표 복사"
            tap={() =>
              confirm(
                "다음 주에도 같은 목표를 쓸까요?",
                "같은 프로젝트의 다음 주 목표를 덮어써요. 기록과 미완료 업무는 복사하지 않아요.",
                "복사",
                () =>
                  save(
                    (d) => {
                      Object.assign(
                        (d.weeks[next] ??= freshWeek()).goals,
                        w.goals,
                      );
                    },
                    () => W(next),
                  ),
              )
            }
          />
        )}
      </Card>
      {s.projects.some((x) => x.archived) && (
        <>
          <Section>보관한 프로젝트</Section>
          {s.projects
            .filter((x) => x.archived)
            .map((x) => (
              <Row
                key={x.id}
                title={x.title}
                tap={() => go("project", { id: x.id, day: week })}
              />
            ))}
        </>
      )}
      <Section>아이디어</Section>
      <Card>
        {w.ideas.map((x, i) => (
          <View key={i} style={st.row}>
            <View style={st.fill}>
              <Row
                title={x}
                note="프로젝트로 만들기"
                tap={() => go("project", { day: week, idea: x, index: i })}
              />
            </View>
            <Round
              icon="close"
              label="아이디어 삭제"
              tap={() =>
                confirm(
                  "삭제할까요?",
                  x,
                  "삭제",
                  () =>
                    patch((v) => {
                      v.ideas.splice(i, 1);
                    }),
                  true,
                )
              }
            />
          </View>
        ))}
        <Field
          label="떠오른 생각"
          placeholder="나중에 하고 싶은 일"
          value={idea}
          onChangeText={I}
        />
        <Btn
          label="아이디어 추가"
          disabled={!idea.trim()}
          tap={() => {
            if (patch((v) => v.ideas.push(idea.trim()))) I("");
          }}
        />
      </Card>
    </Header>
  );
}
export function ProjectPage({ u }: { u: UI }) {
  const { page, s, t, save } = u;
  const week =
    page.day ?? weekOf(civil(t, s.prefs.zone).day, s.prefs.weekStart);
  const original = s.projects.find((p) => p.id === page.id);
  const [title, T] = useState(original?.title ?? page.idea ?? "");
  const [v, V] = useState(durationInput(s.weeks[week]?.goals[page.id!] ?? 0));
  function commit() {
    try {
      const name = checkedTitle(s, title, page.id);
      const id = original?.id ?? uid();
      const goal = checkedMinutes(v, "week");
      save(
        (d) => {
          if (original) d.projects.find((x) => x.id === id)!.title = name;
          else d.projects.push({ id, title: name, archived: false });
          const w = (d.weeks[week] ??= freshWeek());
          if (goal) w.goals[id] = goal;
          else delete w.goals[id];
          if (page.index !== undefined) w.ideas.splice(page.index, 1);
        },
        () => {
          page.onCreated?.(id);
          u.back();
        },
      );
    } catch (e) {
      report(e);
    }
  }
  return (
    <Header u={u} title={original ? "프로젝트 수정" : "새 프로젝트"}>
      <Field
        label="이름"
        placeholder="예) 동네 지도 앱"
        value={title}
        onChangeText={T}
      />
      <Hint>{dayLabel(week)}부터 일주일</Hint>
      <DurationField v={v} set={V} label="주간 목표" />
      <Hint>비워 두거나 0으로 두면 목표 없이 기록만 모아요.</Hint>
      <Btn color={sun} label="저장" tap={commit} />
      {original && (
        <Btn
          label={original.archived ? "보관 해제" : "프로젝트 보관"}
          tap={() =>
            save((d) => {
              d.projects.find((x) => x.id === original.id)!.archived =
                !original.archived;
            }, u.back)
          }
        />
      )}
    </Header>
  );
}
export function Themes({ u }: { u: UI }) {
  const day = u.page.day!,
    w = u.s.weeks[day] ?? freshWeek();
  const [note, N] = useState(w.note),
    [themes, T] = useState(w.themes);
  return (
    <Header u={u} title="한 주의 리듬">
      <Field
        label="이번 주 다짐"
        value={note}
        onChangeText={N}
        placeholder="예) 매일 한 가지씩 완성하기"
      />
      {themes.map((theme, i) => (
        <Field
          key={i}
          label={dayLabel(addDay(day, i))}
          value={theme}
          onChangeText={(v) => T(themes.map((x, j) => (i === j ? v : x)))}
          placeholder="집중, 창작, 여유…"
        />
      ))}
      <Btn
        label="저장"
        color={sun}
        tap={() =>
          u.save((d) => {
            Object.assign((d.weeks[day] ??= freshWeek()), { note, themes });
          }, u.back)
        }
      />
    </Header>
  );
}
