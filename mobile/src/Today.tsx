import React, { useState } from "react";
import { View, Text, Alert } from "react-native";
import {
  Header,
  Row,
  Btn,
  Label,
  Hint,
  Card,
  Chip,
  Line,
  Round,
  Toggle,
  Field,
  PickTime,
  DurationField,
  DurationText,
  report,
  confirm,
  st,
  mint,
  sun,
  dim,
  type UI,
} from "./ui";
import {
  checkedMinutes,
  durationInput,
  dayLabel,
  days,
  at,
  duration,
  addDay,
  weekday,
  clock,
  hms,
  civil,
  nowSec,
} from "./clock";
import {
  elapsed,
  lookup,
  items,
  plan,
  editRule,
  type Item,
  windowFor,
} from "./plan";
import {
  focus,
  open,
  task,
  complete,
  ignore,
  switchTask,
  stopTask,
  setRemaining,
  resume,
  start,
  pause,
} from "./actions";
import { type Rule, uid } from "./data";
import { recordName } from "./projects";
export function Menu({ u }: { u: UI }) {
  const { s, t, go, p } = u;
  const x = task(s) || focus(s);
  return (
    <Header u={u} title="목록">
      {x && (
        <Card>
          <Row
            icon="time"
            title={recordName(s, x)}
            note={
              (open(x) ? "기록 중" : "일시정지") + "  ·  " + hms(elapsed(x, t))
            }
            tap={() =>
              x.task ? go("item", { id: x.task }) : go("record", { id: x.id })
            }
          />
          {open(x) && !x.task && (
            <Btn
              label="잠시 멈추기"
              tap={() => u.save((d) => pause(d, nowSec()), u.home)}
            />
          )}
        </Card>
      )}
      <Card>
        <Row
          id="today"
          icon="today"
          title="오늘 할 일"
          note={dayLabel(p.day) + "  ·  일정과 남은 시간"}
          tap={() => go("today")}
        />
        <Line />
        <Row
          id="week"
          icon="week"
          color={sun}
          title="이번 주"
          note="프로젝트 목표, 요일 주제와 아이디어"
          tap={() => go("week")}
        />
        <Line />
        <Row
          id="history"
          icon="history"
          title="기록"
          note="프로젝트별 사용 시간과 내역"
          tap={() => go("history")}
        />
      </Card>
      <Card>
        <Row
          icon="star"
          title="내 불꽃"
          note={s.prefs.skin === "sun" ? "햇살 불꽃" : "별빛 불꽃"}
          tap={() => go("skin")}
        />
        <Line />
        <Row
          id="settings"
          icon="settings"
          color={dim}
          title="설정"
          note="생활 시간, 알림과 백업"
          tap={() => go("settings")}
        />
      </Card>
      {s.prefs.bed === null && (
        <Btn label="기상·취침 시각 정하기" tap={() => go("sleep")} />
      )}
      {!!u.status && <Hint color={sun}>{u.status}</Hint>}
    </Header>
  );
}
const repeatLabel = (r: Rule) =>
  r.repeat.length === 7
    ? "매일"
    : r.repeat.length
      ? "매주 " + r.repeat.map((x) => days[x]).join("·")
      : "";
