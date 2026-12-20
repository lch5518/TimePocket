import { useRef, useState } from "react";
import {
  AccessibilityInfo,
  KeyboardAvoidingView,
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
} from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { startAtHome, type StartChoice } from "./actions";
import type { useProjectDrag } from "./useProjectDrag";
import { duration, nowSec } from "./clock";
import {
  matchingProject,
  moveHomeProject,
  type homeProjects,
} from "./projects";
import {
  Btn,
  Field,
  Hint,
  Icon,
  Round,
  dim,
  ink,
  radius,
  panel,
  raised,
  stroke,
  touchSize,
  st,
  sun,
  type UI,
} from "./ui";

export function ProjectStarts({
  u,
  reduce,
  projects,
  secondsByProject,
  columns,
  drag,
}: {
  u: UI;
  reduce: boolean;
  projects: ReturnType<typeof homeProjects>;
  secondsByProject: ReadonlyMap<string, number>;
  columns: 1 | 2;
  drag: ReturnType<typeof useProjectDrag>;
}) {
  const [sheet, show] = useState<"create" | "order" | null>(null);
  const creating = sheet === "create";
  const ordering = sheet === "order";
  const [title, setTitle] = useState("");
  const { width, fontScale } = useWindowDimensions();
  const largeText = width / fontScale < 275;
  const first = u.s.projects.length === 0;
  const same = creating ? matchingProject(u.s, title) : undefined;
  const opener = useRef<React.ComponentRef<typeof View>>(null);
  const orderOpener = useRef<React.ComponentRef<typeof View>>(null);
  const lock = useRef(false);
  const { bottom } = useSafeAreaInsets();
  const dismiss = () => {
    const focus = ordering ? orderOpener : opener;
    show(null);
    setTitle("");
    requestAnimationFrame(() => {
      if (focus.current)
        AccessibilityInfo.sendAccessibilityEvent(focus.current, "focus");
    });
  };
  const swipe = useRef<{ x: number; y: number } | null>(null);
  const enter = (choice: StartChoice) => {
    if (lock.current) return;
    lock.current = true;
    if (
      !u.save((s) => {
        startAtHome(s, nowSec(), choice);
      })
    )
      lock.current = false;
  };
  const submit = () => {
    if (title.trim() && !same?.archived)
      enter(same ? { id: same.id } : { title });
  };
  const cell = columns === 1 ? styles.full : styles.half;
  return (
    <>
      <View style={[st.wrap, styles.toolbar]}>
        {!!projects.length && (
          <View
            style={width / fontScale < 358 ? { gap: 2 } : [st.row, { gap: 8 }]}
          >
            <Text style={styles.heading} accessibilityRole="header">
              프로젝트
            </Text>
            <Text style={styles.usage}>오늘 기록</Text>
          </View>
        )}
        <View
          style={[
            st.wrap,
            { marginLeft: "auto", maxWidth: "100%" },
            !projects.length && styles.full,
          ]}
        >
          {projects.length > 1 && (
            <Pressable
              ref={orderOpener}
              testID="order-projects"
              accessibilityRole="button"
              accessibilityLabel="프로젝트 순서 변경"
              style={({ pressed }) => [
                st.row,
                styles.tool,
                pressed && styles.pressed,
              ]}
              onPress={() => show("order")}
            >
              <Icon name="order" size={17} color={dim} />
              <Text style={styles.toolText}>순서 변경</Text>
            </Pressable>
          )}
          <Pressable
            ref={opener}
            accessibilityLabel="새 프로젝트"
            accessibilityRole="button"
            testID="create-project"
            style={({ pressed }) => [
              st.row,
              styles.tool,
              projects.length
                ? styles.add
                : [styles.project, styles.empty, styles.full],
              pressed && styles.pressed,
            ]}
            onPress={() => show("create")}
          >
            <Icon name="plus" color={projects.length ? sun : ink} size={20} />
            <Text
              style={
                projects.length ? [styles.toolText, { color: sun }] : st.label
              }
            >
              {projects.length ? "추가" : "새 프로젝트"}
            </Text>
          </Pressable>
        </View>
      </View>
      {!!projects.length && (
        <View style={styles.grid}>
          {projects.map(({ id, title }, position) => {
            const lifted = drag.preview?.from === position;
            const seconds = secondsByProject.get(id) ?? 0;
            const time = duration(seconds);
            return (
              <Pressable
                key={position}
                testID={"start-" + id}
                accessibilityRole="button"
                accessibilityLabel={title + " 몰입 시작, 오늘 " + time}
                style={({ pressed }) => [
                  styles.project,
                  cell,
                  styles.tile,
                  pressed && !lifted && styles.pressed,
                  lifted && {
                    backgroundColor: raised,
                    borderColor: sun,
                    borderWidth: 2,
                  },
                  drag.position(position),
                ]}
                {...drag.bind(position, () => enter({ id }))}
              >
                <Text
                  style={[st.label, { fontSize: 16 }]}
                  lineBreakStrategyIOS="hangul-word"
                  numberOfLines={columns === 2 ? 2 : undefined}
                >
                  {title}
                </Text>
                <Text
                  style={[
                    styles.usage,
                    { fontSize: 14, fontWeight: "600" },
                    seconds > 0 && { color: sun },
                  ]}
                >
                  {time}
                </Text>
              </Pressable>
            );
          })}
        </View>
      )}
      <Modal
        transparent
        visible={sheet !== null}
        animationType={reduce ? "none" : "fade"}
        onRequestClose={dismiss}
      >
        <KeyboardAvoidingView
          style={styles.shade}
          behavior={Platform.OS === "ios" ? "padding" : "height"}
        >
          <Pressable
            accessible={false}
            style={StyleSheet.absoluteFill}
            onPress={dismiss}
          />
          <View
            style={[
              styles.sheet,
              { paddingBottom: Math.max(20, bottom + 10), maxHeight: "91%" },
            ]}
            accessibilityViewIsModal
            onAccessibilityEscape={dismiss}
          >
            <View
              collapsable={false}
              style={{ paddingTop: 11 }}
              onTouchStart={({ nativeEvent: e }) => {
                swipe.current =
                  e.touches.length === 1 ? { x: e.pageX, y: e.pageY } : null;
              }}
              onTouchCancel={() => {
                swipe.current = null;
              }}
              onTouchEnd={({ nativeEvent: e }) => {
                const start = swipe.current;
                swipe.current = null;
                if (!start) return;
                const dy = e.pageY - start.y;
                if (dy > 44 && dy > Math.abs(e.pageX - start.x) * 1.4)
                  dismiss();
              }}
            >
              <View style={styles.handle} />
              <View style={st.row}>
                <Text
                  accessibilityRole="header"
                  style={[styles.title, first && { fontSize: 20 }]}
                >
                  {ordering
                    ? largeText
                      ? "순서 변경"
                      : "프로젝트 순서"
                    : first
                      ? "첫 프로젝트 만들기"
                      : "새 프로젝트"}
                </Text>
                <Round
                  icon="close"
                  label={ordering ? "닫기" : "만들기 취소"}
                  tap={dismiss}
                />
              </View>
            </View>
            <ScrollView
              style={{ flexShrink: 1 }}
              contentContainerStyle={{ gap: 14, paddingTop: 8 }}
              keyboardShouldPersistTaps="handled"
            >
              {ordering ? (
                <>
                  <Hint>바꾸면 바로 저장돼요.</Hint>
                  {projects.map((p, i) => (
                    <View
                      key={p.id}
                      style={[!largeText && st.row, styles.orderRow]}
                    >
                      <View style={[st.row, !largeText && st.fill]}>
                        <Text style={styles.rank}>{i + 1}</Text>
                        <Text style={[st.label, st.fill]}>{p.title}</Text>
                      </View>
                      <View
                        style={[st.row, { justifyContent: "flex-end", gap: 8 }]}
                      >
                        {([-1, 1] as const).map((delta) => {
                          const target = projects[i + delta];
                          const label =
                            p.title +
                            (delta < 0 ? " 위로 이동" : " 아래로 이동");
                          return (
                            <Pressable
                              key={delta}
                              testID={
                                "move-" + p.id + (delta < 0 ? "-up" : "-down")
                              }
                              accessibilityRole="button"
                              accessibilityLabel={label}
                              accessibilityState={{ disabled: !target }}
                              disabled={!target}
                              style={({ pressed }) => [
                                st.round,
                                styles.arrow,
                                !target && styles.disabled,
                                pressed && styles.pressed,
                              ]}
                              onPress={() => {
                                if (
                                  target &&
                                  u.save((d) =>
                                    moveHomeProject(d, p.id, target.id),
                                  )
                                ) {
                                  AccessibilityInfo.announceForAccessibility?.(
                                    p.title + ", " + (i + delta + 1) + "번째",
                                  );
                                }
                              }}
                            >
                              <Icon
                                name={delta < 0 ? "up" : "down"}
                                size={18}
                              />
                            </Pressable>
                          );
                        })}
                      </View>
                    </View>
                  ))}
                  {!largeText && (
                    <Hint>홈에서도 길게 눌러 옮길 수 있어요.</Hint>
                  )}
                </>
              ) : (
                <>
                  <Field
                    autoFocus
                    value={title}
                    onChangeText={setTitle}
                    label="프로젝트 이름"
                    placeholder="예) 동네 지도 앱"
                    maxLength={80}
                    autoCorrect={false}
                    returnKeyType="go"
                    onSubmitEditing={submit}
                    testID="new-project-name"
                  />
                  <Hint color={same ? sun : dim}>
                    {same
                      ? same.archived
                        ? "이번 주에서 보관을 해제하거나 다른 이름을 입력해 주세요."
                        : "이미 있는 프로젝트예요."
                      : "만들면 바로 몰입이 시작돼요."}
                  </Hint>
                  <Btn
                    id="create-and-start"
                    disabled={!title.trim() || same?.archived}
                    color={sun}
                    label={
                      same && !same.archived
                        ? "기존 프로젝트로 시작"
                        : "만들고 시작"
                    }
                    tap={submit}
                  />
                </>
              )}
            </ScrollView>
            {ordering && (
              <Btn label="완료" id="order-done" tap={dismiss} color={sun} />
            )}
          </View>
        </KeyboardAvoidingView>
      </Modal>
    </>
  );
}
const styles = StyleSheet.create({
  shade: { flex: 1, justifyContent: "flex-end", backgroundColor: "#05050A99" },
  sheet: {
    width: "100%",
    alignSelf: "center",
    maxWidth: 620,
    backgroundColor: panel,
    borderTopLeftRadius: radius.sheet,
    borderTopRightRadius: radius.sheet,
    paddingHorizontal: 22,
    gap: 12,
  },
  title: {
    flex: 1,
    color: ink,
    fontSize: 23,
    fontWeight: "800",
    letterSpacing: -0.6,
  },
  handle: {
    width: 43,
    height: 4,
    borderRadius: 4,
    backgroundColor: "#787884",
    alignSelf: "center",
    marginBottom: 8,
  },
  toolbar: { justifyContent: "space-between", gap: 4 },
  heading: { color: ink, fontSize: 19, fontWeight: "700", letterSpacing: -0.5 },
  tool: {
    gap: 4,
    paddingHorizontal: 6,
    minHeight: touchSize,
    justifyContent: "center",
  },
  toolText: {
    fontSize: 15,
    fontWeight: "600",
    color: dim,
    letterSpacing: -0.3,
    flexShrink: 1,
  },
  orderRow: { gap: 8, minHeight: 54 },
  arrow: { backgroundColor: raised },
  rank: {
    color: dim,
    minWidth: 22,
    fontSize: 15,
    fontWeight: "600",
    fontVariant: ["tabular-nums"],
  },
  disabled: { opacity: 0.3 },
  empty: { borderColor: stroke, justifyContent: "center", minHeight: 54 },
  usage: {
    fontSize: 13,
    fontWeight: "500",
    color: dim,
    letterSpacing: -0.2,
    fontVariant: ["tabular-nums"],
  },
  grid: { flexDirection: "row", flexWrap: "wrap", gap: 9 },
  half: { flexBasis: "47%", flexGrow: 1 },
  full: { flexBasis: "100%" },
  project: {
    minHeight: 66,
    borderWidth: 1,
    borderRadius: radius.control,
    paddingVertical: 9,
    paddingHorizontal: 10,
    gap: 8,
  },
  add: {
    paddingHorizontal: 10,
    borderRadius: radius.small,
    backgroundColor: sun + "14",
  },
  pressed: { opacity: 0.65 },
  tile: {
    backgroundColor: panel,
    borderColor: "#3A3A48",
    paddingHorizontal: 14,
    justifyContent: "center",
    gap: 4,
  },
});
