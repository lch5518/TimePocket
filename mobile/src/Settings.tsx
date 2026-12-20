import { useState, useEffect } from "react";
import { Alert, Linking, View, Platform } from "react-native";
import { Directory, File, Paths } from "expo-file-system";
import * as Sharing from "expo-sharing";
import * as Picker from "expo-document-picker";
import {
  Header,
  Row,
  Btn,
  Section,
  Label,
  Hint,
  Card,
  Chip,
  Line,
  Toggle,
  Field,
  PickTime,
  report,
  confirm,
  st,
  sun,
  dim,
  type UI,
} from "./ui";
import { days, clock, at, civil, systemZone, duration } from "./clock";
import { parseBackup, type State } from "./data";
import { plan, elapsed } from "./plan";
import { Flame } from "./Flame";
import { ask, exact, askExact, allowed } from "./alerts";
async function exportBackup(s: State) {
  try {
    if (Platform.OS === "android") {
      const dir = await Directory.pickDirectoryAsync();
      const file = dir.createFile(
        "TimePocket-" + Date.now() + ".json",
        "application/json",
      );
      const json = JSON.stringify(s);
      file.write(json);
      if ((await file.text()) !== json)
        throw Error("저장한 백업 파일을 확인할 수 없어요. 다시 시도해 주세요.");
      Alert.alert("백업을 저장했어요", file.name);
      return;
    }
    if (!(await Sharing.isAvailableAsync()))
      throw Error("이 기기에서 파일 공유를 사용할 수 없어요.");
    const f = new File(Paths.cache, "TimePocket-" + Date.now() + ".json");
    try {
      f.create();
      f.write(JSON.stringify(s));
      await Sharing.shareAsync(f.uri, {
        mimeType: "application/json",
        UTI: "public.json",
        dialogTitle: "Time Pocket 백업 저장",
      });
    } finally {
      if (f.exists) f.delete();
    }
  } catch (e) {
    if (!(e instanceof Error && /cancel/i.test(e.message))) report(e);
  }
}
async function restore(u: UI) {
  try {
    const result = await Picker.getDocumentAsync({
      type: "*/*",
      multiple: false,
      copyToCacheDirectory: true,
    });
    if (result.canceled) return;
    const f = new File(result.assets[0].uri);
    let raw = "";
    try {
      if (f.size > 15000000)
        throw Error("15MB 이하의 JSON 파일을 선택해 주세요.");
      raw = await f.text();
    } finally {
      if (
        f.uri.startsWith(new Directory(Paths.cache, "DocumentPicker").uri) &&
        f.exists
      )
        f.delete();
    }
    const state = parseBackup(raw);
    const total = state.sessions.reduce((n, r) => n + elapsed(r, u.t), 0);
    confirm(
      "백업을 복원할까요?",
      "일정 " +
        state.rules.length +
        "개 · 기록 " +
        state.sessions.length +
        "개 · " +
        duration(total) +
        "\n" +
        state.prefs.zone +
        "\n현재 기록과 설정을 이 파일로 교체해요.",
      "복원",
      () => u.restore(raw),
      true,
    );
  } catch (e) {
    report(e);
  }
}
export function Settings({ u }: { u: UI }) {
  const { s, go, save } = u,
    p = s.prefs;
  const [canExact, E] = useState(true),
    [canSend, A] = useState(false);
  useEffect(() => {
    exact()
      .then(E)
      .catch(() => E(false));
    allowed()
      .then(A)
      .catch(() => A(false));
  }, [s, u.status, Math.floor(u.t / 8)]);
  const switchAlerts = async (v: boolean) => {
    try {
      if (v && !(await ask())) {
        Alert.alert(
          "알림을 허용하지 않았어요",
          "앱 안에서는 계속 전환을 제안해요.",
          [
            { text: "닫기" },
            {
              text: "기기 설정",
              onPress: () => {
                Linking.openSettings().catch(report);
              },
            },
          ],
        );
        return;
      }
      save((d) => {
        d.prefs.alerts = v;
      });
    } catch (e) {
      report(e);
    }
  };
  return (
    <Header u={u} title="설정">
      <Card>
        <Row
          title="기상·취침과 시간대"
          note={
            (p.bed === null
              ? "아직 설정하지 않았어요"
              : clock(p.wake) + " 기상  ·  " + clock(p.bed) + " 취침") +
            "\n" +
            p.zone
          }
          icon="moon"
          tap={() => go("sleep")}
        />
        <Line />
        <Toggle
          label="동작 줄이기"
          value={p.reduce}
          set={(v) =>
            save((d) => {
              d.prefs.reduce = v;
            })
          }
        />
      </Card>
      <Section>알림</Section>
      <Card>
        <Toggle label="일정 전환 알림" value={p.alerts} set={switchAlerts} />
        <Hint>
          할 일의 마지막 시작 시각, 약속과 취침 시각에 한 번씩 알려요. 화면에
          일정 이름이 표시돼요. 앱을 열 때마다 앞으로 일주일의 예약을 갱신해요.
        </Hint>
        {p.alerts && !canSend && (
          <Btn
            label="기기에서 알림 허용"
            tap={() => Linking.openSettings().catch(report)}
          />
        )}
        {p.alerts && Platform.OS === "android" && !canExact && (
          <>
            <Hint color={sun}>
              정시 알람 권한이 없으면 알림이 늦어질 수 있어요.
            </Hint>
            <Btn
              label="정시 알람 권한 확인"
              tap={() =>
                askExact()
                  .then(() => u.refresh())
                  .catch(report)
              }
            />
          </>
        )}
        {!!u.status && <Hint color={sun}>{u.status}</Hint>}
      </Card>
      <Section>내 데이터</Section>
      <Card>
        <Hint>
          백업은 암호화되지 않은 JSON 파일이에요. 일정과 메모가 포함되니 개인
          저장소에 보관하세요.
        </Hint>
        <Row title="백업 파일 내보내기" tap={() => exportBackup(s)} />
        <Line />
        <Row
          title="파일에서 복원"
          note="내용을 확인한 뒤 교체해요."
          tap={() => restore(u)}
        />
        <Line />
        <Btn
          label="기기 내 데이터 삭제"
          sub={dim}
          icon="trash"
          tap={() =>
            confirm(
              "기록과 설정을 모두 삭제할까요?",
              "진행 중인 기록, 프로젝트, 불꽃과 예약 알림이 모두 사라져요. 별도 백업이 없으면 되돌릴 수 없어요.",
              "모두 삭제",
              () => u.restore(),
              true,
            )
          }
        />
      </Card>
      <Card>
        <Row title="개인정보 처리 안내와 도움말" tap={() => go("help")} />
      </Card>
      <Hint>Time Pocket 0.2.7</Hint>
    </Header>
  );
}
export function Sleep({ u }: { u: UI }) {
  const { s, t, p } = u;
  const [prefs, S] = useState({ ...s.prefs, bed: s.prefs.bed ?? 1410 });
  const [zone, Z] = useState(prefs.zone);
  const patch = (change: Partial<typeof prefs>) => S({ ...prefs, ...change });
  const commit = () => {
    try {
      if (prefs.wake === prefs.bed)
        throw Error("기상과 취침 시각을 다르게 선택해 주세요.");
      const selected = zone.trim();
      try {
        civil(t, selected);
      } catch {
        throw Error("시간대 이름을 확인해 주세요. 예) Asia/Seoul");
      }
      const next = { ...prefs, zone: selected };
      const preview = plan({ ...s, prefs: next }, t);
      const apply = () =>
        u.save((d) => {
          d.prefs = {
            ...d.prefs,
            wake: next.wake,
            bed: next.bed,
            weekStart: next.weekStart,
            zone: next.zone,
          };
        }, u.back);
      const moved = selected !== s.prefs.zone;
      const changedWeek = next.weekStart !== s.prefs.weekStart;
      if (moved || changedWeek || preview.shortage)
        confirm(
          "변경 내용을 확인해 주세요",
          [
            moved
              ? at(t, s.prefs.zone) +
                " → " +
                at(t, selected) +
                "\n일정은 새 시간대의 같은 현지 시각으로 옮겨지고 기록 시간은 유지돼요."
              : "",
            changedWeek ? "다른 시작 요일의 주간 계획은 별도로 보관해요." : "",
            "지금 쓸 수 있는 시간  " +
              (p.known ? duration(p.free) : "미설정") +
              " → " +
              duration(preview.free),
            preview.shortage
              ? "마감까지 " + Math.ceil(preview.shortage / 60) + "분 부족해요."
              : "",
          ]
            .filter(Boolean)
            .join("\n"),
          "적용",
          apply,
        );
      else apply();
    } catch (e) {
      report(e);
    }
  };
  return (
    <Header u={u} title="생활 시간">
      <Card>
        <View style={st.row}>
          <PickTime
            label="기상"
            minute={prefs.wake}
            set={(wake: number) => patch({ wake })}
          />
          <PickTime
            label="취침"
            minute={prefs.bed}
            set={(bed: number) => patch({ bed })}
          />
        </View>
        <Hint>
          {prefs.wake > prefs.bed
            ? "자정 이후에도 취침 전까지 같은 활동일로 계산해요."
            : "취침부터 다음 기상까지는 여유 시간에서 제외해요."}
        </Hint>
      </Card>
      <Section>한 주의 시작</Section>
      <View style={st.wrap}>
        {days.map((x, i) => (
          <Chip
            label={x + "요일"}
            key={i}
            selected={prefs.weekStart === i}
            tap={() => patch({ weekStart: i })}
          />
        ))}
      </View>
      <Section>기준 시간대</Section>
      <Field
        label="시간대 이름"
        value={zone}
        autoCapitalize="none"
        autoCorrect={false}
        onChangeText={Z}
      />
      <View style={st.wrap}>
        {Array.from(
          new Set([systemZone(), "Asia/Seoul", "Asia/Qatar", "UTC"]),
        ).map((z) => (
          <Chip
            key={z}
            label={z === systemZone() ? "기기 · " + z : z}
            tap={() => Z(z)}
            selected={zone === z}
          />
        ))}
      </View>
      <Btn label="저장" color={sun} tap={commit} />
    </Header>
  );
}
export function Skin({ u }: { u: UI }) {
  return (
    <Header u={u} title="내 불꽃">
      {(["sun", "star"] as const).map((kind) => {
        const star = kind === "star",
          locked = star && !u.s.star,
          selected = u.s.prefs.skin === kind;
        return (
          <Card key={kind}>
            <Flame size={154} phase="ready" reduce star={star} />
            <Label>{star ? "별빛 불꽃" : "햇살 불꽃"}</Label>
            {locked ? (
              <Hint>몰입 중에 등록한 할 일로 전환해 완료하면 열려요.</Hint>
            ) : (
              <Btn
                color={selected ? undefined : sun}
                label={selected ? "사용 중" : "이 불꽃 사용하기"}
                disabled={selected}
                tap={() =>
                  u.save((s) => {
                    s.prefs.skin = kind;
                  })
                }
              />
            )}
          </Card>
        );
      })}
    </Header>
  );
}
export function Help({ u }: { u: UI }) {
  return (
    <Header u={u} title="도움말">
      <Section>시간은 어떻게 계산하나요?</Section>
      <Hint>
        생활 시간을 설정하면 홈에서 지금부터 얼마나 오래 몰입할 수 있는지 확인할
        수 있어요. 이동과 고정 약속을 비워 두고 마감에 맞춰 할 일을 배치해요. 한
        번에 해야 하는 일은 고정 일정으로 등록해 주세요.
      </Hint>
      <Section>두 몰입 시간은 어떻게 다른가요?</Section>
      <Hint>
        큰 숫자는 이번에 시작한 몰입 시간이에요. 아래 ‘오늘 누적’은 설정한
        시간대의 자정부터 지금까지 몰입한 시간을 모두 더한 값이에요. 자정이
        지나도 이번 몰입 시간은 이어져요.
      </Hint>
      <Hint>
        두 시간 모두 프로젝트 없이 몰입한 시간을 포함하고, 일시정지와 별도 할
        일에 쓴 시간은 빼요. 홈의 프로젝트별 사용 시간은 ‘기록’의 ‘하루’와 같은
        기준이에요.
      </Hint>
      <Section>프로젝트별로 기록하려면?</Section>
      <Hint>
        홈에서 프로젝트 카드 어디든 한 번 누르면 바로 몰입을 시작해요. 순서를
        바꾸려면 길게 눌러 옮기거나 ‘순서 변경’에서 화살표를 누르세요. ‘몰입
        마치기’를 누르면 바로 저장돼요. 이름과 메모는 기록에서 나중에 수정할 수
        있어요. 처음에는 ‘새 프로젝트’에서 이름을 적고 ‘만들고 시작’을 누르세요.
        프로젝트 없이 시작한 기록은 미분류에 모여요. 홈 상단의 ‘기록’에서
        프로젝트를 누르면 사용한 시간과 구간을 볼 수 있어요. 한 주를 선택하면
        ‘이번 주’에서 정한 목표와 비교할 수 있어요.
      </Hint>
      <Section>알림이 오지 않아요</Section>
      <Hint>
        설정에서 일정 전환 알림과 기기 권한을 확인해 주세요. 절전 상태나 강제
        중지 시 알림이 늦어지거나 생략될 수 있어요. 앱을 열면 다음 일정을 다시
        계산해요.
      </Hint>
      <Section>기록과 백업</Section>
      <Hint>
        기록을 열면 이름과 프로젝트를 바꿀 수 있어요. 시간을 바꾸려면 종료한
        기록의 구간을 누르세요. 기기를 교체하거나 앱을 지우기 전에는 파일로
        백업하세요.
      </Hint>
      <Section>개인정보 처리 안내</Section>
      <Hint>
        계정 없이 일정, 프로젝트, 몰입 기록, 설정을 기기의 SQLite에 저장해요. 앱
        자체 서버로 전송하거나 광고·분석에 이용하지 않아요. 기기의 백업 설정은
        따로 확인해 주세요. 알림은 선택 사항이고 일정 이름이 잠금 화면에 보일 수
        있어요. 직접 내보낸 파일은 저장한 곳에서 별도로 삭제하세요.
      </Hint>
      <Btn
        label="기기 설정 열기"
        tap={() => Linking.openSettings().catch(report)}
      />
    </Header>
  );
}