function info(i: Item) {
  const r = i.rule;
  const bits =
    r.kind === "fixed"
      ? [
          clock(r.start) +
            " – " +
            clock(r.end) +
            (r.end < r.start ? " (+1일)" : ""),
          r.travel ? "이동 " + r.travel + "분" : "",
        ]
      : [
          r.deadline === null ? "" : clock(r.deadline) + " 마감",
          i.done ? "" : duration(i.remaining) + " 남음",
          r.priority ? "우선" : "",
        ];
  return [...bits, repeatLabel(r)].filter(Boolean).join("  ·  ");
}
export function Today({ u }: { u: UI }) {
  const { s, t, p, go } = u;
  const [chosen, setDay] = useState<string | null>(u.page.day ?? null);
  const day = chosen ?? p.day,
    live = day === p.day,
    zone = s.prefs.zone;
  const all = live ? p.today : items(s, day, t);
  const jobs = all
    .slice()
    .sort(
      (a, b) =>
        Number(a.done) - Number(b.done) ||
        (a.rule.kind === "fixed" ? a.start : a.deadline) -
          (b.rule.kind === "fixed" ? b.start : b.deadline),
    );
  const due = p.due,
    first = p.events.find((e) => e.time > t);
  const active = task(s);
  const ignoreNow = () => {
    const affected = p.events
      .filter((e) => e.time <= t)
      .map((e) => "‘" + e.title + "’")
      .join(", ");
    confirm(
      "몰입을 계속할까요?",
      (affected ? affected + " 일정이 늦어질 수 있어요. " : "") +
        "일정과 취침 시간은 그대로 유지돼요.",
      "계속하기",
      () =>
        u.save((d) => {
          for (const e of p.events) if (e.time <= t) ignore(d, e.id);
          if (d.focus) resume(d, nowSec());
          else start(d, nowSec());
        }, u.home),
    );
  };
  return (
    <Header u={u} title="오늘 할 일">
      <View style={[st.row, { justifyContent: "space-between" }]}>
        <Round
          label="이전 날"
          icon="back"
          tap={() => setDay(addDay(day, -1))}
        />
        <Chip label={dayLabel(day)} selected={live} tap={() => setDay(null)} />
        <Round label="다음 날" icon="next" tap={() => setDay(addDay(day, 1))} />
      </View>
      {!live && <Btn label="오늘로 돌아가기" tap={() => setDay(null)} />}
      {live && (
        <Card>
          {p.known ? (
            <>
              <View style={[st.wrap, { alignItems: "flex-start" }]}>
                <View style={{ flexGrow: 1, flexBasis: 130, gap: 4 }}>
                  <Hint>지금 연속으로</Hint>
                  <DurationText seconds={p.free} color={sun} size={26} />
                </View>
                <View style={{ flexGrow: 1, flexBasis: 130, gap: 4 }}>
                  <Hint>
                    {s.prefs.bed === null ? "자정까지 총 여유" : "오늘 총 여유"}
                  </Hint>
                  <DurationText seconds={p.total} size={26} />
                </View>
              </View>
              <Line />
              <Hint>
                {at(t, zone)} 기준 ·{" "}
                {p.sleep
                  ? "다음 기상 " + at(p.next, zone)
                  : p.free > 0
                    ? at(t + p.free, zone) + "까지 몰입 가능"
                    : "지금은 여유가 없어요."}
              </Hint>
              {first && (
                <Hint>
                  다음 일정 · {at(first.time, zone)} {first.title}
                </Hint>
              )}
              {p.shortage > 0 && (
                <Hint color={sun}>
                  마감까지 {duration(p.shortage)} 부족해요. 할 일의 예상
                  시간이나 마감을 조정해 주세요.
                </Hint>
              )}
              {p.overlap > 0 && (
                <Hint color={sun}>
                  고정 일정이 {duration(p.overlap)} 겹쳐요. 한 번만 계산했어요.
                </Hint>
              )}
              {!p.free && !active && (
                <Btn
                  label={
                    open(focus(s))
                      ? "영향 확인 후 몰입 유지"
                      : "영향 확인 후 몰입하기"
                  }
                  tap={ignoreNow}
                />
              )}
            </>
          ) : (
            <>
              <Label>내가 쓸 수 있는 시간</Label>
              <Hint>
                취침 시각이나 다음 일정을 알려주면 지금부터 쓸 수 있는 시간을
                계산해요.
              </Hint>
            </>
          )}
          {s.prefs.bed === null && (
            <Btn label="생활 시간 설정" tap={() => go("sleep")} />
          )}
        </Card>
      )}
      <Btn
        label="일정 추가"
        id="add"
        color={sun}
        tap={() => go("rule", { day })}
      />
      {live && active && (
        <Card>
          <Row
            title={active.title}
            note="진행 중  ·  남은 시간 수정"
            icon="time"
            tap={() => go("item", { id: active.task! })}
          />
        </Card>
      )}
      {live && !active && due?.item && !all.some((i) => i.key === due.id) && (
        <Card>
          <Row
            title={due.title}
            note="진행 중인 일정"
            tap={() => go("item", { id: due.id })}
          />
        </Card>
      )}
      {jobs.length > 0 ? (
        <Card>
          {jobs.map((i, j) => (
            <React.Fragment key={i.key}>
              {j > 0 && <Line />}
              <Row
                title={i.rule.title}
                note={
                  info(i) +
                  (live &&
                  i.rule.kind === "job" &&
                  !i.done &&
                  i.key !== active?.task
                    ? "\n" +
                      (p.reserve[i.key] <= t
                        ? "지금 시작"
                        : at(p.reserve[i.key], zone) + " 시작 권장")
                    : "")
                }
                icon={
                  i.done ? "check" : i.rule.kind === "fixed" ? "today" : "job"
                }
                color={i.done ? mint : sun}
                tap={() => go("item", { id: i.key })}
              />
            </React.Fragment>
          ))}
        </Card>
      ) : (
        <Hint>
          등록한 일정이 없어요. 꼭 해야 하는 일부터 하나만 적어 보세요.
        </Hint>
      )}
      {live && (
        <Hint>
          약속과 이동 시간을 비워 두고 마감부터 거꾸로 배치해요. 주간 목표는
          차감하지 않아요.
        </Hint>
      )}
    </Header>
  );
}
export function ItemPage({ u }: { u: UI }) {
  const { s, t, save, go, page } = u;
  const item = lookup(s, page.id!, t);
  const [v, set] = useState(
    durationInput(Math.ceil((item?.remaining ?? 0) / 60)),
  );
  if (!item)
    return (
      <Header u={u} title="일정">
        <Hint>저장된 일정이 변경됐어요.</Hint>
      </Header>
    );
  const { rule: r, key, day, done } = item;
  const active = task(s),
    running = active?.task === key,
    job = r.kind === "job";
  const del = (scope: "once" | "future") =>
    save((d) => editRule(d, item, null, scope), u.back);
  return (
    <Header u={u} title={job ? "할 일" : "고정 일정"}>
      <Hint>{dayLabel(day)}</Hint>
      <Text style={st.big}>{r.title}</Text>
      <Hint>{info(item)}</Hint>
      {done ? (
        <Btn
          label="완료 취소"
          tap={() =>
            save((d) => {
              delete d.done[key];
              d.ignored = d.ignored.filter((x) => x !== key);
            }, u.back)
          }
        />
      ) : (
        <>
          {job && !active && (
            <Btn
              color={sun}
              label="할 일 시작"
              tap={() => save((d) => switchTask(d, key, nowSec()), u.home)}
            />
          )}
          <Btn
            color={running || !job ? mint : undefined}
            label={job ? "완료했어요" : "일정 마치기"}
            tap={() =>
              save((d) => complete(d, key, nowSec()), running ? u.home : u.back)
            }
          />
          {job && (
            <Card>
              <Hint>지금 남은 시간 · {duration(item.remaining)}</Hint>
              <DurationField v={v} set={set} label="남은 시간 조정" />
              <Btn
                label="남은 시간 저장"
                tap={() =>
                  save(
                    (d) => setRemaining(d, key, checkedMinutes(v), nowSec()),
                    u.back,
                  )
                }
              />
            </Card>
          )}
          {running && (
            <Btn
              label="미완료로 두고 멈추기"
              tap={() => save((d) => stopTask(d, nowSec()), u.home)}
            />
          )}
        </>
      )}
      {!running && (
        <>
          {!done && (
            <Btn label="일정 수정" tap={() => go("rule", { day, id: key })} />
          )}
          <Btn
            sub={dim}
            icon="trash"
            label="일정 삭제"
            tap={() =>
              r.repeat.length
                ? Alert.alert("반복 일정 삭제", "지난 기록은 유지돼요.", [
                    { text: "취소", style: "cancel" },
                    { text: "이번만", onPress: () => del("once") },
                    {
                      text: "이후 모두",
                      style: "destructive",
                      onPress: () => del("future"),
                    },
                  ])
                : confirm(
                    "이 일정을 삭제할까요?",
                    r.title,
                    "삭제",
                    () => del("once"),
                    true,
                  )
            }
          />
        </>
      )}
    </Header>
  );
}
export function RulePage({ u }: { u: UI }) {
  const { s, t, page, p, save } = u,
    original = page.id ? lookup(s, page.id, t) : undefined;
  const [r, set] = useState<Rule>(() =>
    original
      ? { ...original.rule, day: original.day }
      : {
          title: "",
          id: uid(),
          day: page.day ?? p.day,
          kind: "job",
          start:
            (Math.ceil(civil(t, s.prefs.zone).minute / 30) * 30 + 30) % 1440,
          end: (Math.ceil(civil(t, s.prefs.zone).minute / 30) * 30 + 90) % 1440,
          travel: 0,
          minutes: 30,
          deadline: null,
          priority: false,
          repeat: [],
          skip: [],
          until: null,
        },
  );
  const [v, setEstimate] = useState(durationInput(r.minutes));
  const [scope, scopeSet] = useState<"once" | "future">("once");
  const [travel, travelSet] = useState(String(r.travel));
  const patch = (x: Partial<Rule>) => set((prev) => ({ ...prev, ...x }));
  const fixed = r.kind === "fixed",
    series = !!original?.rule.repeat.length;
  const commit = () => {
    try {
      const data = {
        ...r,
        title: r.title.trim(),
        minutes: fixed ? 30 : checkedMinutes(v),
        travel: fixed ? Number(travel) : 0,
      };
      if (!data.title) throw Error("이름을 입력해 주세요.");
      if (fixed && data.start === data.end)
        throw Error("시작과 종료 시각을 다르게 선택해 주세요.");
      if (
        !Number.isInteger(data.travel) ||
        data.travel < 0 ||
        data.travel > 720
      )
        throw Error("이동 시간은 0부터 720분까지 입력해 주세요.");
      if (
        data.repeat.length &&
        !data.repeat.includes(weekday(data.day)) &&
        (!series || scope === "future")
      )
        throw Error("선택한 날짜의 요일을 반복에 포함해 주세요.");
      const apply = (d: typeof s) => {
        if (original) editRule(d, original, data, scope);
        else d.rules.push(data);
      };
      const write = () =>
        save(apply, () => {
          if (original || (page.day && r.day !== page.day)) {
            u.home();
            u.go("today", { day: r.day });
          } else u.back();
        });
      const sample = JSON.parse(JSON.stringify(s));
      apply(sample);
      const result = plan(
        sample,
        r.day === p.day ? t : windowFor(s, r.day).start,
        r.day,
      );
      if (result.shortage || result.overlap)
        confirm(
          "일정을 확인해 주세요",
          [
            result.shortage
              ? "마감까지 " + duration(result.shortage) + " 부족해요."
              : "",
            result.overlap
              ? "고정 일정이 " + duration(result.overlap) + " 겹쳐요."
              : "",
          ]
            .filter(Boolean)
            .join(" "),
          "그대로 저장",
          write,
        );
      else write();
    } catch (e) {
      report(e);
    }
  };
  return (
    <Header u={u} title={original ? "일정 수정" : "일정 추가"}>
      {!original && (
        <View style={st.row}>
          <Chip
            label="할 일"
            selected={!fixed}
            tap={() => patch({ kind: "job" })}
          />
          <Chip
            label="고정 일정"
            selected={fixed}
            tap={() => patch({ kind: "fixed" })}
          />
        </View>
      )}
      <Hint>
        {fixed
          ? "시작과 끝이 정해진 약속이나 운동을 지켜요."
          : "마감과 예상 시간으로 언제 시작할지 계산해요."}
      </Hint>
      <Field
        label="이름"
        value={r.title}
        placeholder={fixed ? "예) 저녁 운동" : "예) 제안서 보내기"}
        onChangeText={(title) => patch({ title })}
      />
      {!series ? (
        <View style={st.row}>
          <PickTime
            label="날짜"
            date={r.day}
            set={(day: string) => patch({ day })}
          />
        </View>
      ) : (
        <Hint>{dayLabel(r.day)}</Hint>
      )}
      {fixed ? (
        <>
          <View style={st.row}>
            <PickTime
              label="시작"
              minute={r.start}
              set={(start: number) => patch({ start })}
            />
            <PickTime
              label="종료"
              minute={r.end}
              set={(end: number) => patch({ end })}
            />
          </View>
          {r.end < r.start && <Hint>다음 날에 끝나는 일정이에요.</Hint>}
          <Field
            keyboardType="number-pad"
            label="이동·준비 시간 (분)"
            value={travel}
            onChangeText={travelSet}
            selectTextOnFocus
          />
        </>
      ) : (
        <>
          <DurationField v={v} set={setEstimate} />
          <Toggle
            label="마감 시각 지정"
            value={r.deadline !== null}
            set={(x) =>
              patch({
                deadline: x
                  ? (civil(t, s.prefs.zone).minute + 60) % 1440
                  : null,
              })
            }
          />
          {r.deadline !== null ? (
            <View style={st.row}>
              <PickTime
                label="마감"
                minute={r.deadline}
                set={(deadline: number) => patch({ deadline })}
              />
            </View>
          ) : (
            <Hint>
              {s.prefs.bed === null
                ? "취침 설정 전에는 자정까지로 계산해요."
                : "취침 시각까지 마칠 수 있게 배치해요."}
            </Hint>
          )}
          <Toggle
            label="같은 마감이면 우선하기"
            value={r.priority}
            set={(priority) => patch({ priority })}
          />
        </>
      )}
      {series && (
        <View style={st.row}>
          <Chip
            label="이번만 수정"
            selected={scope === "once"}
            tap={() => scopeSet("once")}
          />
          <Chip
            label="이후 모두 수정"
            selected={scope === "future"}
            tap={() => scopeSet("future")}
          />
        </View>
      )}
      {(!series || scope === "future") && (
        <>
          <Toggle
            label="요일 반복"
            value={!!r.repeat.length}
            set={(x) => patch({ repeat: x ? [weekday(r.day)] : [] })}
          />
          {!!r.repeat.length && (
            <View style={st.wrap}>
              {days.map((x, i) => (
                <Chip
                  key={x}
                  label={x}
                  selected={r.repeat.includes(i)}
                  tap={() =>
                    patch({
                      repeat: r.repeat.includes(i)
                        ? r.repeat.filter((v) => v !== i)
                        : [...r.repeat, i].sort(),
                    })
                  }
                />
              ))}
              <Chip
                label="매일"
                selected={r.repeat.length === 7}
                tap={() => patch({ repeat: [0, 1, 2, 3, 4, 5, 6] })}
              />
            </View>
          )}
        </>
      )}
      <Btn id="save-rule" label="저장" color={sun} tap={commit} />
    </Header>
  );
}
